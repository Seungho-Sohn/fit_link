// 관리자 API (구축 계획서 4-8 다 · 4-14 라·마) — 관리자 웹 v1이 쓴다. 모든 변경은 audit_logs에.
// 로그인: 이메일·비밀번호 → (처음이면 OTP 등록) → OTP 6자리 → 8시간 토큰. 권한: view(보기) < ops(운영) < full(전체 + 관리자 계정).
import { kstDay, parseAiSettings } from './ai.ts';
import {
  base32,
  checkTotp,
  hashPassword,
  newTotpKey,
  openSecret,
  otpauthUri,
  passwordError,
  sameText,
  sealSecret,
  verifyPassword,
} from './auth-crypto.ts';
import { bumpCatalog, checkId, exerciseIn, gearIn, gearList, gymIn, loadCatalog, setGymGear, upsertExercise, upsertGear, upsertGym } from './catalog.ts';
import { nicknamePattern } from './community-api.ts';
import { setOperatorGear } from './operator-api.ts';
import { notify } from './notify.ts';

/** 운영자 목록에 있는 기구에 회원 "없어요"가 이만큼이면 관리자 웹 "확인 필요" (D-035) */
export const operatorCheckAt = 2;
import { errorCode } from './db.ts';
import { findIn, HttpError, json, run, type Found, type Http, type Req, type Route } from './http.ts';
import { signJwt, verifyJwt } from './jwt.ts';
import { kakaoSettingsError } from './kakao.ts';
import type { Sql } from './sql.ts';

export interface AdminDeps {
  sql: Sql;
  secret: string; // ADMIN_SECRET — 관리자 토큰 서명 + OTP 비밀 암호화
  bootstrap?: string; // ADMIN_BOOTSTRAP — 첫 관리자를 만들 때만 넣고 바로 지움
  now: () => Date;
}

export type AdminRole = 'full' | 'ops' | 'view';
const rank: Record<AdminRole, number> = { view: 0, ops: 1, full: 2 };
export const sessionHours = 8, ticketMinutes = 5, maxFailures = 5, lockMinutes = 15;

interface AdminRow {
  id: string;
  email: string;
  role: AdminRole;
  password_hash: string;
  totp_secret_enc: string | null;
  totp_confirmed_at: Date | string | null;
  totp_last_step: number | string | null;
  failed_logins: number;
  locked_until: Date | string | null;
  disabled_at: Date | string | null;
  password_changed_at: Date | string;
  last_login_at: Date | string | null;
}

type Handler = (req: Req, vars: Record<string, string>, deps: AdminDeps) => Promise<Http>;

/* ---------- 공통 ---------- */

const sec = (deps: AdminDeps) => Math.floor(deps.now().getTime() / 1000);
const iso = (v: Date | string | null) => (v === null ? null : new Date(v).toISOString());
const bad = (msg: string) => new HttpError(400, 'invalid-argument', msg);
const emailPattern = /^[^\s@]{1,64}@[^\s@]{1,255}\.[^\s@]{2,}$/;

function email(v: unknown): string {
  if (typeof v !== 'string' || !emailPattern.test(v.trim())) throw bad('이메일 형식이 올바르지 않아요.');
  return v.trim().toLowerCase();
}

function role(v: unknown): AdminRole {
  if (v !== 'full' && v !== 'ops' && v !== 'view') throw bad('권한은 full(전체) · ops(운영) · view(보기) 중 하나예요.');
  return v;
}

/** 지우기·이상 제보 정리 등은 사유를 남긴다 (D-022 원칙) */
function reason(req: Req, required = true): string | null {
  const r = req.body.reason;
  if (r === undefined || r === null || r === '') {
    if (required) throw bad('사유를 적어 주세요.');
    return null;
  }
  if (typeof r !== 'string' || r.trim().length < 2 || r.trim().length > 200) throw bad('사유는 2~200자로 적어 주세요.');
  return r.trim();
}

async function audit(sql: Sql, adminId: string | null, action: string, target: string | null = null, why: string | null = null, detail: unknown = null) {
  await sql.query('INSERT INTO audit_logs (admin_id, action, target, reason, detail) VALUES ($1, $2, $3, $4, $5)', [
    adminId,
    action,
    target,
    why,
    detail === null ? null : JSON.stringify(detail),
  ]);
}

/** 한 트랜잭션으로 (변경 + 감사 기록이 함께 성공하거나 함께 취소) */
async function tx<T>(sql: Sql, work: () => Promise<T>, { rollback = false } = {}): Promise<T> {
  await sql.exec('BEGIN');
  try {
    const out = await work();
    await sql.exec(rollback ? 'ROLLBACK' : 'COMMIT');
    return out;
  } catch (e) {
    await sql.exec('ROLLBACK').catch(() => undefined);
    throw e;
  }
}

const findAdmin = async (sql: Sql, where: 'id' | 'email', v: string): Promise<AdminRow | undefined> =>
  (await sql.query<AdminRow>(`SELECT * FROM admins WHERE ${where === 'id' ? 'id' : 'email'} = $1`, [v])).rows[0];

function bearer(req: Req): string | undefined {
  return /^Bearer\s+(\S+)$/i.exec(req.headers.authorization ?? '')?.[1];
}

/** 로그인한 관리자 (권한 확인 포함) */
async function session(req: Req, deps: AdminDeps, need: AdminRole): Promise<AdminRow> {
  const t = bearer(req);
  const c = t ? verifyJwt(t, deps.secret, sec(deps)) : undefined;
  const unauth = new HttpError(401, 'unauthenticated', '다시 로그인해 주세요.');
  if (!c || c.kind !== 'admin' || c.stage !== 'session' || typeof c.sub !== 'string') throw unauth;
  const a = await findAdmin(deps.sql, 'id', c.sub);
  if (!a || a.disabled_at !== null) throw unauth;
  // 비밀번호를 바꾸면 그 전에 받은 토큰은 무효
  if ((c.iat as number) < Math.floor(new Date(a.password_changed_at).getTime() / 1000)) throw unauth;
  if (rank[a.role] < rank[need]) throw new HttpError(403, 'forbidden', '이 작업을 할 권한이 없어요.');
  return a;
}

/** 비밀번호까지 통과한 단계 (OTP 등록·확인용, 5분) */
async function ticket(req: Req, deps: AdminDeps): Promise<AdminRow> {
  const t = bearer(req);
  const c = t ? verifyJwt(t, deps.secret, sec(deps)) : undefined;
  if (!c || c.kind !== 'admin' || c.stage !== 'pending' || typeof c.sub !== 'string') throw new HttpError(401, 'unauthenticated', '처음부터 다시 로그인해 주세요.');
  const a = await findAdmin(deps.sql, 'id', c.sub);
  if (!a || a.disabled_at !== null) throw new HttpError(401, 'unauthenticated', '처음부터 다시 로그인해 주세요.');
  return a;
}

/** 실패 횟수 → 5번이면 15분 잠금 */
async function failed(deps: AdminDeps, a: AdminRow, action: string) {
  const n = a.failed_logins + 1;
  const lock = n >= maxFailures ? new Date(deps.now().getTime() + lockMinutes * 60_000).toISOString() : null;
  await deps.sql.query('UPDATE admins SET failed_logins = $2, locked_until = COALESCE($3, locked_until) WHERE id = $1', [a.id, lock ? 0 : n, lock]);
  await audit(deps.sql, a.id, action, a.email, null, lock ? { locked: true } : null);
}

const isLocked = (a: AdminRow, deps: AdminDeps) => a.locked_until !== null && new Date(a.locked_until).getTime() > deps.now().getTime();
const locked = () => new HttpError(423, 'locked', `여러 번 틀려서 ${lockMinutes}분 동안 잠겼어요. 잠시 후 다시 시도해 주세요.`);

let dummyHash: Promise<string> | undefined; // 없는 이메일도 같은 시간이 걸리게

/* ---------- 로그인 ---------- */

const bootstrap: Handler = async (req, _v, deps) => {
  // 값이 없으면 주소가 없는 것처럼 (평소에는 디폴트 파라미터에서 지워 둔다)
  if (!deps.bootstrap || deps.bootstrap.length < 16) throw new HttpError(404, 'not-found', '없는 주소예요.');
  if (typeof req.body.token !== 'string' || !sameText(req.body.token, deps.bootstrap)) throw new HttpError(403, 'forbidden', '준비 값이 맞지 않아요.');
  const e = email(req.body.email);
  const pwErr = passwordError(req.body.password);
  if (pwErr) throw bad(pwErr);
  const hash = await hashPassword(req.body.password as string);
  return tx(deps.sql, async () => {
    const { rows } = await deps.sql.query<{ n: number }>('SELECT count(*)::int AS n FROM admins');
    if (rows[0].n > 0) throw new HttpError(409, 'already-initialized', '이미 관리자가 있어요. ADMIN_BOOTSTRAP 값을 지워 주세요.');
    const { rows: made } = await deps.sql.query<{ id: string }>("INSERT INTO admins (email, password_hash, role, password_changed_at) VALUES ($1, $2, 'full', $3) RETURNING id", [e, hash, deps.now().toISOString()]);
    await audit(deps.sql, made[0].id, 'admin.bootstrap', e);
    return json(200, { ok: true, next: 'login' });
  });
};

const login: Handler = async (req, _v, deps) => {
  const pw = typeof req.body.password === 'string' ? req.body.password : '';
  const e = typeof req.body.email === 'string' ? req.body.email.trim().toLowerCase() : '';
  const a = e ? await findAdmin(deps.sql, 'email', e) : undefined;
  const wrong = new HttpError(401, 'invalid-login', '이메일이나 비밀번호가 맞지 않아요.');
  if (!a || a.disabled_at !== null) {
    await verifyPassword(pw, await (dummyHash ??= hashPassword('not-a-real-password')));
    throw wrong;
  }
  if (isLocked(a, deps)) throw locked();
  if (!(await verifyPassword(pw, a.password_hash))) {
    await failed(deps, a, 'admin.login-failed');
    throw wrong;
  }
  await deps.sql.query('UPDATE admins SET failed_logins = 0 WHERE id = $1', [a.id]);
  const iat = sec(deps);
  return json(200, {
    ticket: signJwt({ kind: 'admin', stage: 'pending', sub: a.id, iat, exp: iat + ticketMinutes * 60 }, deps.secret),
    next: a.totp_confirmed_at === null ? 'enroll' : 'totp',
  });
};

const enroll: Handler = async (req, _v, deps) => {
  const a = await ticket(req, deps);
  if (a.totp_confirmed_at !== null) throw new HttpError(409, 'already-enrolled', '이미 OTP를 등록했어요. 앱의 6자리 코드를 넣어 주세요.');
  const key = newTotpKey();
  await deps.sql.query('UPDATE admins SET totp_secret_enc = $2, totp_last_step = NULL WHERE id = $1', [a.id, sealSecret(key, deps.secret)]);
  return json(200, { otpauthUri: otpauthUri(key, a.email), secret: base32(key) });
};

const verify: Handler = async (req, _v, deps) => {
  const a = await ticket(req, deps);
  if (isLocked(a, deps)) throw locked();
  const key = a.totp_secret_enc ? openSecret(a.totp_secret_enc, deps.secret) : undefined;
  if (!key) throw new HttpError(409, 'not-enrolled', 'OTP를 먼저 등록해 주세요.');
  const step = checkTotp(key, req.body.code, sec(deps), a.totp_last_step === null ? null : Number(a.totp_last_step));
  if (step === undefined) {
    await failed(deps, a, 'admin.otp-failed');
    throw new HttpError(401, 'invalid-code', 'OTP 코드가 맞지 않아요. 앱에 보이는 지금 코드를 넣어 주세요.');
  }
  await deps.sql.query(
    'UPDATE admins SET totp_last_step = $2, totp_confirmed_at = COALESCE(totp_confirmed_at, now()), failed_logins = 0, last_login_at = now() WHERE id = $1',
    [a.id, step],
  );
  await audit(deps.sql, a.id, a.totp_confirmed_at === null ? 'admin.otp-enrolled' : 'admin.login', a.email);
  const iat = sec(deps);
  const exp = iat + sessionHours * 3600;
  return json(200, {
    token: signJwt({ kind: 'admin', stage: 'session', sub: a.id, iat, exp }, deps.secret),
    expiresAt: new Date(exp * 1000).toISOString(),
    admin: { id: a.id, email: a.email, role: a.role },
  });
};

const me: Handler = async (req, _v, deps) => {
  const a = await session(req, deps, 'view');
  return json(200, { id: a.id, email: a.email, role: a.role });
};

const changePassword: Handler = async (req, _v, deps) => {
  const a = await session(req, deps, 'view');
  if (typeof req.body.current !== 'string' || !(await verifyPassword(req.body.current, a.password_hash))) throw new HttpError(401, 'invalid-login', '지금 비밀번호가 맞지 않아요.');
  const pwErr = passwordError(req.body.next);
  if (pwErr) throw bad(pwErr);
  const hash = await hashPassword(req.body.next as string);
  await tx(deps.sql, async () => {
    await deps.sql.query('UPDATE admins SET password_hash = $2, password_changed_at = $3 WHERE id = $1', [a.id, hash, deps.now().toISOString()]);
    await audit(deps.sql, a.id, 'admin.password-changed', a.email);
  });
  return json(200, { ok: true, next: 'login' });
};

/* ---------- 대시보드 (집계만, D-022) ---------- */

const dashboard: Handler = async (req, _v, deps) => {
  await session(req, deps, 'view');
  const now = deps.now().getTime();
  const day = new Date(now - 86400_000).toISOString(), week = new Date(now - 7 * 86400_000).toISOString();
  const { rows } = await deps.sql.query<Record<string, number>>(
    `SELECT (SELECT count(*) FROM users)::int AS users,
            (SELECT count(*) FROM users WHERE last_seen > $1)::int AS "active1d",
            (SELECT count(*) FROM users WHERE last_seen > $2)::int AS "active7d",
            (SELECT count(*) FROM gear_reports)::int AS reports,
            (SELECT count(*) FROM gear_reports WHERE at > $2)::int AS "reports7d",
            (SELECT count(*) FROM gyms)::int AS gyms,
            (SELECT count(*) FROM gear_catalog)::int AS gear,
            (SELECT version FROM catalog_meta)::int AS "catalogVersion",
            (SELECT count(*) FROM users WHERE kind = 'member')::int AS members,
            (SELECT count(*) FROM users WHERE records_consent_at IS NOT NULL)::int AS "recordsConsent",
            (SELECT coalesce(sum(calls), 0) FROM ai_daily WHERE day = $3::date)::int AS "aiToday",
            (SELECT count(*) FROM posts WHERE created_at > $1)::int AS "posts1d",
            ((SELECT count(DISTINCT post_id) FROM post_reports WHERE NOT resolved) + (SELECT count(DISTINCT comment_id) FROM comment_reports WHERE NOT resolved))::int AS "communityReported",
            (SELECT count(*) FROM operators WHERE status = 'pending')::int AS "operatorsPending",
            (SELECT count(*) FROM pt_requests WHERE status = 'pending')::int AS "ptPending",
            (SELECT count(DISTINCT user_id) FROM push_tokens)::int AS "pushMembers",
            (SELECT count(*) FROM notifications WHERE push_state = 'sent' AND created_at > $1)::int AS "pushSent1d",
            (SELECT count(*) FROM notifications WHERE push_state IN ('failed', 'expired') AND created_at > $1)::int AS "pushFailed1d",
            (SELECT count(*) FROM notifications WHERE push_state = 'pending')::int AS "pushPending"`,
    [day, week, kstDay(deps.now())],
  );
  const { rows: miss } = await deps.sql.query<{ value: unknown }>("SELECT value FROM login_settings WHERE key = 'kakaoKeyMiss'");
  return json(200, { ...rows[0], kakaoKeyMiss: miss[0]?.value ?? null });
};

/* ---------- AI 사용량 (N6) — 횟수·토큰만 (질문·사진은 저장하지 않음) ---------- */

const aiUsage: Handler = async (req, _v, deps) => {
  await session(req, deps, 'view');
  const today = kstDay(deps.now());
  const from = kstDay(new Date(deps.now().getTime() - 13 * 86400_000));
  const [cfg, days, users] = await Promise.all([
    deps.sql.query<{ value: unknown }>("SELECT value FROM app_config WHERE key = 'ai'"),
    deps.sql.query<{ day: string; feature: string; calls: number; failures: number; prompt_tokens: string | number; completion_tokens: string | number }>(
      "SELECT to_char(day, 'YYYY-MM-DD') AS day, feature, calls, failures, prompt_tokens, completion_tokens FROM ai_daily WHERE day >= $1::date ORDER BY day DESC, feature",
      [from],
    ),
    deps.sql.query<{ feature: string; n: number; full: number }>(
      `SELECT u.feature, count(*)::int AS n,
              count(*) FILTER (WHERE u.count >= coalesce((c.value -> u.feature ->> 'perUser')::int, 0))::int AS full
         FROM ai_usage u LEFT JOIN app_config c ON c.key = 'ai'
        WHERE u.day = $1::date GROUP BY u.feature ORDER BY u.feature`,
      [today],
    ),
  ]);
  return json(200, {
    today,
    settings: parseAiSettings(cfg.rows[0]?.value),
    days: days.rows.map((r) => ({
      day: r.day,
      feature: r.feature,
      calls: r.calls,
      failures: r.failures,
      promptTokens: Number(r.prompt_tokens),
      completionTokens: Number(r.completion_tokens),
    })),
    usersToday: users.rows.map((r) => ({ feature: r.feature, users: r.n, reachedLimit: r.full })),
  });
};

/* ---------- 기준 데이터 ---------- */

const getCatalog: Handler = async (req, _v, deps) => {
  await session(req, deps, 'view');
  return json(200, await loadCatalog(deps.sql, { operators: false })); // 관리자 웹은 기본 목록을 고침 (운영자 목록은 "운영자" 화면)
};

const putGym: Handler = async (req, v, deps) => {
  const a = await session(req, deps, 'ops');
  const g = gymIn(v.id, req.body);
  const gear = req.body.gear === undefined ? undefined : gearList(req.body.gear);
  try {
    await tx(deps.sql, async () => {
      await upsertGym(deps.sql, g);
      if (gear) await setGymGear(deps.sql, g.id, gear);
      await bumpCatalog(deps.sql);
      await audit(deps.sql, a.id, 'gym.save', g.id, reason(req, false), { ...g, gear });
    });
  } catch (e) {
    throw dbConflict(e, '같은 이름의 헬스장이 이미 있거나, 없는 기구ID가 있어요.');
  }
  return json(200, { ok: true });
};

const putGear: Handler = async (req, v, deps) => {
  const a = await session(req, deps, 'ops');
  const g = gearIn(v.id, req.body);
  await tx(deps.sql, async () => {
    await upsertGear(deps.sql, g);
    await bumpCatalog(deps.sql);
    await audit(deps.sql, a.id, 'gear.save', g.id, reason(req, false), g);
  });
  return json(200, { ok: true });
};

const putExercise: Handler = async (req, v, deps) => {
  const a = await session(req, deps, 'ops');
  const e = exerciseIn(v.id, req.body);
  await tx(deps.sql, async () => {
    await upsertExercise(deps.sql, e);
    await bumpCatalog(deps.sql);
    await audit(deps.sql, a.id, 'exercise.save', e.id, reason(req, false), e);
  });
  return json(200, { ok: true });
};

/** 헬스장·기구 삭제는 그 제보도 함께 지워진다 — 사유 필수, 지운 제보 수를 기록 */
function remover(table: 'gyms' | 'gear_catalog' | 'exercises', action: string, reportCol?: 'gym_id' | 'gear_id'): Handler {
  return async (req, v, deps) => {
    const a = await session(req, deps, 'ops');
    const id = checkId(v.id);
    const why = reason(req);
    const out = await tx(deps.sql, async () => {
      const reports = reportCol ? (await deps.sql.query<{ n: number }>(`SELECT count(*)::int AS n FROM gear_reports WHERE ${reportCol} = $1`, [id])).rows[0].n : 0;
      const { rows } = await deps.sql.query(`DELETE FROM ${table} WHERE id = $1 RETURNING id`, [id]);
      if (rows.length === 0) throw new HttpError(404, 'not-found', '찾을 수 없어요.');
      await bumpCatalog(deps.sql);
      await audit(deps.sql, a.id, action, id, why, { reportsRemoved: reports });
      return { ok: true, reportsRemoved: reports };
    });
    return json(200, out);
  };
}

/** CSV 4종을 한 번에 바꾸기 (관리자 웹이 CSV를 검사해 JSON으로 보냄). dryRun이면 바뀔 내용만 세고 취소. */
const importCatalog: Handler = async (req, _v, deps) => {
  const a = await session(req, deps, 'ops');
  const b = req.body;
  if (!Array.isArray(b.gyms) || !Array.isArray(b.gear) || !Array.isArray(b.exercises) || typeof b.gymGear !== 'object' || b.gymGear === null) {
    throw bad('gyms · gear · exercises · gymGear를 모두 보내 주세요.');
  }
  const gyms = (b.gyms as Record<string, unknown>[]).map((g) => gymIn(g.id as string, g));
  const gear = (b.gear as Record<string, unknown>[]).map((g) => gearIn(g.id as string, g));
  const exercises = (b.exercises as Record<string, unknown>[]).map((e) => exerciseIn(e.id as string, e));
  const owned = Object.entries(b.gymGear as Record<string, unknown>).map(([gym, list]) => [checkId(gym, '헬스장ID'), gearList(list)] as const);
  const dryRun = b.dryRun === true;
  const why = dryRun ? null : reason(req);
  const ids = (xs: { id: string }[]) => xs.map((x) => x.id);
  try {
    const out = await tx(
      deps.sql,
      async () => {
        const count = async (q: string, p: unknown[]) => (await deps.sql.query<{ n: number }>(q, p)).rows[0].n;
        const reportsRemoved = await count('SELECT count(*)::int AS n FROM gear_reports WHERE NOT (gym_id = ANY($1)) OR NOT (gear_id = ANY($2))', [ids(gyms), ids(gear)]);
        const removed = {
          gyms: await count('SELECT count(*)::int AS n FROM gyms WHERE NOT (id = ANY($1))', [ids(gyms)]),
          gear: await count('SELECT count(*)::int AS n FROM gear_catalog WHERE NOT (id = ANY($1))', [ids(gear)]),
          exercises: await count('SELECT count(*)::int AS n FROM exercises WHERE NOT (id = ANY($1))', [ids(exercises)]),
        };
        await deps.sql.query('DELETE FROM gyms WHERE NOT (id = ANY($1))', [ids(gyms)]);
        await deps.sql.query('DELETE FROM gear_catalog WHERE NOT (id = ANY($1))', [ids(gear)]);
        await deps.sql.query('DELETE FROM exercises WHERE NOT (id = ANY($1))', [ids(exercises)]);
        for (const g of gear) await upsertGear(deps.sql, g);
        for (const g of gyms) await upsertGym(deps.sql, g);
        for (const e of exercises) await upsertExercise(deps.sql, e);
        for (const g of gyms) await setGymGear(deps.sql, g.id, []);
        for (const [gym, list] of owned) await setGymGear(deps.sql, gym, list);
        const summary = { gyms: gyms.length, gear: gear.length, exercises: exercises.length, gymGear: owned.reduce((n, [, l]) => n + l.length, 0), removed, reportsRemoved };
        if (!dryRun) {
          await bumpCatalog(deps.sql);
          await audit(deps.sql, a.id, 'catalog.import', null, why, summary);
        }
        return summary;
      },
      { rollback: dryRun },
    );
    return json(200, { ...out, dryRun });
  } catch (e) {
    throw dbConflict(e, '헬스장 이름이 겹치거나, 보유 기구에 없는 헬스장·기구ID가 있어요.');
  }
};

/** 고유 키·연결 위반 → 400 (그 밖의 오류는 그대로) */
function dbConflict(e: unknown, msg: string): unknown {
  const code = errorCode(e);
  return code === '23505' || code === '23503' || code === '23514' ? new HttpError(400, 'conflict', msg) : e;
}

/* ---------- 제보 검토 ---------- */

const listReports: Handler = async (req, _v, deps) => {
  await session(req, deps, 'view');
  const { rows } = await deps.sql.query<Record<string, unknown>>(
    `SELECT r.gym_id, g.name AS gym_name, r.gear_id, c.name_ko AS gear_name,
            count(*) FILTER (WHERE r.present)::int AS yes, count(*) FILTER (WHERE NOT r.present)::int AS no, max(r.at) AS last_at
     FROM gear_reports r JOIN gyms g ON g.id = r.gym_id JOIN gear_catalog c ON c.id = r.gear_id
     GROUP BY r.gym_id, g.name, r.gear_id, c.name_ko ORDER BY max(r.at) DESC`,
  );
  return json(200, {
    reports: rows.map((r) => ({ gym: r.gym_id, gymName: r.gym_name, gear: r.gear_id, gearName: r.gear_name, yes: r.yes, no: r.no, lastAt: iso(r.last_at as string) })),
  });
};

const clearReports: Handler = async (req, v, deps) => {
  const a = await session(req, deps, 'ops');
  const gym = checkId(v.gym, '헬스장ID'), gear = checkId(v.gear, '기구ID');
  const why = reason(req);
  const n = await tx(deps.sql, async () => {
    const { rows } = await deps.sql.query<{ n: number }>('WITH d AS (DELETE FROM gear_reports WHERE gym_id = $1 AND gear_id = $2 RETURNING 1) SELECT count(*)::int AS n FROM d', [gym, gear]);
    await audit(deps.sql, a.id, 'reports.clear', `${gym}/${gear}`, why, { deleted: rows[0].n });
    return rows[0].n;
  });
  return json(200, { deleted: n });
};

/* ---------- 공지 · 앱 설정 ---------- */

function noticeIn(b: Record<string, unknown>) {
  const title = typeof b.title === 'string' ? b.title.trim() : '';
  const body = typeof b.body === 'string' ? b.body.trim() : '';
  if (title.length < 1 || title.length > 100) throw bad('제목은 1~100자예요.');
  if (body.length < 1 || body.length > 5000) throw bad('본문은 1~5,000자예요.');
  const when = (v: unknown, what: string) => {
    if (v === undefined || v === null || v === '') return null;
    const d = new Date(String(v));
    if (Number.isNaN(d.getTime())) throw bad(`${what}은(는) 날짜·시각이어야 해요.`);
    return d.toISOString();
  };
  const startsAt = when(b.startsAt, '시작');
  const endsAt = when(b.endsAt, '끝');
  if (startsAt && endsAt && endsAt <= startsAt) throw bad('끝이 시작보다 뒤여야 해요.');
  return { title, body, startsAt, endsAt };
}

const noticeRow = (n: Record<string, unknown>) => ({ id: Number(n.id), title: n.title, body: n.body, startsAt: iso(n.starts_at as string), endsAt: iso(n.ends_at as string | null), createdAt: iso(n.created_at as string) });

const listNotices: Handler = async (req, _v, deps) => {
  await session(req, deps, 'view');
  const { rows } = await deps.sql.query<Record<string, unknown>>('SELECT * FROM notices ORDER BY starts_at DESC, id DESC');
  return json(200, { notices: rows.map(noticeRow) });
};

const createNotice: Handler = async (req, _v, deps) => {
  const a = await session(req, deps, 'ops');
  const n = noticeIn(req.body);
  const row = await tx(deps.sql, async () => {
    const { rows } = await deps.sql.query<Record<string, unknown>>(
      'INSERT INTO notices (title, body, starts_at, ends_at) VALUES ($1, $2, $3, $4) RETURNING *',
      [n.title, n.body, n.startsAt ?? deps.now().toISOString(), n.endsAt],
    );
    await audit(deps.sql, a.id, 'notice.create', String(rows[0].id), null, n);
    return rows[0];
  });
  return json(200, noticeRow(row));
};

const updateNotice: Handler = async (req, v, deps) => {
  const a = await session(req, deps, 'ops');
  const n = noticeIn(req.body);
  if (!/^\d+$/.test(v.id)) throw bad('공지 번호가 올바르지 않아요.');
  const row = await tx(deps.sql, async () => {
    const { rows } = await deps.sql.query<Record<string, unknown>>(
      'UPDATE notices SET title = $2, body = $3, starts_at = COALESCE($4::timestamptz, starts_at), ends_at = $5 WHERE id = $1 RETURNING *',
      [v.id, n.title, n.body, n.startsAt, n.endsAt],
    );
    if (rows.length === 0) throw new HttpError(404, 'not-found', '공지를 찾을 수 없어요.');
    await audit(deps.sql, a.id, 'notice.update', v.id, null, n);
    return rows[0];
  });
  return json(200, noticeRow(row));
};

const deleteNotice: Handler = async (req, v, deps) => {
  const a = await session(req, deps, 'ops');
  if (!/^\d+$/.test(v.id)) throw bad('공지 번호가 올바르지 않아요.');
  await tx(deps.sql, async () => {
    const { rows } = await deps.sql.query<Record<string, unknown>>('DELETE FROM notices WHERE id = $1 RETURNING title', [v.id]);
    if (rows.length === 0) throw new HttpError(404, 'not-found', '공지를 찾을 수 없어요.');
    await audit(deps.sql, a.id, 'notice.delete', v.id, reason(req, false), { title: rows[0].title });
  });
  return json(200, { ok: true });
};

const configKey = /^[a-zA-Z][a-zA-Z0-9_.-]{0,63}$/;

const listConfig: Handler = async (req, _v, deps) => {
  await session(req, deps, 'view');
  const { rows } = await deps.sql.query<{ key: string; value: unknown; updated_at: string }>('SELECT key, value, updated_at FROM app_config ORDER BY key');
  return json(200, { config: rows.map((r) => ({ key: r.key, value: r.value, updatedAt: iso(r.updated_at) })) });
};

const putConfig: Handler = async (req, v, deps) => {
  const a = await session(req, deps, 'ops');
  if (!configKey.test(v.key)) throw bad('설정 이름은 영문으로 시작하는 64자 이내예요.');
  if (!('value' in req.body) || req.body.value === undefined) throw bad('value를 보내 주세요.');
  const value = JSON.stringify(req.body.value);
  if (value.length > 10_000) throw bad('설정값이 너무 커요 (10KB까지).');
  await tx(deps.sql, async () => {
    const { rows: before } = await deps.sql.query<{ value: unknown }>('SELECT value FROM app_config WHERE key = $1', [v.key]);
    await deps.sql.query(
      'INSERT INTO app_config (key, value) VALUES ($1, $2::jsonb) ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value, updated_at = now()',
      [v.key, value],
    );
    await audit(deps.sql, a.id, 'config.set', v.key, reason(req, false), { before: before[0]?.value ?? null, after: req.body.value });
  });
  return json(200, { ok: true });
};

const deleteConfig: Handler = async (req, v, deps) => {
  const a = await session(req, deps, 'ops');
  if (!configKey.test(v.key)) throw bad('설정 이름이 올바르지 않아요.');
  await tx(deps.sql, async () => {
    const { rows } = await deps.sql.query<{ value: unknown }>('DELETE FROM app_config WHERE key = $1 RETURNING value', [v.key]);
    if (rows.length === 0) throw new HttpError(404, 'not-found', '설정을 찾을 수 없어요.');
    await audit(deps.sql, a.id, 'config.delete', v.key, reason(req, false), { before: rows[0].value });
  });
  return json(200, { ok: true });
};

/* ---------- 회원 (N5, D-022: 개인 기록 내용은 보지 않음 — 개수만) ---------- */

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;

/** 회원 찾기 — 회원 ID(UUID) 전체 또는 닉네임 정확히 (웹 탈퇴 요청은 닉네임으로 옴 — 가입·마지막 접속 시기로 본인 확인) */
const listMembers: Handler = async (req, _v, deps) => {
  await session(req, deps, 'view');
  const q = (req.query.q ?? '').trim().toLowerCase();
  const by = !q ? null : uuidPattern.test(q) ? 'u.id = $1' : nicknamePattern.test(q) ? 'lower(u.nickname) = $1' : undefined;
  if (by === undefined) throw bad('회원 ID(UUID) 전체 또는 닉네임을 정확히 넣어 주세요.');
  const { rows } = await deps.sql.query<Record<string, unknown>>(
    `SELECT u.id, u.nickname, u.created_at, u.last_seen, u.records_consent_at,
            (SELECT array_agg(provider ORDER BY provider) FROM user_logins WHERE user_id = u.id) AS providers,
            (SELECT count(*) FROM user_records WHERE user_id = u.id AND data IS NOT NULL)::int AS records,
            (SELECT count(*) FROM gear_reports WHERE user_id = u.id)::int AS reports
     FROM users u WHERE u.kind = 'member' ${by ? `AND ${by}` : ''} ORDER BY u.created_at DESC LIMIT 100`,
    by ? [q] : [],
  );
  return json(200, {
    members: rows.map((r) => ({
      id: r.id,
      nickname: r.nickname ?? null,
      providers: (r.providers as string[] | null) ?? [],
      createdAt: iso(r.created_at as string),
      lastSeen: iso(r.last_seen as string),
      recordsConsent: r.records_consent_at !== null,
      records: r.records,
      reports: r.reports,
    })),
  });
};

/** 탈퇴 처리 (문의로 요청받았을 때) — 로그인 수단·기록·제보가 함께 지워진다 */
const deleteMember: Handler = async (req, v, deps) => {
  const a = await session(req, deps, 'full');
  if (!uuidPattern.test(v.id)) throw bad('회원 ID가 올바르지 않아요.');
  const why = reason(req);
  await tx(deps.sql, async () => {
    const { rows } = await deps.sql.query("DELETE FROM users WHERE id = $1 AND kind = 'member' RETURNING id", [v.id]);
    if (rows.length === 0) throw new HttpError(404, 'not-found', '회원을 찾을 수 없어요.');
    await audit(deps.sql, a.id, 'member.delete', v.id, why);
  });
  return json(200, { ok: true });
};

/* ---------- 커뮤니티 관리 (N7-1) — 신고·숨김 처리, 작성자 이용 제한 (회원 ID는 보여 주지 않음) ---------- */

const communityKinds = { post: { t: 'posts', reports: 'post_reports', col: 'post_id', what: '글' }, comment: { t: 'comments', reports: 'comment_reports', col: 'comment_id', what: '댓글' } } as const;
type CommunityKind = keyof typeof communityKinds;

function communityKind(v: string): (typeof communityKinds)[CommunityKind] & { kind: CommunityKind } {
  if (v !== 'post' && v !== 'comment') throw new HttpError(404, 'not-found', '없는 주소예요.');
  return { ...communityKinds[v], kind: v };
}

const listCommunity: Handler = async (req, _v, deps) => {
  await session(req, deps, 'view');
  const filter = req.query.filter ?? 'reported';
  if (!['reported', 'hidden', 'recent'].includes(filter)) throw bad('filter는 reported(신고됨) · hidden(숨김) · recent(최근) 중 하나예요.');
  const where = filter === 'reported' ? 'x.reports > 0' : filter === 'hidden' ? 'x.hidden IS NOT NULL' : 'true';
  const { rows } = await deps.sql.query<Record<string, unknown>>(
    `SELECT * FROM (
       SELECT 'post' AS kind, p.id, NULL::uuid AS post_id, p.tag, p.body, p.created_at, p.hidden, u.nickname, u.banned_until,
              (SELECT count(*) FROM post_reports r WHERE r.post_id = p.id AND NOT r.resolved)::int AS reports,
              (SELECT json_object_agg(reason, n) FROM (SELECT reason, count(*)::int AS n FROM post_reports r WHERE r.post_id = p.id AND NOT r.resolved GROUP BY reason) g) AS reasons
       FROM posts p JOIN users u ON u.id = p.user_id
       UNION ALL
       SELECT 'comment', c.id, c.post_id, NULL, c.body, c.created_at, c.hidden, u.nickname, u.banned_until,
              (SELECT count(*) FROM comment_reports r WHERE r.comment_id = c.id AND NOT r.resolved)::int,
              (SELECT json_object_agg(reason, n) FROM (SELECT reason, count(*)::int AS n FROM comment_reports r WHERE r.comment_id = c.id AND NOT r.resolved GROUP BY reason) g)
       FROM comments c JOIN users u ON u.id = c.user_id
     ) x WHERE ${where} ORDER BY ${filter === 'reported' ? 'x.reports DESC, ' : ''}x.created_at DESC LIMIT 100`,
  );
  const now = deps.now().getTime();
  return json(200, {
    items: rows.map((r) => ({
      kind: r.kind,
      id: r.id,
      postId: r.post_id,
      tag: r.tag,
      text: r.body,
      createdAt: iso(r.created_at as string),
      hidden: r.hidden,
      nickname: r.nickname ?? '회원',
      reports: r.reports,
      reasons: r.reasons ?? {},
      authorBannedUntil: r.banned_until !== null && new Date(r.banned_until as string).getTime() > now ? iso(r.banned_until as string) : null,
    })),
  });
};

/** 숨기기(hidden: true) · 되돌리기(false — 그때까지의 신고는 처리됨으로) */
const setCommunityHidden: Handler = async (req, v, deps) => {
  const a = await session(req, deps, 'ops');
  const k = communityKind(v.kind);
  if (!uuidPattern.test(v.id)) throw new HttpError(404, 'not-found', `${k.what}을(를) 찾을 수 없어요.`);
  if (typeof req.body.hidden !== 'boolean') throw bad('hidden(숨기기 true / 되돌리기 false)를 보내 주세요.');
  const why = reason(req, false);
  await tx(deps.sql, async () => {
    const { rows } = await deps.sql.query<{ user_id: string; post: string }>(
      `UPDATE ${k.t} SET hidden = $2 WHERE id = $1 RETURNING user_id, ${k.kind === 'post' ? 'id' : 'post_id'} AS post`,
      [v.id, req.body.hidden ? 'admin' : null],
    );
    if (rows.length === 0) throw new HttpError(404, 'not-found', `${k.what}을(를) 찾을 수 없어요.`);
    if (req.body.hidden) {
      await notify(deps.sql, [rows[0].user_id], {
        kind: 'community.hidden', title: `운영 정책에 따라 내 ${k.what}이 숨겨졌어요`, body: why ? `사유: ${why}` : '커뮤니티 운영 정책을 확인해 주세요.', target: `comm:${rows[0].post}`,
      }, deps.now());
    }
    if (!req.body.hidden) await deps.sql.query(`UPDATE ${k.reports} SET resolved = true WHERE ${k.col} = $1`, [v.id]);
    await audit(deps.sql, a.id, `community.${k.kind}.${req.body.hidden ? 'hide' : 'restore'}`, v.id, why);
  });
  return json(200, { ok: true });
};

const deleteCommunity: Handler = async (req, v, deps) => {
  const a = await session(req, deps, 'ops');
  const k = communityKind(v.kind);
  if (!uuidPattern.test(v.id)) throw new HttpError(404, 'not-found', `${k.what}을(를) 찾을 수 없어요.`);
  const why = reason(req);
  await tx(deps.sql, async () => {
    const { rows } = await deps.sql.query<{ body: string; user_id: string }>(`DELETE FROM ${k.t} WHERE id = $1 RETURNING body, user_id`, [v.id]);
    if (rows.length === 0) throw new HttpError(404, 'not-found', `${k.what}을(를) 찾을 수 없어요.`);
    await notify(deps.sql, [rows[0].user_id], { kind: 'community.deleted', title: `운영 정책에 따라 내 ${k.what}이 지워졌어요`, body: `사유: ${why}`, target: 'comm' }, deps.now());
    await audit(deps.sql, a.id, `community.${k.kind}.delete`, v.id, why, { text: rows[0].body.slice(0, 200) });
  });
  return json(200, { ok: true });
};

/** 작성자 이용 제한 — days 1~365, 0이면 풀기 (사유 필수) */
const banAuthor: Handler = async (req, v, deps) => {
  const a = await session(req, deps, 'ops');
  const k = communityKind(v.kind);
  if (!uuidPattern.test(v.id)) throw new HttpError(404, 'not-found', `${k.what}을(를) 찾을 수 없어요.`);
  const days = req.body.days;
  if (typeof days !== 'number' || !Number.isInteger(days) || days < 0 || days > 365) throw bad('제한 기간(days)은 0~365일이에요 (0 = 풀기).');
  const why = reason(req);
  const until = days === 0 ? null : new Date(deps.now().getTime() + days * 86400_000).toISOString();
  await tx(deps.sql, async () => {
    const { rows } = await deps.sql.query<{ nickname: string | null }>(
      `UPDATE users SET banned_until = $2 WHERE id = (SELECT user_id FROM ${k.t} WHERE id = $1) RETURNING nickname`,
      [v.id, until],
    );
    if (rows.length === 0) throw new HttpError(404, 'not-found', `${k.what}을(를) 찾을 수 없어요.`);
    await audit(deps.sql, a.id, days === 0 ? 'community.unban' : 'community.ban', rows[0].nickname ?? v.id, why, { days, via: `${k.kind}:${v.id}` });
  });
  return json(200, { bannedUntil: until });
};

/* ---------- 헬스장 운영자 (N7-2, D-035) — 신청 확인·승인, 보유 기구 바뀐 기록·되돌리기, 확인 필요 ---------- */

const operatorStatus = ['pending', 'approved', 'rejected', 'revoked'] as const;

/** 신청 목록 — 사업자번호·연락처는 확인 전화용이라 ops 이상만 */
const listOperators: Handler = async (req, _v, deps) => {
  await session(req, deps, 'ops');
  const filter = req.query.filter ?? 'pending';
  if (!['pending', 'approved', 'all'].includes(filter)) throw bad('filter는 pending(확인 대기) · approved(승인됨) · all(전체) 중 하나예요.');
  const { rows } = await deps.sql.query<Record<string, unknown>>(
    `SELECT o.id, o.gym_id, g.name AS gym_name, o.status, o.business_no, o.contact, o.note, o.reason, o.created_at, o.decided_at, u.nickname,
            cardinality(og.gear) AS gear
     FROM operators o JOIN gyms g ON g.id = o.gym_id JOIN users u ON u.id = o.user_id
     LEFT JOIN operator_gyms og ON og.gym_id = o.gym_id
     WHERE ($1 = 'all' OR o.status = $1) ORDER BY o.created_at DESC LIMIT 200`,
    [filter],
  );
  return json(200, {
    items: rows.map((r) => {
      const no = r.business_no as string;
      return {
        id: r.id,
        gym: r.gym_id,
        gymName: r.gym_name,
        status: r.status,
        businessNo: `${no.slice(0, 3)}-${no.slice(3, 5)}-${no.slice(5)}`,
        contact: r.contact,
        note: r.note,
        reason: r.reason,
        nickname: r.nickname ?? null,
        createdAt: iso(r.created_at as string),
        decidedAt: iso(r.decided_at as string | null),
        gear: r.gear === null ? null : Number(r.gear),
      };
    }),
  });
};

/** 승인(approved) · 거절(rejected, 확인 대기만) · 해제(revoked, 승인된 것만) — 거절·해제는 사유 필수(신청자에게 보임) */
const decideOperator: Handler = async (req, v, deps) => {
  const a = await session(req, deps, 'ops');
  if (!uuidPattern.test(v.id)) throw new HttpError(404, 'not-found', '신청을 찾을 수 없어요.');
  const to = req.body.status;
  if (to !== 'approved' && to !== 'rejected' && to !== 'revoked') throw bad('status는 approved(승인) · rejected(거절) · revoked(해제) 중 하나예요.');
  const why = reason(req, to !== 'approved');
  const from = to === 'revoked' ? ['approved'] : ['pending'];
  const row = await tx(deps.sql, async () => {
    const { rows } = await deps.sql.query<{ gym_id: string; status: string }>('SELECT gym_id, status FROM operators WHERE id = $1 FOR UPDATE', [v.id]);
    if (rows.length === 0) throw new HttpError(404, 'not-found', '신청을 찾을 수 없어요.');
    if (!from.includes(rows[0].status)) throw new HttpError(409, 'wrong-status', `지금 상태(${rows[0].status})에서는 할 수 없어요.`);
    const app = await deps.sql.query<{ user_id: string; name: string }>(
      'UPDATE operators o SET status = $2, reason = $3, decided_at = $4, decided_by = $5 FROM gyms g WHERE o.id = $1 AND g.id = o.gym_id RETURNING o.user_id, g.name',
      [v.id, to, why, deps.now().toISOString(), a.id],
    );
    const { user_id: who, name } = app.rows[0];
    await notify(deps.sql, [who], to === 'approved'
      ? { kind: 'operator.approved', title: '운영자 신청이 승인됐어요', body: `${name} · 운영자 전용관에서 보유 기구와 PT 예약을 관리할 수 있어요`, target: 'operator' }
      : { kind: `operator.${to}`, title: to === 'rejected' ? '운영자 신청이 거절됐어요' : '운영자 권한이 해제됐어요', body: `${name} · 사유: ${why}`, target: 'operator' }, deps.now());
    await audit(deps.sql, a.id, `operator.${to === 'approved' ? 'approve' : to === 'rejected' ? 'reject' : 'revoke'}`, rows[0].gym_id, why, { application: v.id });
    return rows[0];
  });
  return json(200, { id: v.id, gym: row.gym_id, status: to });
};

/** 운영자가 등록한 헬스장 · 최근 바뀐 기록 · 확인 필요(운영자 목록에 있는데 회원 "없어요" ≥ 2) */
const operatorGear: Handler = async (req, _v, deps) => {
  await session(req, deps, 'view');
  const [gyms, log, check] = await Promise.all([
    deps.sql.query<Record<string, unknown>>(
      `SELECT og.gym_id, g.name, og.gear, og.updated_at, u.nickname FROM operator_gyms og JOIN gyms g ON g.id = og.gym_id
       LEFT JOIN users u ON u.id = og.updated_by ORDER BY og.updated_at DESC`,
    ),
    deps.sql.query<Record<string, unknown>>(
      `SELECT l.id, l.gym_id, g.name, l.prev, l.gear, l.at, u.nickname, a.email FROM operator_gear_log l JOIN gyms g ON g.id = l.gym_id
       LEFT JOIN users u ON u.id = l.user_id LEFT JOIN admins a ON a.id = l.admin_id ORDER BY l.id DESC LIMIT 100`,
    ),
    deps.sql.query<Record<string, unknown>>(
      `SELECT og.gym_id, g.name, r.gear_id, count(*) FILTER (WHERE NOT r.present)::int AS missing, count(*) FILTER (WHERE r.present)::int AS present
       FROM operator_gyms og JOIN gyms g ON g.id = og.gym_id JOIN gear_reports r ON r.gym_id = og.gym_id AND r.gear_id = ANY(og.gear)
       GROUP BY og.gym_id, g.name, r.gear_id HAVING count(*) FILTER (WHERE NOT r.present) >= $1 ORDER BY missing DESC, og.gym_id`,
      [operatorCheckAt],
    ),
  ]);
  return json(200, {
    gyms: gyms.rows.map((r) => ({ gym: r.gym_id, name: r.name, gear: r.gear, updatedAt: iso(r.updated_at as string), by: r.nickname ?? null })),
    log: log.rows.map((r) => ({ id: Number(r.id), gym: r.gym_id, name: r.name, prev: r.prev, gear: r.gear, at: iso(r.at as string), by: r.email ? `관리자 ${r.email}` : (r.nickname ?? '운영자') })),
    check: check.rows.map((r) => ({ gym: r.gym_id, name: r.name, gear: r.gear_id, missing: r.missing, present: r.present })),
  });
};

/** 기록 한 줄을 되돌림 — 그 변경 직전 목록으로 (직전이 기본 목록이면 운영자 목록을 지움) */
const revertOperatorGear: Handler = async (req, v, deps) => {
  const a = await session(req, deps, 'ops');
  const n = Number(v.id);
  if (!Number.isInteger(n) || n < 1) throw new HttpError(404, 'not-found', '기록을 찾을 수 없어요.');
  const why = reason(req);
  const out = await tx(deps.sql, async () => {
    const { rows } = await deps.sql.query<{ gym_id: string; prev: string[] | null; gear: string[] | null }>('SELECT gym_id, prev, gear FROM operator_gear_log WHERE id = $1', [n]);
    if (rows.length === 0) throw new HttpError(404, 'not-found', '기록을 찾을 수 없어요.');
    const { gym_id: gym, prev } = rows[0];
    await setOperatorGear(deps.sql, gym, prev, { admin: a.id }, deps.now());
    await audit(deps.sql, a.id, 'operator.gear.revert', gym, why, { log: n, to: prev });
    return { gym, gear: prev };
  });
  return json(200, out);
};

/* ---------- PT 예약 (N7-3, D-036) — 트레이너 목록·요청 수만, 회원 전화번호·메모는 안 보임 ---------- */

const ptOverview: Handler = async (req, _v, deps) => {
  await session(req, deps, 'view');
  const since = new Date(deps.now().getTime() - 30 * 86400_000).toISOString();
  const [trainers, counts] = await Promise.all([
    deps.sql.query<Record<string, unknown>>(
      `SELECT t.id, t.gym_id, g.name AS gym_name, t.name, t.specialties, t.price, t.intro, t.hidden, t.updated_at,
              (SELECT count(*) FROM pt_requests r WHERE r.trainer_id = t.id AND r.created_at > $1)::int AS requests
       FROM trainers t JOIN gyms g ON g.id = t.gym_id WHERE t.deleted_at IS NULL ORDER BY t.gym_id, t.created_at`,
      [since],
    ),
    deps.sql.query<Record<string, unknown>>(
      `SELECT r.gym_id, g.name, count(*) FILTER (WHERE r.status = 'pending')::int AS pending, count(*) FILTER (WHERE r.status = 'accepted')::int AS accepted,
              count(*) FILTER (WHERE r.status = 'rejected')::int AS rejected, count(*) FILTER (WHERE r.status = 'canceled')::int AS canceled
       FROM pt_requests r JOIN gyms g ON g.id = r.gym_id WHERE r.created_at > $1 OR r.status = 'pending' GROUP BY r.gym_id, g.name ORDER BY r.gym_id`,
      [since],
    ),
  ]);
  return json(200, {
    trainers: trainers.rows.map((r) => ({
      id: r.id, gym: r.gym_id, gymName: r.gym_name, name: r.name, specialties: r.specialties, price: r.price, intro: r.intro, hidden: r.hidden,
      updatedAt: iso(r.updated_at as string), requests30d: r.requests,
    })),
    gyms: counts.rows.map((r) => ({ gym: r.gym_id, name: r.name, pending: r.pending, accepted: r.accepted, rejected: r.rejected, canceled: r.canceled })),
  });
};

/** 트레이너 숨기기·되돌리기 (사유) — 숨기면 앱 목록에서 빠지고 새 요청을 받지 않음 */
const hideTrainer: Handler = async (req, v, deps) => {
  const a = await session(req, deps, 'ops');
  if (!/^[0-9a-f-]{36}$/i.test(v.id)) throw new HttpError(404, 'not-found', '트레이너를 찾을 수 없어요.');
  if (typeof req.body.hidden !== 'boolean') throw new HttpError(400, 'invalid-argument', '숨기기 여부를 보내 주세요.');
  const why = reason(req);
  const hidden = req.body.hidden;
  await tx(deps.sql, async () => {
    const { rows } = await deps.sql.query<{ gym_id: string }>('UPDATE trainers SET hidden = $2 WHERE id = $1 AND deleted_at IS NULL RETURNING gym_id', [v.id, hidden]);
    if (rows.length === 0) throw new HttpError(404, 'not-found', '트레이너를 찾을 수 없어요.');
    await audit(deps.sql, a.id, hidden ? 'pt.trainer.hide' : 'pt.trainer.show', rows[0].gym_id, why, { trainer: v.id });
  });
  return json(200, { id: v.id, hidden });
};

/* ---------- 로그인 설정 (full만) ---------- */

const getLoginSettings: Handler = async (req, _v, deps) => {
  await session(req, deps, 'full');
  const { rows } = await deps.sql.query<{ key: string; value: unknown; updated_at: string }>('SELECT key, value, updated_at FROM login_settings ORDER BY key');
  const get = (k: string) => rows.find((r) => r.key === k);
  return json(200, {
    kakao: get('kakao') ? { ...(get('kakao')!.value as object), updatedAt: iso(get('kakao')!.updated_at) } : null,
    kakaoKeyMiss: get('kakaoKeyMiss')?.value ?? null,
  });
};

const putKakaoSettings: Handler = async (req, _v, deps) => {
  const a = await session(req, deps, 'full');
  const v = req.body.value as { appKeys?: string[]; jwks?: { keys?: { kid?: string }[] } };
  const err = kakaoSettingsError(v);
  if (err) throw bad(err);
  const value = { appKeys: v.appKeys, jwks: v.jwks };
  await tx(deps.sql, async () => {
    await deps.sql.query(
      `INSERT INTO login_settings (key, value) VALUES ('kakao', $1::jsonb) ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value, updated_at = now()`,
      [JSON.stringify(value)],
    );
    await deps.sql.query("DELETE FROM login_settings WHERE key = 'kakaoKeyMiss'");
    await audit(deps.sql, a.id, 'login.kakao.set', 'kakao', reason(req, false), { appKeys: v.appKeys!.length, kids: v.jwks!.keys!.map((k) => k.kid) });
  });
  return json(200, { ok: true });
};

/* ---------- 관리자 계정 (full만) · 감사 기록 ---------- */

const adminRow = (a: AdminRow, deps: AdminDeps) => ({
  id: a.id,
  email: a.email,
  role: a.role,
  otp: a.totp_confirmed_at !== null,
  disabled: a.disabled_at !== null,
  locked: isLocked(a, deps),
  lastLoginAt: iso(a.last_login_at),
});

const listAdmins: Handler = async (req, _v, deps) => {
  await session(req, deps, 'full');
  const { rows } = await deps.sql.query<AdminRow>('SELECT * FROM admins ORDER BY created_at');
  return json(200, { admins: rows.map((a) => adminRow(a, deps)) });
};

const createAdmin: Handler = async (req, _v, deps) => {
  const me = await session(req, deps, 'full');
  const e = email(req.body.email);
  const r = role(req.body.role);
  const pwErr = passwordError(req.body.password);
  if (pwErr) throw bad(pwErr);
  const hash = await hashPassword(req.body.password as string);
  try {
    const id = await tx(deps.sql, async () => {
      const { rows } = await deps.sql.query<{ id: string }>('INSERT INTO admins (email, password_hash, role, password_changed_at) VALUES ($1, $2, $3, $4) RETURNING id', [e, hash, r, deps.now().toISOString()]);
      await audit(deps.sql, me.id, 'admin.create', e, null, { role: r });
      return rows[0].id;
    });
    return json(200, { id });
  } catch (err) {
    throw dbConflict(err, '이미 있는 이메일이에요.');
  }
};

const updateAdmin: Handler = async (req, v, deps) => {
  const me = await session(req, deps, 'full');
  const a = await findAdmin(deps.sql, 'id', v.id).catch(() => undefined);
  if (!a) throw new HttpError(404, 'not-found', '관리자를 찾을 수 없어요.');
  const r = req.body.role === undefined ? a.role : role(req.body.role);
  const disable = req.body.disabled === undefined ? a.disabled_at !== null : req.body.disabled === true;
  if (a.id === me.id && (r !== me.role || disable)) throw bad('내 권한을 낮추거나 내 계정을 끌 수는 없어요. 다른 전체 관리자에게 부탁해 주세요.');
  await tx(deps.sql, async () => {
    await deps.sql.query(
      'UPDATE admins SET role = $2, disabled_at = CASE WHEN $3::boolean THEN COALESCE(disabled_at, now()) ELSE NULL END, failed_logins = 0, locked_until = NULL WHERE id = $1',
      [a.id, r, disable],
    );
    await audit(deps.sql, me.id, 'admin.update', a.email, reason(req, false), { role: r, disabled: disable });
  });
  return json(200, { ok: true });
};

const resetOtp: Handler = async (req, v, deps) => {
  const me = await session(req, deps, 'full');
  const a = await findAdmin(deps.sql, 'id', v.id).catch(() => undefined);
  if (!a) throw new HttpError(404, 'not-found', '관리자를 찾을 수 없어요.');
  await tx(deps.sql, async () => {
    // OTP를 다시 등록해야 하고, 이전 로그인도 끊는다
    await deps.sql.query('UPDATE admins SET totp_secret_enc = NULL, totp_confirmed_at = NULL, totp_last_step = NULL, password_changed_at = $2 WHERE id = $1', [a.id, deps.now().toISOString()]);
    await audit(deps.sql, me.id, 'admin.otp-reset', a.email, reason(req));
  });
  return json(200, { ok: true });
};

const setAdminPassword: Handler = async (req, v, deps) => {
  const me = await session(req, deps, 'full');
  const a = await findAdmin(deps.sql, 'id', v.id).catch(() => undefined);
  if (!a) throw new HttpError(404, 'not-found', '관리자를 찾을 수 없어요.');
  const pwErr = passwordError(req.body.password);
  if (pwErr) throw bad(pwErr);
  const hash = await hashPassword(req.body.password as string);
  await tx(deps.sql, async () => {
    await deps.sql.query('UPDATE admins SET password_hash = $2, password_changed_at = $3, failed_logins = 0, locked_until = NULL WHERE id = $1', [a.id, hash, deps.now().toISOString()]);
    await audit(deps.sql, me.id, 'admin.password-reset', a.email, reason(req));
  });
  return json(200, { ok: true });
};

const listAudit: Handler = async (req, _v, deps) => {
  await session(req, deps, 'ops');
  const limit = Math.min(Math.max(Number(req.query.limit ?? 50) || 50, 1), 200);
  const before = req.query.before && /^\d+$/.test(req.query.before) ? req.query.before : null;
  const { rows } = await deps.sql.query<Record<string, unknown>>(
    `SELECT l.id, l.action, l.target, l.reason, l.detail, l.at, a.email
     FROM audit_logs l LEFT JOIN admins a ON a.id = l.admin_id
     WHERE ($1::bigint IS NULL OR l.id < $1::bigint) ORDER BY l.id DESC LIMIT $2`,
    [before, limit],
  );
  return json(200, {
    logs: rows.map((l) => ({ id: Number(l.id), action: l.action, target: l.target, reason: l.reason, detail: l.detail, at: iso(l.at as string), admin: l.email ?? null })),
    next: rows.length === limit ? Number(rows[rows.length - 1].id) : null,
  });
};

/* ---------- 경로표 (끝부분으로 맞추므로 긴 것부터) ---------- */

export const adminRoutes: Route<AdminDeps>[] = [
  { method: 'post', path: '/admin/admins/:id/reset-otp', handler: resetOtp },
  { method: 'post', path: '/admin/admins/:id/password', handler: setAdminPassword },
  { method: 'delete', path: '/admin/reports/:gym/:gear', handler: clearReports },
  { method: 'post', path: '/admin/catalog/import', handler: importCatalog },
  { method: 'post', path: '/admin/totp/enroll', handler: enroll },
  { method: 'post', path: '/admin/totp/verify', handler: verify },
  { method: 'put', path: '/admin/gyms/:id', handler: putGym },
  { method: 'delete', path: '/admin/gyms/:id', handler: remover('gyms', 'gym.delete', 'gym_id') },
  { method: 'put', path: '/admin/gear/:id', handler: putGear },
  { method: 'delete', path: '/admin/gear/:id', handler: remover('gear_catalog', 'gear.delete', 'gear_id') },
  { method: 'put', path: '/admin/exercises/:id', handler: putExercise },
  { method: 'delete', path: '/admin/exercises/:id', handler: remover('exercises', 'exercise.delete') },
  { method: 'put', path: '/admin/notices/:id', handler: updateNotice },
  { method: 'delete', path: '/admin/notices/:id', handler: deleteNotice },
  { method: 'put', path: '/admin/config/:key', handler: putConfig },
  { method: 'delete', path: '/admin/config/:key', handler: deleteConfig },
  { method: 'put', path: '/admin/admins/:id', handler: updateAdmin },
  { method: 'post', path: '/admin/operator-gear/:id/revert', handler: revertOperatorGear },
  { method: 'put', path: '/admin/operators/:id', handler: decideOperator },
  { method: 'put', path: '/admin/pt/trainers/:id', handler: hideTrainer },
  { method: 'put', path: '/admin/community/:kind/:id/ban', handler: banAuthor },
  { method: 'put', path: '/admin/community/:kind/:id', handler: setCommunityHidden },
  { method: 'delete', path: '/admin/community/:kind/:id', handler: deleteCommunity },
  { method: 'delete', path: '/admin/members/:id', handler: deleteMember },
  { method: 'put', path: '/admin/login-settings/kakao', handler: putKakaoSettings },
  { method: 'get', path: '/admin/login-settings', handler: getLoginSettings },
  { method: 'get', path: '/admin/members', handler: listMembers },
  { method: 'get', path: '/admin/community', handler: listCommunity },
  { method: 'get', path: '/admin/operator-gear', handler: operatorGear },
  { method: 'get', path: '/admin/operators', handler: listOperators },
  { method: 'get', path: '/admin/pt', handler: ptOverview },
  { method: 'post', path: '/admin/bootstrap', handler: bootstrap },
  { method: 'post', path: '/admin/login', handler: login },
  { method: 'post', path: '/admin/password', handler: changePassword },
  { method: 'get', path: '/admin/me', handler: me },
  { method: 'get', path: '/admin/dashboard', handler: dashboard },
  { method: 'get', path: '/admin/ai-usage', handler: aiUsage },
  { method: 'get', path: '/admin/catalog', handler: getCatalog },
  { method: 'get', path: '/admin/reports', handler: listReports },
  { method: 'get', path: '/admin/notices', handler: listNotices },
  { method: 'post', path: '/admin/notices', handler: createNotice },
  { method: 'get', path: '/admin/config', handler: listConfig },
  { method: 'get', path: '/admin/admins', handler: listAdmins },
  { method: 'post', path: '/admin/admins', handler: createAdmin },
  { method: 'get', path: '/admin/audit', handler: listAudit },
];

export const findAdminRoute = (req: Req): Found<AdminDeps> | Http => findIn(adminRoutes, req);

export const handleAdmin = (req: Req, deps: AdminDeps, found: Found<AdminDeps> | Http = findAdminRoute(req)): Promise<Http> => run(found, req, deps);
