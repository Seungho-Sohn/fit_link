// N7-3 PT 예약 요청 (구축 계획서 4-20, D-036) — 결제는 현장(D-017), 알림은 아직 없음
// 트레이너: 승인된 헬스장 운영자(N7-2)가 자기 헬스장에 올리고 고침 · 누구나 봄(숨김·지운 트레이너 빼고)
// 요청: 카카오 회원이 희망 시간 1~3개 + 목표·메모 + 전화번호 → 그 헬스장 운영자가 수락(시간 하나)·거절(사유) · 회원은 취소 가능
// 전화번호는 그 헬스장의 승인된 운영자에게만 보임 (관리자 웹에도 안 보임)
import type { Deps } from './app-auth.ts';
import { auth } from './app-auth.ts';
import { idPattern } from './catalog.ts';
import { HttpError, json, type Handler as H, type Route } from './http.ts';
import { member, tx } from './member-api.ts';
import { gymOperators, kstWhen, notify } from './notify.ts';
import type { Sql } from './sql.ts';

type Handler = H<Deps>;

const bad = (msg: string) => new HttpError(400, 'invalid-argument', msg);
const iso = (v: Date | string | null) => (v === null ? null : new Date(v).toISOString());
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const len = (s: string) => [...s].length;

export const maxTrainersPerGym = 30, maxPendingPerUser = 3, requestsPerDay = 5, slotDaysAhead = 30;

/** 휴대폰·일반 전화번호 → 숫자만 (0으로 시작 9~11자리) */
export function phoneDigits(v: unknown): string | undefined {
  if (typeof v !== 'string') return undefined;
  const d = v.replace(/[\s-]/g, '');
  return /^0\d{8,10}$/.test(d) ? d : undefined;
}

/** 희망 시간: 1~3개, 30분 단위, 지금 이후 ~ 30일 안, 겹침 없음 → 빠른 순 ISO */
export function parseSlots(v: unknown, now: Date): string[] {
  if (!Array.isArray(v) || v.length < 1 || v.length > 3) throw bad('희망 시간을 1~3개 골라 주세요.');
  const out = new Set<string>();
  for (const s of v) {
    const t = typeof s === 'string' ? new Date(s) : null;
    if (!t || Number.isNaN(t.getTime())) throw bad('희망 시간 형식이 올바르지 않아요.');
    if (t.getTime() % (30 * 60_000) !== 0) throw bad('희망 시간은 30분 단위로 골라 주세요.');
    if (t.getTime() <= now.getTime() || t.getTime() > now.getTime() + slotDaysAhead * 86400_000) throw bad(`희망 시간은 지금부터 ${slotDaysAhead}일 안으로 골라 주세요.`);
    out.add(t.toISOString());
  }
  if (out.size !== v.length) throw bad('같은 시간을 두 번 골랐어요.');
  return [...out].sort();
}

function text(v: unknown, max: number, what: string, required = false): string {
  const s = typeof v === 'string' ? v.trim().replace(/\r\n?/g, '\n') : '';
  if (required && !s) throw bad(`${what}을(를) 적어 주세요.`);
  if (len(s) > max) throw bad(`${what}은(는) ${max}자까지예요.`);
  return s;
}

interface TrainerIn { name: string; specialties: string[]; price: number | null; intro: string }
function trainerIn(b: Record<string, unknown>): TrainerIn {
  const name = text(b.name, 20, '이름', true);
  const raw = b.specialties ?? [];
  if (!Array.isArray(raw) || raw.length > 3) throw bad('전문 분야는 3개까지예요.');
  const specialties = [...new Set(raw.map((s) => text(s, 10, '전문 분야', true)))];
  const p = b.price;
  if (p !== null && p !== undefined && (typeof p !== 'number' || !Number.isInteger(p) || p < 0 || p > 1_000_000)) throw bad('회당 가격은 0 ~ 1,000,000원 사이 숫자로 적어 주세요.');
  return { name, specialties, price: typeof p === 'number' ? p : null, intro: text(b.intro, 300, '소개') };
}

interface TrainerRow { id: string; gym_id: string; name: string; specialties: string[]; price: number | null; intro: string; hidden: boolean }
const trainerOut = (r: TrainerRow) => ({ id: r.id, gym: r.gym_id, name: r.name, specialties: r.specialties, price: r.price, intro: r.intro });

interface RequestRow {
  id: string; gym_id: string; trainer_id: string; trainer_name: string; slots: (Date | string)[]; goal: string; note: string; phone: string;
  status: string; confirmed_at: Date | string | null; reason: string | null; created_at: Date | string; decided_at: Date | string | null;
}
const requestOut = (r: RequestRow) => ({
  id: r.id, gym: r.gym_id, trainer: { id: r.trainer_id, name: r.trainer_name }, slots: r.slots.map((s) => iso(s)), goal: r.goal, note: r.note,
  status: r.status, confirmedAt: iso(r.confirmed_at), reason: r.reason, createdAt: iso(r.created_at), decidedAt: iso(r.decided_at),
});
const requestCols = `r.id, r.gym_id, r.trainer_id, t.name AS trainer_name, r.slots, r.goal, r.note, r.phone, r.status, r.confirmed_at, r.reason, r.created_at, r.decided_at
  FROM pt_requests r JOIN trainers t ON t.id = r.trainer_id`;

async function approved(sql: Sql, user: string, gym: string): Promise<void> {
  const op = await sql.query("SELECT 1 FROM operators WHERE user_id = $1 AND gym_id = $2 AND status = 'approved'", [user, gym]);
  if (op.rows.length === 0) throw new HttpError(403, 'not-operator', '이 헬스장의 승인된 운영자만 할 수 있어요.');
}

/* ---------- 회원 ---------- */

/** 트레이너 목록 — 앱 토큰이면 누구나 (gym을 주면 그 헬스장만) */
const listTrainers: Handler = async (req, _v, deps) => {
  await auth(req, deps);
  const gym = req.query.gym;
  if (gym !== undefined && !idPattern.test(gym)) throw bad('헬스장이 올바르지 않아요.');
  const { rows } = await deps.sql.query<TrainerRow>(
    `SELECT id, gym_id, name, specialties, price, intro, hidden FROM trainers
     WHERE deleted_at IS NULL AND NOT hidden AND ($1::text IS NULL OR gym_id = $1) ORDER BY gym_id, created_at`,
    [gym ?? null],
  );
  return json(200, { trainers: rows.map(trainerOut) });
};

const createRequest: Handler = async (req, _v, deps) => {
  const me = await member(req, deps);
  const b = req.body;
  if (typeof b.trainer !== 'string' || !uuid.test(b.trainer)) throw new HttpError(404, 'not-found', '트레이너를 찾을 수 없어요.');
  const now = deps.now();
  const slots = parseSlots(b.slots, now);
  const phone = phoneDigits(b.phone);
  if (!phone) throw bad('연락받을 전화번호를 확인해 주세요.');
  const goal = text(b.goal, 40, '목표'), note = text(b.note, 300, '메모');
  const id = await tx(deps.sql, async () => {
    const t = await deps.sql.query<{ gym_id: string }>('SELECT gym_id FROM trainers WHERE id = $1 AND deleted_at IS NULL AND NOT hidden', [b.trainer]);
    if (t.rows.length === 0) throw new HttpError(404, 'not-found', '트레이너를 찾을 수 없어요.');
    const c = await deps.sql.query<{ pending: number; day: number }>(
      `SELECT count(*) FILTER (WHERE status = 'pending')::int AS pending, count(*) FILTER (WHERE created_at > $2)::int AS day
       FROM pt_requests WHERE user_id = $1`,
      [me.sub, new Date(now.getTime() - 86400_000).toISOString()],
    );
    if (c.rows[0].pending >= maxPendingPerUser) throw new HttpError(429, 'too-many', `답을 기다리는 요청은 ${maxPendingPerUser}개까지예요. 앞의 요청이 처리되거나 취소한 뒤 보내 주세요.`);
    if (c.rows[0].day >= requestsPerDay) throw new HttpError(429, 'too-many', `예약 요청은 하루 ${requestsPerDay}번까지예요.`);
    const { rows } = await deps.sql.query<{ id: string }>(
      `INSERT INTO pt_requests (user_id, trainer_id, gym_id, slots, goal, note, phone, created_at) VALUES ($1, $2, $3, $4::timestamptz[], $5, $6, $7, $8) RETURNING id`,
      [me.sub, b.trainer, t.rows[0].gym_id, slots, goal, note, phone, now.toISOString()],
    );
    const tn = await deps.sql.query<{ name: string }>('SELECT name FROM trainers WHERE id = $1', [b.trainer]);
    await notify(deps.sql, await gymOperators(deps.sql, t.rows[0].gym_id), {
      kind: 'pt.request', title: 'PT 예약 요청이 왔어요', body: `${tn.rows[0].name} 트레이너 · 희망 시간 ${slots.length}개 · 운영자 전용관에서 확인해 주세요`, target: `pt.gym:${t.rows[0].gym_id}`,
    }, now);
    return rows[0].id;
  });
  const { rows } = await deps.sql.query<RequestRow>(`SELECT ${requestCols} WHERE r.id = $1`, [id]);
  return json(200, { request: requestOut(rows[0]) });
};

const myRequests: Handler = async (req, _v, deps) => {
  const me = await member(req, deps);
  const { rows } = await deps.sql.query<RequestRow>(`SELECT ${requestCols} WHERE r.user_id = $1 ORDER BY r.created_at DESC LIMIT 50`, [me.sub]);
  return json(200, { requests: rows.map(requestOut) });
};

/** 회원 취소 — 기다리는 중이거나 수락된 요청 */
const cancelRequest: Handler = async (req, v, deps) => {
  const me = await member(req, deps);
  if (!uuid.test(v.id)) throw new HttpError(404, 'not-found', '요청을 찾을 수 없어요.');
  const { rows } = await deps.sql.query<{ gym_id: string; name: string; confirmed_at: Date | string | null }>(
    `UPDATE pt_requests r SET status = 'canceled', decided_at = $3 FROM trainers t
     WHERE r.id = $1 AND r.user_id = $2 AND r.status IN ('pending', 'accepted') AND t.id = r.trainer_id RETURNING r.gym_id, t.name, r.confirmed_at`,
    [v.id, me.sub, deps.now().toISOString()],
  );
  if (rows.length === 0) throw new HttpError(404, 'not-found', '취소할 수 있는 요청이 없어요.');
  const c = rows[0];
  await notify(deps.sql, await gymOperators(deps.sql, c.gym_id), {
    kind: 'pt.canceled', title: '회원이 PT 요청을 취소했어요', body: `${c.name} 트레이너${c.confirmed_at ? ` · ${kstWhen(c.confirmed_at)} 확정분` : ''}`, target: `pt.gym:${c.gym_id}`,
  }, deps.now());
  return json(200, { ok: true });
};

/* ---------- 운영자 ---------- */

/** 우리 헬스장 PT — 트레이너(숨김 포함)와 요청(기다리는 요청 먼저, 최근 60일) */
const gymPt: Handler = async (req, v, deps) => {
  const me = await member(req, deps);
  if (!idPattern.test(v.gym)) throw new HttpError(404, 'not-found', '헬스장을 찾을 수 없어요.');
  await approved(deps.sql, me.sub, v.gym);
  const since = new Date(deps.now().getTime() - 60 * 86400_000).toISOString();
  const [t, r] = await Promise.all([
    deps.sql.query<TrainerRow>('SELECT id, gym_id, name, specialties, price, intro, hidden FROM trainers WHERE gym_id = $1 AND deleted_at IS NULL ORDER BY created_at', [v.gym]),
    deps.sql.query<RequestRow>(
      `SELECT ${requestCols} WHERE r.gym_id = $1 AND (r.status = 'pending' OR r.created_at > $2)
       ORDER BY (r.status = 'pending') DESC, r.created_at DESC LIMIT 200`,
      [v.gym, since],
    ),
  ]);
  return json(200, {
    trainers: t.rows.map((x) => ({ ...trainerOut(x), hidden: x.hidden })),
    requests: r.rows.map((x) => ({ ...requestOut(x), phone: x.phone })),
  });
};

const createTrainer: Handler = async (req, v, deps) => {
  const me = await member(req, deps);
  if (!idPattern.test(v.gym)) throw new HttpError(404, 'not-found', '헬스장을 찾을 수 없어요.');
  const t = trainerIn(req.body);
  const row = await tx(deps.sql, async () => {
    await approved(deps.sql, me.sub, v.gym);
    const n = await deps.sql.query<{ n: number }>('SELECT count(*)::int AS n FROM trainers WHERE gym_id = $1 AND deleted_at IS NULL', [v.gym]);
    if (n.rows[0].n >= maxTrainersPerGym) throw new HttpError(429, 'too-many', `트레이너는 헬스장마다 ${maxTrainersPerGym}명까지예요.`);
    const at = deps.now().toISOString();
    const { rows } = await deps.sql.query<TrainerRow>(
      `INSERT INTO trainers (gym_id, name, specialties, price, intro, created_by, created_at, updated_at) VALUES ($1, $2, $3, $4, $5, $6, $7, $7)
       RETURNING id, gym_id, name, specialties, price, intro, hidden`,
      [v.gym, t.name, t.specialties, t.price, t.intro, me.sub, at],
    );
    return rows[0];
  });
  return json(200, { trainer: { ...trainerOut(row), hidden: row.hidden } });
};

async function ownTrainer(sql: Sql, user: string, id: string): Promise<string> {
  if (!uuid.test(id)) throw new HttpError(404, 'not-found', '트레이너를 찾을 수 없어요.');
  const { rows } = await sql.query<{ gym_id: string }>('SELECT gym_id FROM trainers WHERE id = $1 AND deleted_at IS NULL FOR UPDATE', [id]);
  if (rows.length === 0) throw new HttpError(404, 'not-found', '트레이너를 찾을 수 없어요.');
  await approved(sql, user, rows[0].gym_id);
  return rows[0].gym_id;
}

const updateTrainer: Handler = async (req, v, deps) => {
  const me = await member(req, deps);
  const t = trainerIn(req.body);
  const row = await tx(deps.sql, async () => {
    await ownTrainer(deps.sql, me.sub, v.id);
    const { rows } = await deps.sql.query<TrainerRow>(
      `UPDATE trainers SET name = $2, specialties = $3, price = $4, intro = $5, updated_at = $6 WHERE id = $1
       RETURNING id, gym_id, name, specialties, price, intro, hidden`,
      [v.id, t.name, t.specialties, t.price, t.intro, deps.now().toISOString()],
    );
    return rows[0];
  });
  return json(200, { trainer: { ...trainerOut(row), hidden: row.hidden } });
};

/** 트레이너 내리기 — 기다리던 요청은 거절(사유 자동)로 닫음, 지난 요청 표시용으로 줄은 남김 */
const deleteTrainer: Handler = async (req, v, deps) => {
  const me = await member(req, deps);
  await tx(deps.sql, async () => {
    await ownTrainer(deps.sql, me.sub, v.id);
    const at = deps.now().toISOString();
    await deps.sql.query('UPDATE trainers SET deleted_at = $2, updated_at = $2 WHERE id = $1', [v.id, at]);
    const closed = await deps.sql.query<{ user_id: string }>(
      `UPDATE pt_requests SET status = 'rejected', reason = '트레이너 정보가 내려갔어요. 헬스장에 문의해 주세요.', decided_at = $2, decided_by = $3
       WHERE trainer_id = $1 AND status = 'pending' RETURNING user_id`,
      [v.id, at, me.sub],
    );
    const tn = await deps.sql.query<{ name: string }>('SELECT name FROM trainers WHERE id = $1', [v.id]);
    await notify(deps.sql, closed.rows.map((r) => r.user_id), {
      kind: 'pt.rejected', title: 'PT 예약 요청이 거절됐어요', body: `${tn.rows[0].name} 트레이너 · 트레이너 정보가 내려갔어요. 헬스장에 문의해 주세요.`, target: 'pt.mine',
    }, deps.now());
  });
  return json(200, { ok: true });
};

/** 요청 처리 — 수락(희망 시간 중 하나) · 거절(사유, 회원에게 보임) */
const decideRequest: Handler = async (req, v, deps) => {
  const me = await member(req, deps);
  if (!uuid.test(v.id)) throw new HttpError(404, 'not-found', '요청을 찾을 수 없어요.');
  const b = req.body;
  if (b.status !== 'accepted' && b.status !== 'rejected') throw bad('수락 또는 거절을 골라 주세요.');
  const reason = b.status === 'rejected' ? text(b.reason, 200, '거절 사유', true) : null;
  const row = await tx(deps.sql, async () => {
    const cur = await deps.sql.query<{ gym_id: string; status: string; slots: (Date | string)[] }>('SELECT gym_id, status, slots FROM pt_requests WHERE id = $1 FOR UPDATE', [v.id]);
    if (cur.rows.length === 0) throw new HttpError(404, 'not-found', '요청을 찾을 수 없어요.');
    await approved(deps.sql, me.sub, cur.rows[0].gym_id);
    if (cur.rows[0].status !== 'pending') throw new HttpError(409, 'wrong-status', '이미 처리됐거나 회원이 취소한 요청이에요.');
    let confirmed: string | null = null;
    if (b.status === 'accepted') {
      const pick = typeof b.slot === 'string' ? new Date(b.slot) : null;
      const slots = cur.rows[0].slots.map((s) => iso(s));
      if (!pick || Number.isNaN(pick.getTime()) || !slots.includes(pick.toISOString())) throw bad('회원이 고른 희망 시간 중 하나를 골라 주세요.');
      confirmed = pick.toISOString();
    }
    await deps.sql.query(
      'UPDATE pt_requests SET status = $2, confirmed_at = $3, reason = $4, decided_at = $5, decided_by = $6 WHERE id = $1',
      [v.id, b.status, confirmed, reason, deps.now().toISOString(), me.sub],
    );
    const { rows } = await deps.sql.query<RequestRow & { user_id: string }>(`SELECT r.user_id, ${requestCols} WHERE r.id = $1`, [v.id]);
    const r = rows[0];
    await notify(deps.sql, [r.user_id], b.status === 'accepted'
      ? { kind: 'pt.accepted', title: 'PT 예약이 확정됐어요', body: `${r.trainer_name} 트레이너 · ${kstWhen(confirmed!)} · 결제는 헬스장에서`, target: 'pt.mine' }
      : { kind: 'pt.rejected', title: 'PT 예약 요청이 거절됐어요', body: `${r.trainer_name} 트레이너 · ${reason}`, target: 'pt.mine' }, deps.now());
    return r;
  });
  return json(200, { request: { ...requestOut(row), phone: row.phone } });
};

// 끝부분으로 맞추므로 긴 주소 먼저 ('/operator/gyms/:gym/pt'는 N7-2의 '/operator/gyms/:gym/gear'와 끝이 다름)
export const ptRoutes: Route<Deps>[] = [
  { method: 'get', path: '/operator/gyms/:gym/pt', handler: gymPt },
  { method: 'post', path: '/operator/gyms/:gym/trainers', handler: createTrainer },
  { method: 'put', path: '/operator/trainers/:id', handler: updateTrainer },
  { method: 'delete', path: '/operator/trainers/:id', handler: deleteTrainer },
  { method: 'put', path: '/operator/pt-requests/:id', handler: decideRequest },
  { method: 'get', path: '/pt/requests/mine', handler: myRequests },
  { method: 'delete', path: '/pt/requests/:id', handler: cancelRequest },
  { method: 'post', path: '/pt/requests', handler: createRequest },
  { method: 'get', path: '/pt/trainers', handler: listTrainers },
];
