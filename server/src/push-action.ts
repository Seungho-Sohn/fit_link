// push 액션 (D-037) — Cron 트리거가 1분마다 실행. 웹 액션 아님 (API Gateway에 연결하지 않음).
// 디폴트 파라미터: DB_HOST · DB_PORT · DB_NAME · DB_USER · DB_PASSWORD · FCM_SERVICE_ACCOUNT(서비스 계정 JSON 또는 base64)
//                 · FCM_SEND_URL · FCM_TOKEN_URL (API Gateway 프록시 주소, 없으면 구글 주소) · (FCM_GW_KEY)
// 대기 중인 알림을 회원의 기기 토큰마다 보내고, 지워진 토큰은 정리한다. 결과에는 개수와 원인 코드만.
import { dbErrorReason, errorCode, readDbConfig, withPg, type DbConfig } from './db.ts';
import { FcmError, googleSendUrl, googleTokenUrl, parseServiceAccount, sendOne, type FcmEnv, type PushMessage } from './fcm.ts';
import { keepDays } from './push-api.ts';
import type { Sql } from './sql.ts';

export const batchSize = 200, maxAttempts = 3, expireHours = 24, budgetMs = 40_000, retryAfterMs = 2 * 60_000;

export interface PushSummary {
  ok: boolean;
  error?: string;
  missing?: string[]; // 설정이 빠졌을 때 — 키 이름만 (값은 절대 넣지 않음)
  received?: string[]; // 함수가 받은 설정 키 이름만
  sent: number;
  none: number;
  retry: number;
  failed: number;
  expired: number;
  removedTokens: number;
}

const str = (v: unknown) => (typeof v === 'string' && v.trim() !== '' ? v.trim() : undefined);

export function readFcmEnv(params: Record<string, unknown>, fetcher: typeof fetch = fetch): FcmEnv | undefined {
  const account = parseServiceAccount(params.FCM_SERVICE_ACCOUNT);
  if (!account) return undefined;
  return { account, sendUrl: str(params.FCM_SEND_URL) ?? googleSendUrl, tokenUrl: str(params.FCM_TOKEN_URL) ?? googleTokenUrl, gatewayKey: str(params.FCM_GW_KEY), fetch: fetcher };
}

/** 한 번 실행 — 대기 알림을 가져와(겹쳐 실행돼도 같은 알림을 두 번 잡지 않게) 보내고 상태를 적는다 */
export async function pushOnce(sql: Sql, env: FcmEnv, now: () => Date): Promise<PushSummary> {
  const out: PushSummary = { ok: true, sent: 0, none: 0, retry: 0, failed: 0, expired: 0, removedTokens: 0 };
  const start = now().getTime();
  const iso = (ms: number) => new Date(ms).toISOString();
  const ex = await sql.query("UPDATE notifications SET push_state = 'expired' WHERE push_state = 'pending' AND created_at < $1 RETURNING id", [iso(start - expireHours * 3600_000)]);
  out.expired = ex.rows.length;
  await sql.query('DELETE FROM notifications WHERE created_at < $1', [iso(start - keepDays * 86400_000)]);

  const { rows } = await sql.query<{ id: string; user_id: string; kind: string; title: string; body: string; target: string; attempts: number }>(
    `UPDATE notifications SET attempts = attempts + 1, pushed_at = $1
     WHERE id IN (SELECT id FROM notifications WHERE push_state = 'pending' AND (pushed_at IS NULL OR pushed_at < $2)
                  ORDER BY id LIMIT $3 FOR UPDATE SKIP LOCKED)
     RETURNING id, user_id, kind, title, body, target, attempts`,
    [iso(start), iso(start - retryAfterMs), batchSize],
  );
  if (rows.length === 0) return out;
  const users = [...new Set(rows.map((r) => r.user_id))];
  const t = await sql.query<{ token: string; user_id: string }>('SELECT token, user_id FROM push_tokens WHERE user_id = ANY($1::uuid[])', [users]);
  const tokens = new Map<string, string[]>();
  for (const r of t.rows) tokens.set(r.user_id, [...(tokens.get(r.user_id) ?? []), r.token]);
  const dead = new Set<string>();

  const mark = (id: string, state: string) => sql.query('UPDATE notifications SET push_state = $2 WHERE id = $1', [id, state]);
  let stop: string | undefined;
  for (const r of rows) {
    const list = (tokens.get(r.user_id) ?? []).filter((x) => !dead.has(x));
    if (stop || now().getTime() - start > budgetMs) {
      await sql.query('UPDATE notifications SET attempts = attempts - 1, pushed_at = NULL WHERE id = $1', [r.id]); // 다음 실행에
      continue;
    }
    if (list.length === 0) {
      await mark(r.id, 'none');
      out.none++;
      continue;
    }
    const m: PushMessage = { id: Number(r.id), kind: r.kind, title: r.title, body: r.body, target: r.target };
    let ok = false, retry = false;
    for (const token of list) {
      try {
        const res = await sendOne(env, token, m, now());
        if (res === 'ok') ok = true;
        else if (res === 'invalid-token') dead.add(token);
        else retry = true;
      } catch (e) {
        stop = e instanceof FcmError ? e.reason : 'error';
        retry = true;
        break;
      }
    }
    if (ok) {
      await mark(r.id, 'sent');
      out.sent++;
    } else if (retry && r.attempts < maxAttempts) {
      out.retry++; // pending 그대로 — 2분 뒤 다시
    } else if (retry) {
      await mark(r.id, 'failed');
      out.failed++;
    } else {
      await mark(r.id, 'none'); // 토큰이 모두 지워진 기기
      out.none++;
    }
  }
  if (dead.size) {
    await sql.query('DELETE FROM push_tokens WHERE token = ANY($1::text[])', [[...dead]]);
    out.removedTokens = dead.size;
  }
  if (stop) {
    out.ok = false;
    out.error = stop;
  }
  return out;
}

export type Connect = <T>(config: DbConfig, work: (sql: Sql) => Promise<T>) => Promise<T>;

export async function runPush(params: Record<string, unknown>, connect: Connect = withPg, now = () => new Date(), fetcher: typeof fetch = fetch): Promise<PushSummary> {
  const empty = { sent: 0, none: 0, retry: 0, failed: 0, expired: 0, removedTokens: 0 };
  const { config, missing } = readDbConfig(params);
  const env = readFcmEnv(params, fetcher);
  // 콘솔에서 설정을 넣었는데 안 들어갈 때 원인을 볼 수 있게 키 이름만 (2026-12-22)
  const received = Object.keys(params).filter((k) => !k.startsWith('__')).sort();
  // Cloud Functions는 결과에 error가 있으면 error 값만 남기므로 키 이름을 error 글자에도 넣는다
  const detail = (m: string[]) => ` (빠짐: ${m.join(',') || '-'} / 받음: ${received.join(',') || '-'})`;
  if (!config) return { ok: false, error: 'not-configured' + detail(missing), missing, received, ...empty };
  if (!env) return { ok: false, error: 'fcm-not-configured' + detail(['FCM_SERVICE_ACCOUNT']), missing: ['FCM_SERVICE_ACCOUNT'], received, ...empty };
  try {
    const r = await connect(config, (sql) => pushOnce(sql, env, now));
    if (!r.ok) console.error('push: stopped', r.error);
    return r;
  } catch (e) {
    const reason = dbErrorReason(e);
    console.error('push: db error', reason, errorCode(e));
    return { ok: false, error: reason, ...empty };
  }
}

/** Cloud Functions 진입점 */
export function main(params: Record<string, unknown>): Promise<PushSummary> {
  return runPush(params);
}
