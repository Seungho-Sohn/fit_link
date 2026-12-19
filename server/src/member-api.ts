// 회원 API (구축 계획서 4-16, D-030 · D-031) — 카카오 로그인 · 토큰 새로 받기 · 내 정보 · 기록 보관 동의 · 기록 동기화 · 탈퇴
import { auth, issue, type Deps } from './app-auth.ts';
import { HttpError, json, type Handler as H, type Req, type Route } from './http.ts';
import { verifyToken, type TokenClaims } from './jwt.ts';
import { verifyKakaoIdToken, type KakaoSettings } from './kakao.ts';
import type { Sql } from './sql.ts';

type Handler = H<Deps>;

export const maxRecordsPerPut = 500, maxRecordBytes = 64 * 1024, maxRecordsPerUser = 50_000;
const kindPattern = /^[a-z][a-z0-9-]{0,31}$/;
const versionPattern = /^[A-Za-z0-9._-]{1,20}$/;

export async function tx<T>(sql: Sql, work: () => Promise<T>): Promise<T> {
  await sql.exec('BEGIN');
  try {
    const out = await work();
    await sql.exec('COMMIT');
    return out;
  } catch (e) {
    await sql.exec('ROLLBACK').catch(() => undefined);
    throw e;
  }
}

const sec = (deps: Deps) => Math.floor(deps.now().getTime() / 1000);
const bad = (msg: string) => new HttpError(400, 'invalid-argument', msg);

/** 토큰이 있으면 그 내용 (없거나 틀리면 undefined — 로그인은 토큰 없이도 됨) */
function optionalClaims(req: Req, deps: Deps): TokenClaims | undefined {
  const m = /^Bearer\s+(\S+)$/i.exec(req.headers.authorization ?? '');
  return m ? verifyToken(m[1], deps.secret, sec(deps)) : undefined;
}

export async function member(req: Req, deps: Deps): Promise<TokenClaims> {
  const me = await auth(req, deps);
  if (me.role !== 'member') throw new HttpError(403, 'member-only', '로그인한 회원만 쓸 수 있어요.');
  return me;
}

async function consented(req: Req, deps: Deps): Promise<TokenClaims> {
  const me = await member(req, deps);
  const { rows } = await deps.sql.query<{ at: unknown }>('SELECT records_consent_at AS at FROM users WHERE id = $1', [me.sub]);
  if (!rows[0] || rows[0].at === null) throw new HttpError(403, 'no-consent', '기록 서버 보관에 동의한 회원만 쓸 수 있어요.');
  return me;
}

async function profile(sql: Sql, userId: string) {
  const { rows } = await sql.query<{ kind: string; at: Date | string | null; version: string | null; providers: string[] | null; records: number; nickname: string | null; banned_until: Date | string | null }>(
    `SELECT u.kind, u.records_consent_at AS at, u.records_consent_version AS version, u.nickname, u.banned_until,
            (SELECT array_agg(provider ORDER BY provider) FROM user_logins WHERE user_id = u.id) AS providers,
            (SELECT count(*) FROM user_records WHERE user_id = u.id AND data IS NOT NULL)::int AS records
     FROM users u WHERE u.id = $1`,
    [userId],
  );
  const r = rows[0];
  return {
    userId,
    member: r.kind === 'member',
    providers: r.providers ?? [],
    consent: { records: r.at !== null, at: r.at === null ? null : new Date(r.at).toISOString(), version: r.version },
    records: r.records,
    nickname: r.nickname, // N7-1 커뮤니티 닉네임 (없으면 null)
    bannedUntil: r.banned_until === null ? null : new Date(r.banned_until).toISOString(), // 커뮤니티 이용 제한
  };
}

/* ---------- 로그인 ---------- */

const kakaoLogin: Handler = async (req, _v, deps) => {
  const { rows: cfg } = await deps.sql.query<{ value: KakaoSettings }>("SELECT value FROM login_settings WHERE key = 'kakao'");
  if (!cfg[0]) throw new HttpError(503, 'login-not-ready', '카카오 로그인을 아직 쓸 수 없어요.');
  const result = verifyKakaoIdToken(req.body.idToken, cfg[0].value, sec(deps));
  if (!result.ok) {
    if (result.reason === 'unknown-key') {
      // 카카오가 공개키를 바꿨을 수 있음 → 관리자 웹 대시보드에 알림
      await deps.sql.query(
        `INSERT INTO login_settings (key, value) VALUES ('kakaoKeyMiss', $1::jsonb)
         ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value, updated_at = now()`,
        [JSON.stringify({ kid: result.kid, at: deps.now().toISOString() })],
      );
      throw new HttpError(503, 'login-key-update', '카카오 로그인을 잠시 쓸 수 없어요. 잠시 후 다시 시도해 주세요.');
    }
    throw new HttpError(401, 'invalid-login', '카카오 로그인 정보를 확인하지 못했어요. 다시 로그인해 주세요.');
  }
  if (req.body.nonce !== undefined && req.body.nonce !== result.nonce) throw new HttpError(401, 'invalid-login', '카카오 로그인 정보를 확인하지 못했어요. 다시 로그인해 주세요.');

  const current = optionalClaims(req, deps);
  const userId = await tx(deps.sql, async () => {
    const { rows: found } = await deps.sql.query<{ user_id: string }>("SELECT user_id FROM user_logins WHERE provider = 'kakao' AND subject = $1", [result.subject]);
    const { rows: cur } = current ? await deps.sql.query<{ id: string; kind: string }>('SELECT id, kind FROM users WHERE id = $1', [current.sub]) : { rows: [] };
    const now = cur[0];
    let target: string;
    if (found[0]) {
      target = found[0].user_id;
      if (now && now.id !== target) {
        if (now.kind === 'member') throw new HttpError(409, 'already-member', '다른 계정으로 로그인돼 있어요. 로그아웃한 뒤 다시 시도해 주세요.');
        // 이 기기에서 익명으로 남긴 기구 제보를 회원 쪽으로 (같은 기구면 나중 것), 익명 사용자는 지움
        await deps.sql.query(
          `INSERT INTO gear_reports (user_id, gym_id, gear_id, present, at)
           SELECT $2, gym_id, gear_id, present, at FROM gear_reports WHERE user_id = $1
           ON CONFLICT (user_id, gym_id, gear_id) DO UPDATE SET present = EXCLUDED.present, at = EXCLUDED.at
           WHERE gear_reports.at < EXCLUDED.at`,
          [now.id, target],
        );
        await deps.sql.query('DELETE FROM users WHERE id = $1', [now.id]);
      }
    } else if (now && now.kind === 'anonymous') {
      target = now.id; // 익명 사용자에 카카오를 연결 — 같은 사용자 ID, 제보도 그대로
      await deps.sql.query("INSERT INTO user_logins (provider, subject, user_id) VALUES ('kakao', $1, $2)", [result.subject, target]);
    } else if (now) {
      throw new HttpError(409, 'already-member', '다른 계정으로 로그인돼 있어요. 로그아웃한 뒤 다시 시도해 주세요.');
    } else {
      const { rows } = await deps.sql.query<{ id: string }>("INSERT INTO users (kind) VALUES ('member') RETURNING id");
      target = rows[0].id;
      await deps.sql.query("INSERT INTO user_logins (provider, subject, user_id) VALUES ('kakao', $1, $2)", [result.subject, target]);
    }
    // 회원은 회원 토큰으로만 — 기기 연결을 끊어서, 로그아웃한 기기가 익명으로 다시 들어와도 회원 기록에 닿지 않게
    await deps.sql.query("UPDATE users SET kind = 'member', device_hash = NULL, last_seen = now() WHERE id = $1", [target]);
    return target;
  });
  return json(200, { ...issue(userId, 'member', deps), profile: await profile(deps.sql, userId) });
};

/** 만료 전 토큰 → 새 토큰 (회원이 30일마다 다시 로그인하지 않게) */
const refresh: Handler = async (req, _v, deps) => {
  const me = await auth(req, deps);
  return json(200, issue(me.sub, me.role, deps));
};

/* ---------- 내 정보 · 동의 · 탈퇴 ---------- */

const getMe: Handler = async (req, _v, deps) => {
  const me = await auth(req, deps);
  return json(200, await profile(deps.sql, me.sub));
};

const putConsent: Handler = async (req, _v, deps) => {
  const me = await member(req, deps);
  const { records, version } = req.body;
  if (typeof records !== 'boolean') throw bad('records(동의 true / 철회 false)를 보내 주세요.');
  if (records && (typeof version !== 'string' || !versionPattern.test(version))) throw bad('동의문 판(version)을 보내 주세요.');
  const deleted = await tx(deps.sql, async () => {
    if (records) {
      await deps.sql.query('UPDATE users SET records_consent_at = $2, records_consent_version = $3 WHERE id = $1', [me.sub, deps.now().toISOString(), version]);
      return 0;
    }
    // 철회하면 서버 기록을 지운다 (D-031)
    const { rows } = await deps.sql.query<{ n: number }>('WITH d AS (DELETE FROM user_records WHERE user_id = $1 RETURNING 1) SELECT count(*)::int AS n FROM d', [me.sub]);
    await deps.sql.query('UPDATE users SET records_consent_at = NULL, records_consent_version = NULL WHERE id = $1', [me.sub]);
    return rows[0].n;
  });
  return json(200, { ...(await profile(deps.sql, me.sub)), deleted });
};

/** 탈퇴 — 사용자 줄을 지우면 로그인 수단·기록·기구 제보가 함께 지워진다 */
const deleteMe: Handler = async (req, _v, deps) => {
  const me = await auth(req, deps);
  await deps.sql.query('DELETE FROM users WHERE id = $1', [me.sub]);
  return json(200, { deleted: true });
};

/* ---------- 기록 동기화 (동의한 회원만) ---------- */

const getRecords: Handler = async (req, _v, deps) => {
  const me = await consented(req, deps);
  const since = req.query.since ? new Date(req.query.since) : undefined;
  if (since && Number.isNaN(since.getTime())) throw bad('since는 날짜·시각(ISO 8601)이어야 해요.');
  const serverTime = deps.now().toISOString();
  // 같은 시각에 쓴 줄을 놓치지 않게 >= (앱은 같은 종류·키면 덮어씀)
  const { rows } = await deps.sql.query<{ kind: string; key: string; data: unknown; updated_at: Date | string }>(
    `SELECT kind, key, data, updated_at FROM user_records WHERE user_id = $1 ${since ? 'AND updated_at >= $2' : 'AND data IS NOT NULL'} ORDER BY updated_at`,
    since ? [me.sub, since.toISOString()] : [me.sub],
  );
  return json(200, { records: rows.map((r) => ({ kind: r.kind, key: r.key, data: r.data, updatedAt: new Date(r.updated_at).toISOString() })), serverTime, full: !since });
};

const putRecords: Handler = async (req, _v, deps) => {
  const me = await consented(req, deps);
  const list = req.body.records;
  if (!Array.isArray(list) || list.length < 1 || list.length > maxRecordsPerPut) throw bad(`records는 1~${maxRecordsPerPut}개예요.`);
  const rows = list.map((r) => {
    const o = (typeof r === 'object' && r !== null ? r : {}) as Record<string, unknown>;
    if (typeof o.kind !== 'string' || !kindPattern.test(o.kind)) throw bad('kind가 올바르지 않아요.');
    if (typeof o.key !== 'string' || o.key.length < 1 || o.key.length > 64) throw bad('key는 1~64자예요.');
    if (!('data' in o) || o.data === undefined) throw bad('data를 보내 주세요 (지우려면 null).');
    const data = o.data === null ? null : JSON.stringify(o.data);
    if (data !== null && Buffer.byteLength(data) > maxRecordBytes) throw bad('기록 한 줄이 너무 커요 (64KB까지).');
    return { kind: o.kind, key: o.key, data };
  });
  const at = deps.now().toISOString();
  await tx(deps.sql, async () => {
    for (const r of rows) {
      await deps.sql.query(
        `INSERT INTO user_records (user_id, kind, key, data, updated_at) VALUES ($1, $2, $3, $4::jsonb, $5)
         ON CONFLICT (user_id, kind, key) DO UPDATE SET data = EXCLUDED.data, updated_at = EXCLUDED.updated_at`,
        [me.sub, r.kind, r.key, r.data, at],
      );
    }
    const { rows: n } = await deps.sql.query<{ n: number }>('SELECT count(*)::int AS n FROM user_records WHERE user_id = $1', [me.sub]);
    if (n[0].n > maxRecordsPerUser) throw new HttpError(413, 'too-many-records', '서버에 보관할 수 있는 기록 수를 넘었어요.');
  });
  return json(200, { saved: rows.length, serverTime: at });
};

// 긴 경로를 먼저
export const memberRoutes: Route<Deps>[] = [
  { method: 'post', path: '/auth/kakao', handler: kakaoLogin },
  { method: 'post', path: '/auth/refresh', handler: refresh },
  { method: 'put', path: '/me/consent', handler: putConsent },
  { method: 'get', path: '/me/records', handler: getRecords },
  { method: 'put', path: '/me/records', handler: putRecords },
  { method: 'get', path: '/me', handler: getMe },
  { method: 'delete', path: '/me', handler: deleteMe },
];
