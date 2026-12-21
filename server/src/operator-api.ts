// N7-2 헬스장 운영자 (구축 계획서 4-19, D-035) — 앱 운영자 전용관에서 쓴다
// 신청: 카카오 회원이 헬스장·사업자등록번호·연락처를 보냄 → 관리자가 서류·전화로 확인해 승인 (admin-api.ts)
// 보유 기구: 승인된 운영자가 보내면 바로 그 헬스장의 목록을 대신하고(operator_gyms), 바뀐 기록을 남긴다 → 기준 데이터 판을 올림
// 회원 제보와 다르면 운영자 목록이 이긴다 — "없어요"가 많으면 관리자 웹에 "확인 필요"로만 보임
import type { Deps } from './app-auth.ts';
import { bumpCatalog, gearList, idPattern } from './catalog.ts';
import { HttpError, json, type Handler as H, type Route } from './http.ts';
import { member, tx } from './member-api.ts';
import type { Sql } from './sql.ts';

type Handler = H<Deps>;

const bad = (msg: string) => new HttpError(400, 'invalid-argument', msg);
const iso = (v: Date | string | null) => (v === null ? null : new Date(v).toISOString());
export const maxApplications = 5; // 한 회원이 동시에 신청·운영할 수 있는 헬스장 수 (체인 지점 등)

/** 사업자등록번호 10자리 + 검증 숫자 (앱 lib/data/b2b_form.dart bizNoValid와 같음) — 하이픈·공백 무시 */
export function bizNo(v: unknown): string | undefined {
  if (typeof v !== 'string') return undefined;
  const d = v.replace(/[\s-]/g, '');
  if (!/^\d{10}$/.test(d)) return undefined;
  const n = [...d].map(Number);
  const w = [1, 3, 7, 1, 3, 7, 1, 3, 5];
  let sum = 0;
  for (let i = 0; i < 9; i++) sum += n[i] * w[i];
  sum += Math.floor((n[8] * 5) / 10);
  return (10 - (sum % 10)) % 10 === n[9] ? d : undefined;
}

const phone = /0\d{1,2}[\s-]?\d{3,4}[\s-]?\d{4}/;

interface AppRow {
  gym_id: string;
  status: string;
  reason: string | null;
  created_at: Date | string;
  decided_at: Date | string | null;
}

const appOut = (r: AppRow) => ({ gym: r.gym_id, status: r.status, reason: r.reason, at: iso(r.created_at), decidedAt: iso(r.decided_at) });

/** 내 신청 (헬스장마다) — 승인된 헬스장은 운영자가 등록한 목록도 */
const mine: Handler = async (req, _v, deps) => {
  const me = await member(req, deps);
  const { rows } = await deps.sql.query<AppRow & { gear: string[] | null }>(
    `SELECT o.gym_id, o.status, o.reason, o.created_at, o.decided_at, g.gear
     FROM operators o LEFT JOIN operator_gyms g ON g.gym_id = o.gym_id AND o.status = 'approved'
     WHERE o.user_id = $1 ORDER BY o.created_at`,
    [me.sub],
  );
  return json(200, { applications: rows.map((r) => ({ ...appOut(r), gear: r.gear })) });
};

const apply: Handler = async (req, _v, deps) => {
  const me = await member(req, deps);
  const b = req.body;
  const gym = b.gym;
  if (typeof gym !== 'string' || !idPattern.test(gym)) throw bad('헬스장을 골라 주세요.');
  const no = bizNo(b.businessNo);
  if (!no) throw bad('사업자등록번호 10자리를 확인해 주세요.');
  const contact = typeof b.contact === 'string' ? b.contact.trim() : '';
  if (!contact || [...contact].length > 60 || !phone.test(contact)) throw bad('이름과 연락처(전화번호)를 60자 안으로 적어 주세요.');
  const note = typeof b.note === 'string' ? b.note.trim() : '';
  if ([...note].length > 300) throw bad('메모는 300자까지예요.');
  const row = await tx(deps.sql, async () => {
    const g = await deps.sql.query('SELECT 1 FROM gyms WHERE id = $1', [gym]);
    if (g.rows.length === 0) throw new HttpError(404, 'not-found', '헬스장을 찾을 수 없어요.');
    const cur = await deps.sql.query<{ status: string }>('SELECT status FROM operators WHERE user_id = $1 AND gym_id = $2 FOR UPDATE', [me.sub, gym]);
    const st = cur.rows[0]?.status;
    if (st === 'pending') throw new HttpError(409, 'already-applied', '이미 신청했어요. 확인이 끝나면 알려 드려요.');
    if (st === 'approved') throw new HttpError(409, 'already-operator', '이미 이 헬스장의 운영자예요.');
    if (!st) {
      const n = await deps.sql.query<{ n: number }>("SELECT count(*)::int AS n FROM operators WHERE user_id = $1 AND status IN ('pending', 'approved')", [me.sub]);
      if (n.rows[0].n >= maxApplications) throw new HttpError(429, 'too-many', `운영자 신청은 헬스장 ${maxApplications}곳까지예요.`);
    }
    // 거절·해제된 뒤 다시 신청하면 같은 줄을 신청 상태로 되돌림
    const { rows } = await deps.sql.query<AppRow>(
      `INSERT INTO operators (user_id, gym_id, business_no, contact, note, created_at) VALUES ($1, $2, $3, $4, $5, $6)
       ON CONFLICT (user_id, gym_id) DO UPDATE SET status = 'pending', business_no = EXCLUDED.business_no, contact = EXCLUDED.contact,
         note = EXCLUDED.note, reason = NULL, created_at = EXCLUDED.created_at, decided_at = NULL, decided_by = NULL
       RETURNING gym_id, status, reason, created_at, decided_at`,
      [me.sub, gym, no, contact, note, deps.now().toISOString()],
    );
    return rows[0];
  });
  return json(200, appOut(row));
};

/** 헬스장 보유 기구를 바꾸고 기록을 남긴다 (운영자·관리자 되돌리기 공통). gear = null이면 기본 목록으로. */
export async function setOperatorGear(sql: Sql, gym: string, gear: string[] | null, by: { user?: string; admin?: string }, at: Date): Promise<void> {
  const cur = await sql.query<{ gear: string[] }>('SELECT gear FROM operator_gyms WHERE gym_id = $1 FOR UPDATE', [gym]);
  const prev = cur.rows[0]?.gear ?? null;
  if (gear === null) await sql.query('DELETE FROM operator_gyms WHERE gym_id = $1', [gym]);
  else
    await sql.query(
      `INSERT INTO operator_gyms (gym_id, gear, updated_at, updated_by) VALUES ($1, $2, $3, $4)
       ON CONFLICT (gym_id) DO UPDATE SET gear = EXCLUDED.gear, updated_at = EXCLUDED.updated_at, updated_by = EXCLUDED.updated_by`,
      [gym, gear, at.toISOString(), by.user ?? null],
    );
  await sql.query('INSERT INTO operator_gear_log (gym_id, user_id, admin_id, prev, gear, at) VALUES ($1, $2, $3, $4, $5, $6)', [gym, by.user ?? null, by.admin ?? null, prev, gear, at.toISOString()]);
  await bumpCatalog(sql);
}

const putGear: Handler = async (req, v, deps) => {
  const me = await member(req, deps);
  if (!idPattern.test(v.gym)) throw new HttpError(404, 'not-found', '헬스장을 찾을 수 없어요.');
  const gear = gearList(req.body.gear);
  const saved = await tx(deps.sql, async () => {
    const op = await deps.sql.query("SELECT 1 FROM operators WHERE user_id = $1 AND gym_id = $2 AND status = 'approved'", [me.sub, v.gym]);
    if (op.rows.length === 0) throw new HttpError(403, 'not-operator', '승인된 운영자만 보유 기구를 등록할 수 있어요.');
    const known = await deps.sql.query<{ id: string }>('SELECT id FROM gear_catalog WHERE id = ANY($1::text[])', [gear]);
    const ok = new Set(known.rows.map((r) => r.id));
    const unknown = gear.filter((g) => !ok.has(g));
    if (unknown.length) throw bad(`목록에 없는 기구예요: ${unknown.join(', ')}`);
    await setOperatorGear(deps.sql, v.gym, gear, { user: me.sub }, deps.now());
    return gear;
  });
  return json(200, { gym: v.gym, gear: saved });
};

// '/operator/me'는 회원 '/me'보다 먼저 (끝부분으로 맞추므로)
export const operatorRoutes: Route<Deps>[] = [
  { method: 'put', path: '/operator/gyms/:gym/gear', handler: putGear },
  { method: 'post', path: '/operator/apply', handler: apply },
  { method: 'get', path: '/operator/me', handler: mine },
];
