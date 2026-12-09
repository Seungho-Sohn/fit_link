// 앱용 API (구축 계획서 4-14 라) — 익명 토큰 · 기구 제보 · 기준 데이터 · 앱 설정
import { catalogVersion, idPattern, loadCatalog } from './catalog.ts';
import { errorCode } from './db.ts';
import { findIn, HttpError, json, run, type Found, type Handler as H, type Http, type Req, type Route } from './http.ts';
import { deviceHash, signToken, verifyToken, type TokenClaims } from './jwt.ts';
import type { Sql } from './sql.ts';

export interface Deps {
  sql: Sql;
  secret: string; // JWT_SECRET
  now: () => Date;
}

export const tokenDays = 30;
const devicePattern = /^[A-Za-z0-9_-]{16,128}$/;

type Handler = H<Deps>;

/* ---------- 인증 ---------- */

/** Authorization: Bearer 토큰 → 사용자 (지워진 사용자면 401) */
async function auth(req: Req, deps: Deps): Promise<TokenClaims> {
  const m = /^Bearer\s+(\S+)$/i.exec(req.headers.authorization ?? '');
  const claims = m ? verifyToken(m[1], deps.secret, Math.floor(deps.now().getTime() / 1000)) : undefined;
  if (!claims) throw new HttpError(401, 'unauthenticated', '로그인 정보가 없거나 만료됐어요. 앱을 다시 열어 주세요.');
  const { rows } = await deps.sql.query('UPDATE users SET last_seen = now() WHERE id = $1 RETURNING id', [claims.sub]);
  if (rows.length === 0) throw new HttpError(401, 'unknown-user', '사용자 정보를 찾을 수 없어요. 앱을 다시 열어 주세요.');
  return claims;
}

/* ---------- 처리 ---------- */

const anonymous: Handler = async (req, _vars, deps) => {
  const deviceId = req.body.deviceId;
  if (typeof deviceId !== 'string' || !devicePattern.test(deviceId)) throw new HttpError(400, 'invalid-argument', '기기 ID가 올바르지 않아요.');
  const { rows } = await deps.sql.query<{ id: string }>(
    `INSERT INTO users (device_hash) VALUES ($1)
     ON CONFLICT (device_hash) DO UPDATE SET last_seen = now() RETURNING id`,
    [deviceHash(deviceId, deps.secret)],
  );
  const iat = Math.floor(deps.now().getTime() / 1000);
  const exp = iat + tokenDays * 86400;
  return json(200, { token: signToken({ sub: rows[0].id, role: 'anonymous', iat, exp }, deps.secret), userId: rows[0].id, expiresAt: new Date(exp * 1000).toISOString() });
};

const listReports: Handler = async (req, _vars, deps) => {
  const me = await auth(req, deps);
  const since = req.query.since ? new Date(req.query.since) : undefined;
  if (since && Number.isNaN(since.getTime())) throw new HttpError(400, 'invalid-argument', 'since는 날짜·시각(ISO 8601)이어야 해요.');
  const serverTime = deps.now().toISOString();
  const { rows } = await deps.sql.query<{ gym_id: string; gear_id: string; present: boolean; at: Date | string; mine: boolean }>(
    `SELECT gym_id, gear_id, present, at, user_id = $1 AS mine FROM gear_reports
     ${since ? 'WHERE at > $2' : ''} ORDER BY at`,
    since ? [me.sub, since.toISOString()] : [me.sub],
  );
  // 다른 사람의 사용자 ID는 내보내지 않는다 — 내 것인지만
  return json(200, {
    reports: rows.map((r) => ({ gym: r.gym_id, gear: r.gear_id, present: r.present, at: new Date(r.at).toISOString(), mine: r.mine })),
    serverTime,
    full: !since, // since 없이 받으면 전체 — 지운 제보는 전체를 받아야 반영됨
  });
};

const putReport: Handler = async (req, vars, deps) => {
  const me = await auth(req, deps);
  if (!idPattern.test(vars.gym) || !idPattern.test(vars.gear)) throw new HttpError(400, 'invalid-argument', '헬스장·기구 ID가 올바르지 않아요.');
  if (typeof req.body.present !== 'boolean') throw new HttpError(400, 'invalid-argument', 'present(있어요 true / 없어요 false)를 보내 주세요.');
  try {
    await deps.sql.query(
      `INSERT INTO gear_reports (user_id, gym_id, gear_id, present) VALUES ($1, $2, $3, $4)
       ON CONFLICT (user_id, gym_id, gear_id) DO UPDATE SET present = EXCLUDED.present, at = now()`,
      [me.sub, vars.gym, vars.gear, req.body.present],
    );
  } catch (e) {
    if (errorCode(e) === '23503') throw new HttpError(404, 'not-found', '헬스장이나 기구를 찾을 수 없어요.');
    throw e;
  }
  return json(200, { ok: true });
};

const deleteMine: Handler = async (req, _vars, deps) => {
  const me = await auth(req, deps);
  const { rows } = await deps.sql.query<{ n: number }>('WITH d AS (DELETE FROM gear_reports WHERE user_id = $1 RETURNING 1) SELECT count(*)::int AS n FROM d', [me.sub]);
  return json(200, { deleted: rows[0].n });
};

const catalog: Handler = async (req, _vars, deps) => {
  await auth(req, deps);
  const version = await catalogVersion(deps.sql);
  const have = req.query.version === undefined ? -1 : Number(req.query.version);
  if (Number.isInteger(have) && have >= version) return json(200, { version, changed: false });
  return json(200, { ...(await loadCatalog(deps.sql)), changed: true });
};

const appConfig: Handler = async (_req, _vars, deps) => {
  const now = deps.now().toISOString();
  const [config, notices] = await Promise.all([
    deps.sql.query<{ key: string; value: unknown }>('SELECT key, value FROM app_config ORDER BY key'),
    deps.sql.query<{ id: number | string; title: string; body: string; starts_at: Date | string; ends_at: Date | string | null }>(
      'SELECT id, title, body, starts_at, ends_at FROM notices WHERE starts_at <= $1 AND (ends_at IS NULL OR ends_at > $1) ORDER BY starts_at DESC',
      [now],
    ),
  ]);
  return json(200, {
    config: Object.fromEntries(config.rows.map((r) => [r.key, r.value])),
    notices: notices.rows.map((n) => ({
      id: Number(n.id),
      title: n.title,
      body: n.body,
      startsAt: new Date(n.starts_at).toISOString(),
      endsAt: n.ends_at === null ? null : new Date(n.ends_at).toISOString(),
    })),
  });
};

// 긴 경로를 먼저 (끝부분으로 맞추므로 '/gear-reports/mine'이 '/gear-reports'보다 먼저)
export const routes: Route<Deps>[] = [
  { method: 'post', path: '/auth/anonymous', handler: anonymous },
  { method: 'put', path: '/gear-reports/:gym/:gear', handler: putReport },
  { method: 'delete', path: '/gear-reports/mine', handler: deleteMine },
  { method: 'get', path: '/gear-reports', handler: listReports },
  { method: 'get', path: '/catalog', handler: catalog },
  { method: 'get', path: '/app-config', handler: appConfig },
];

export const findRoute = (req: Req): Found<Deps> | Http => findIn(routes, req);

export const handle = (req: Req, deps: Deps, found: Found<Deps> | Http = findRoute(req)): Promise<Http> => run(found, req, deps);
