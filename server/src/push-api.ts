// 알림 (D-037) — 앱: 푸시 토큰 등록·해제, 알림함 보기·읽음 (카카오 회원만)
import type { Deps } from './app-auth.ts';
import { HttpError, json, type Handler as H, type Route } from './http.ts';
import { member } from './member-api.ts';

type Handler = H<Deps>;

const bad = (msg: string) => new HttpError(400, 'invalid-argument', msg);
const iso = (v: Date | string | null) => (v === null ? null : new Date(v).toISOString());
export const inboxSize = 50, keepDays = 90;

function tokenIn(v: unknown): string {
  if (typeof v !== 'string' || v.length < 20 || v.length > 4096 || /\s/.test(v)) throw bad('푸시 토큰이 올바르지 않아요.');
  return v;
}

/** 이 기기의 토큰 등록 — 다른 회원이 쓰던 토큰이면 지금 회원으로 옮김 · remove: true면 내 토큰만 지움(로그아웃·알림 끄기)
 *  (DELETE는 게이트웨이를 지나며 본문이 남는지 확인하지 않아서 PUT 하나로) */
const putToken: Handler = async (req, _v, deps) => {
  const me = await member(req, deps);
  const token = tokenIn(req.body.token);
  if (req.body.remove === true) {
    await deps.sql.query('DELETE FROM push_tokens WHERE token = $1 AND user_id = $2', [token, me.sub]);
    return json(200, { ok: true });
  }
  const platform = req.body.platform ?? 'android';
  if (!['android', 'ios', 'web'].includes(platform as string)) throw bad('platform은 android · ios · web 중 하나예요.');
  const at = deps.now().toISOString();
  await deps.sql.query(
    `INSERT INTO push_tokens (token, user_id, platform, created_at, updated_at) VALUES ($1, $2, $3, $4, $4)
     ON CONFLICT (token) DO UPDATE SET user_id = EXCLUDED.user_id, platform = EXCLUDED.platform, updated_at = EXCLUDED.updated_at`,
    [token, me.sub, platform, at],
  );
  return json(200, { ok: true });
};

/** 알림함 — 최근 50개(90일 안)와 안 읽은 수 */
const inbox: Handler = async (req, _v, deps) => {
  const me = await member(req, deps);
  const since = new Date(deps.now().getTime() - keepDays * 86400_000).toISOString();
  const [items, unread] = await Promise.all([
    deps.sql.query<{ id: string; kind: string; title: string; body: string; target: string; created_at: Date | string; read_at: Date | string | null }>(
      'SELECT id, kind, title, body, target, created_at, read_at FROM notifications WHERE user_id = $1 AND created_at > $2 ORDER BY id DESC LIMIT $3',
      [me.sub, since, inboxSize],
    ),
    deps.sql.query<{ n: number }>('SELECT count(*)::int AS n FROM notifications WHERE user_id = $1 AND read_at IS NULL AND created_at > $2', [me.sub, since]),
  ]);
  return json(200, {
    items: items.rows.map((r) => ({ id: Number(r.id), kind: r.kind, title: r.title, body: r.body, target: r.target, at: iso(r.created_at), read: r.read_at !== null })),
    unread: unread.rows[0].n,
  });
};

/** 읽음 — ids를 주면 그것만, 없으면 모두 */
const markRead: Handler = async (req, _v, deps) => {
  const me = await member(req, deps);
  const ids = req.body.ids;
  if (ids !== undefined && (!Array.isArray(ids) || ids.length > 100 || ids.some((x) => !Number.isInteger(x) || (x as number) < 1))) throw bad('ids는 알림 번호 목록이에요.');
  const at = deps.now().toISOString();
  if (Array.isArray(ids)) {
    await deps.sql.query('UPDATE notifications SET read_at = $3 WHERE user_id = $1 AND id = ANY($2::bigint[]) AND read_at IS NULL', [me.sub, ids, at]);
  } else {
    await deps.sql.query('UPDATE notifications SET read_at = $2 WHERE user_id = $1 AND read_at IS NULL', [me.sub, at]);
  }
  return json(200, { ok: true });
};

export const pushRoutes: Route<Deps>[] = [
  { method: 'put', path: '/notifications/read', handler: markRead },
  { method: 'get', path: '/notifications', handler: inbox },
  { method: 'put', path: '/push/token', handler: putToken },
];
