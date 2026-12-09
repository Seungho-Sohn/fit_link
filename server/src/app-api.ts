// 앱용 API (구축 계획서 4-14 라) — 익명 토큰 · 기구 제보 · 기준 데이터 · 앱 설정
import { errorCode } from './db.ts';
import { fail, HttpError, json, matchPath, type Http, type Req } from './http.ts';
import { deviceHash, signToken, verifyToken, type TokenClaims } from './jwt.ts';
import type { Sql } from './sql.ts';

export interface Deps {
  sql: Sql;
  secret: string; // JWT_SECRET
  now: () => Date;
}

export const tokenDays = 30;
const idPattern = /^[a-z0-9][a-z0-9-]{0,63}$/;
const devicePattern = /^[A-Za-z0-9_-]{16,128}$/;

type Handler = (req: Req, vars: Record<string, string>, deps: Deps) => Promise<Http>;
interface Route {
  method: string;
  path: string;
  handler: Handler;
}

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
  const { rows: meta } = await deps.sql.query<{ version: number }>('SELECT version FROM catalog_meta');
  const version = Number(meta[0]?.version ?? 0);
  const have = req.query.version === undefined ? -1 : Number(req.query.version);
  if (Number.isInteger(have) && have >= version) return json(200, { version, changed: false });
  const [gyms, gear, exercises, gymGear] = await Promise.all([
    deps.sql.query<Record<string, unknown>>('SELECT id, name, lat, lng, area, rating, hours, perk, chain FROM gyms ORDER BY id'),
    deps.sql.query<Record<string, unknown>>('SELECT id, brand, line, name_ko, name_en, category, drive, target FROM gear_catalog ORDER BY id'),
    deps.sql.query<Record<string, unknown>>('SELECT id, name, part, needs FROM exercises ORDER BY id'),
    deps.sql.query<{ gym_id: string; gear_id: string }>('SELECT gym_id, gear_id FROM gym_gear ORDER BY gym_id, gear_id'),
  ]);
  const owned: Record<string, string[]> = {};
  for (const r of gymGear.rows) (owned[r.gym_id] ??= []).push(r.gear_id);
  return json(200, {
    version,
    changed: true,
    gyms: gyms.rows.map((g) => ({ ...g, lat: Number(g.lat), lng: Number(g.lng), rating: g.rating === null ? null : Number(g.rating) })),
    gear: gear.rows.map((g) => ({ id: g.id, brand: g.brand, line: g.line, nameKo: g.name_ko, nameEn: g.name_en, category: g.category, drive: g.drive, target: g.target })),
    exercises: exercises.rows,
    gymGear: owned,
  });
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
export const routes: Route[] = [
  { method: 'post', path: '/auth/anonymous', handler: anonymous },
  { method: 'put', path: '/gear-reports/:gym/:gear', handler: putReport },
  { method: 'delete', path: '/gear-reports/mine', handler: deleteMine },
  { method: 'get', path: '/gear-reports', handler: listReports },
  { method: 'get', path: '/catalog', handler: catalog },
  { method: 'get', path: '/app-config', handler: appConfig },
];

/** 경로에 맞는 처리 (DB 연결 전에 판단) */
export function findRoute(req: Req): { route: Route; vars: Record<string, string> } | Http {
  let pathMatched = false;
  for (const route of routes) {
    const vars = matchPath(route.path, req.path);
    if (!vars) continue;
    if (route.method === req.method) return { route, vars };
    pathMatched = true;
  }
  return pathMatched ? fail(405, 'method-not-allowed', '이 주소에서는 지원하지 않는 요청이에요.') : fail(404, 'not-found', '없는 주소예요.');
}

export async function handle(req: Req, deps: Deps, found = findRoute(req)): Promise<Http> {
  if ('statusCode' in found) return found;
  try {
    return await found.route.handler(req, found.vars, deps);
  } catch (e) {
    if (e instanceof HttpError) return fail(e.status, e.code, e.message);
    throw e;
  }
}
