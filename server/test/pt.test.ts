import { test } from 'node:test';
import assert from 'node:assert/strict';
import { handleAdmin, type AdminDeps } from '../src/admin-api.ts';
import { handle, type Deps } from '../src/app-api.ts';
import { issue } from '../src/app-auth.ts';
import type { Req } from '../src/http.ts';
import { signJwt } from '../src/jwt.ts';
import { migrate } from '../src/migrate.ts';
import { migrationFiles } from '../src/migrations.gen.ts';
import { parseSlots, phoneDigits } from '../src/pt-api.ts';
import { freshDb } from './support/db.ts';

const secret = 'test-secret-0123456789-abcdefghijklmnop';
const adminSecret = 'admin-secret-0123456789-abcdefghijklmn';
const BIZ = '220-81-62517'; // 검증 숫자가 맞는 번호

async function setup() {
  const db = await freshDb();
  await migrate(db.sql, migrationFiles);
  await db.sql.exec(`
    INSERT INTO admins (id, email, password_hash, role, password_changed_at) VALUES
      ('00000000-0000-4000-8000-000000000001', 'ops@gymvia.kr', 'x', 'ops', '2026-01-01'),
      ('00000000-0000-4000-8000-000000000002', 'view@gymvia.kr', 'x', 'view', '2026-01-01');
    INSERT INTO gear_catalog (id, brand, line, name_ko, name_en, category, drive, target) VALUES
      ('g1', 'A', 'L', '랫풀다운', 'Lat', '랫풀다운', '케이블', '등'),
      ('g2', 'A', 'L', '레그프레스', 'Leg', '레그프레스', '플레이트', '하체'),
      ('g3', 'B', 'L', '로우', 'Row', '로우', '케이블', '등');
    INSERT INTO gyms (id, name, lat, lng) VALUES ('gym1', '스틸핏 강남점', 37.5, 127.0), ('gym2', '바디스퀘어', 37.5, 127.0);
    INSERT INTO gym_gear (gym_id, gear_id) VALUES ('gym1', 'g1'), ('gym1', 'g2'), ('gym2', 'g3');
  `);
  let clock = new Date('2026-12-22T03:00:00Z');
  const deps: Deps = { sql: db.sql, secret, now: () => clock };
  const adeps: AdminDeps = { sql: db.sql, secret: adminSecret, now: () => clock };
  const req = (method: string, path: string, token: string | undefined, body: object = {}, query: Record<string, string> = {}): Req => ({
    method, path, query, headers: token ? { authorization: `Bearer ${token}` } : {}, body: body as Record<string, unknown>,
  });
  const call = async (method: string, path: string, token?: string, body?: object, query?: Record<string, string>) => {
    const r = await handle(req(method, path, token, body, query), deps);
    return { status: r.statusCode, body: JSON.parse(r.body) };
  };
  const admin = async (method: string, path: string, who: 'ops' | 'view', body?: object, query?: Record<string, string>) => {
    const s = Math.floor(clock.getTime() / 1000);
    const token = signJwt({ kind: 'admin', stage: 'session', sub: `00000000-0000-4000-8000-00000000000${who === 'ops' ? 1 : 2}`, iat: s, exp: s + 3600 }, adminSecret);
    const r = await handleAdmin(req(method, path, token, body, query), adeps);
    return { status: r.statusCode, body: JSON.parse(r.body) };
  };
  const user = async (kind: 'member' | 'anonymous') => {
    const { rows } = await db.sql.query<{ id: string }>('INSERT INTO users (kind) VALUES ($1) RETURNING id', [kind]);
    return { id: rows[0].id, token: issue(rows[0].id, kind, deps).token };
  };
  const tick = (ms: number) => (clock = new Date(clock.getTime() + ms));
  return { db, call, admin, user, tick };
}


/** 운영자 신청 → 승인까지 */
async function operatorOf(s: Awaited<ReturnType<typeof setup>>, gym = 'gym1') {
  const op = await s.user('member');
  await s.call('post', '/operator/apply', op.token, { gym, businessNo: BIZ, contact: '김대표 010-1234-5678' });
  const items = (await s.admin('get', '/admin/operators', 'ops')).body.items as { id: string; gym: string }[];
  await s.admin('put', `/admin/operators/${items.find((x) => x.gym === gym)!.id}`, 'ops', { status: 'approved' });
  return op;
}

// 시험 시계 2026-12-22T03:00Z → 희망 시간은 그 뒤 30분 단위
const slot = (h: number, d = 23) => `2026-12-${d}T${String(h).padStart(2, '0')}:00:00.000Z`;

test('전화번호 · 희망 시간 검사', () => {
  const now = new Date('2026-12-22T03:00:00Z');
  assert.equal(phoneDigits('010-1234-5678'), '01012345678');
  assert.equal(phoneDigits('02 123 4567'), '021234567');
  assert.equal(phoneDigits('1234-5678'), undefined);
  assert.deepEqual(parseSlots([slot(10, 24), slot(9, 23)], now), [slot(9, 23), slot(10, 24)]);
  assert.throws(() => parseSlots([], now));
  assert.throws(() => parseSlots([slot(1), slot(2), slot(3), slot(4)], now)); // 4개
  assert.throws(() => parseSlots(['2026-12-22T02:30:00Z'], now)); // 지난 시간
  assert.throws(() => parseSlots(['2026-12-23T09:10:00Z'], now)); // 30분 단위 아님
  assert.throws(() => parseSlots(['2027-01-30T09:00:00Z'], now)); // 30일 넘음
  assert.throws(() => parseSlots([slot(9), slot(9)], now)); // 겹침
});

test('트레이너 — 승인된 운영자만 자기 헬스장에 올리고 고치고 내림, 누구나 봄, 관리자 숨기기', async () => {
  const s = await setup();
  try {
    const op = await operatorOf(s);
    const other = await s.user('member');
    const anon = await s.user('anonymous');
    const t = { name: ' 박강현 ', specialties: ['웨이트', '근비대', '웨이트'], price: 55000, intro: '근비대 전문' };
    assert.equal((await s.call('post', '/operator/gyms/gym1/trainers', other.token, t)).body.code, 'not-operator');
    assert.equal((await s.call('post', '/operator/gyms/gym2/trainers', op.token, t)).body.code, 'not-operator'); // 다른 헬스장
    assert.equal((await s.call('post', '/operator/gyms/gym1/trainers', op.token, { ...t, name: '' })).body.code, 'invalid-argument');
    assert.equal((await s.call('post', '/operator/gyms/gym1/trainers', op.token, { ...t, price: -1 })).body.code, 'invalid-argument');
    const made = (await s.call('post', '/operator/gyms/gym1/trainers', op.token, t)).body.trainer;
    assert.equal(made.name, '박강현');
    assert.deepEqual(made.specialties, ['웨이트', '근비대']);
    await s.call('post', '/operator/gyms/gym1/trainers', op.token, { name: '이수민', specialties: [], price: null });

    const list = (await s.call('get', '/pt/trainers', anon.token)).body.trainers;
    assert.deepEqual(list.map((x: { name: string }) => x.name), ['박강현', '이수민']);
    assert.equal(list[1].price, null);
    assert.equal((await s.call('get', '/pt/trainers', anon.token, {}, { gym: 'gym2' })).body.trainers.length, 0);
    assert.equal((await s.call('get', '/pt/trainers')).status, 401);

    assert.equal((await s.call('put', `/operator/trainers/${made.id}`, other.token, t)).body.code, 'not-operator');
    assert.equal((await s.call('put', `/operator/trainers/${made.id}`, op.token, { ...t, price: 60000 })).body.trainer.price, 60000);

    // 관리자 숨기기 → 앱 목록에서 빠짐, 운영자는 숨김 표시로 봄
    assert.equal((await s.admin('put', `/admin/pt/trainers/${made.id}`, 'view', { hidden: true, reason: '확인 필요' })).status, 403);
    assert.equal((await s.admin('put', `/admin/pt/trainers/${made.id}`, 'ops', { hidden: true })).body.code, 'invalid-argument'); // 사유
    assert.equal((await s.admin('put', `/admin/pt/trainers/${made.id}`, 'ops', { hidden: true, reason: '사진·이름 확인 필요' })).status, 200);
    assert.deepEqual((await s.call('get', '/pt/trainers', anon.token)).body.trainers.map((x: { name: string }) => x.name), ['이수민']);
    assert.equal((await s.call('get', '/operator/gyms/gym1/pt', op.token)).body.trainers[0].hidden, true);
    const ov = (await s.admin('get', '/admin/pt', 'view')).body;
    assert.equal(ov.trainers.length, 2);
    assert.equal(ov.trainers[0].gymName, '스틸핏 강남점');

    assert.equal((await s.call('delete', `/operator/trainers/${made.id}`, op.token)).status, 200);
    assert.equal((await s.call('get', '/operator/gyms/gym1/pt', op.token)).body.trainers.length, 1);
    const audit = (await s.db.sql.query<{ action: string }>('SELECT action FROM audit_logs')).rows.map((r) => r.action);
    assert.ok(audit.includes('pt.trainer.hide'));
  } finally {
    await s.db.close();
  }
});

test('예약 요청 — 회원만, 희망 시간·전화번호, 운영자 수락(시간 하나)·거절(사유), 회원 취소, 전화번호는 운영자에게만', async () => {
  const s = await setup();
  try {
    const op = await operatorOf(s);
    const op2 = await operatorOf(s, 'gym2');
    const tr = (await s.call('post', '/operator/gyms/gym1/trainers', op.token, { name: '박강현', specialties: ['웨이트'], price: 55000 })).body.trainer;
    const m = await s.user('member');
    const anon = await s.user('anonymous');
    const form = { trainer: tr.id, slots: [slot(10, 24), slot(9, 23)], goal: '근비대', note: '저녁 선호', phone: '010-9876-5432' };
    assert.equal((await s.call('post', '/pt/requests', anon.token, form)).body.code, 'member-only');
    assert.equal((await s.call('post', '/pt/requests', m.token, { ...form, phone: '12' })).body.code, 'invalid-argument');
    assert.equal((await s.call('post', '/pt/requests', m.token, { ...form, trainer: '00000000-0000-4000-8000-000000000009' })).status, 404);

    const r1 = (await s.call('post', '/pt/requests', m.token, form)).body.request;
    assert.equal(r1.status, 'pending');
    assert.deepEqual(r1.slots, [slot(9, 23), slot(10, 24)]);
    assert.equal(r1.trainer.name, '박강현');
    assert.equal(r1.phone, undefined); // 회원 응답에도 전화번호는 다시 보내지 않음

    // 운영자: 자기 헬스장 요청만, 전화번호 보임
    const pt = (await s.call('get', '/operator/gyms/gym1/pt', op.token)).body;
    assert.equal(pt.requests[0].phone, '01098765432');
    assert.equal((await s.call('get', '/operator/gyms/gym1/pt', op2.token)).body.code, 'not-operator');
    assert.equal((await s.call('put', `/operator/pt-requests/${r1.id}`, op2.token, { status: 'accepted', slot: slot(9, 23) })).body.code, 'not-operator');
    assert.equal((await s.admin('get', '/admin/dashboard', 'view')).body.ptPending, 1);
    assert.ok(!JSON.stringify((await s.admin('get', '/admin/pt', 'view')).body).includes('01098765432')); // 관리자 웹에도 안 보임

    assert.equal((await s.call('put', `/operator/pt-requests/${r1.id}`, op.token, { status: 'accepted', slot: slot(11, 23) })).body.code, 'invalid-argument'); // 희망 시간 아님
    const acc = (await s.call('put', `/operator/pt-requests/${r1.id}`, op.token, { status: 'accepted', slot: slot(10, 24) })).body.request;
    assert.equal(acc.confirmedAt, slot(10, 24));
    assert.equal((await s.call('put', `/operator/pt-requests/${r1.id}`, op.token, { status: 'rejected', reason: '마감' })).body.code, 'wrong-status');

    s.tick(60_000);
    const r2 = (await s.call('post', '/pt/requests', m.token, form)).body.request;
    assert.equal((await s.call('put', `/operator/pt-requests/${r2.id}`, op.token, { status: 'rejected' })).body.code, 'invalid-argument'); // 사유
    await s.call('put', `/operator/pt-requests/${r2.id}`, op.token, { status: 'rejected', reason: '그 시간은 마감됐어요' });
    s.tick(60_000);
    const r3 = (await s.call('post', '/pt/requests', m.token, form)).body.request;
    assert.equal((await s.call('delete', `/pt/requests/${r3.id}`, op.token)).status, 404); // 남의 요청
    assert.equal((await s.call('delete', `/pt/requests/${r3.id}`, m.token)).status, 200);
    assert.equal((await s.call('delete', `/pt/requests/${r3.id}`, m.token)).status, 404); // 이미 취소

    const mine = (await s.call('get', '/pt/requests/mine', m.token)).body.requests;
    assert.deepEqual(mine.map((x: { status: string }) => x.status), ['canceled', 'rejected', 'accepted']);
    assert.equal(mine[1].reason, '그 시간은 마감됐어요');
    assert.equal(mine[2].confirmedAt, slot(10, 24));
  } finally {
    await s.db.close();
  }
});

test('예약 요청 — 기다리는 요청 3개 · 하루 5번, 트레이너를 내리면 기다리던 요청은 거절로, 탈퇴하면 요청도 지워짐', async () => {
  const s = await setup();
  try {
    const op = await operatorOf(s);
    const tr = (await s.call('post', '/operator/gyms/gym1/trainers', op.token, { name: '박강현' })).body.trainer;
    const m = await s.user('member');
    const form = { trainer: tr.id, slots: [slot(9)], phone: '01012345678' };
    const ids: string[] = [];
    for (let i = 0; i < 3; i++) ids.push((await s.call('post', '/pt/requests', m.token, form)).body.request.id);
    assert.equal((await s.call('post', '/pt/requests', m.token, form)).body.code, 'too-many'); // 기다리는 요청 3개
    await s.call('delete', `/pt/requests/${ids[0]}`, m.token);
    await s.call('delete', `/pt/requests/${ids[1]}`, m.token);
    await s.call('post', '/pt/requests', m.token, form);
    await s.call('post', '/pt/requests', m.token, form);
    await s.call('delete', `/pt/requests/${ids[2]}`, m.token);
    assert.equal((await s.call('post', '/pt/requests', m.token, form)).body.code, 'too-many'); // 하루 5번
    s.tick(86400_000 + 1000);

    assert.equal((await s.call('delete', `/operator/trainers/${tr.id}`, op.token)).status, 200);
    const mine = (await s.call('get', '/pt/requests/mine', m.token)).body.requests as { status: string; reason: string | null; trainer: { name: string } }[];
    assert.ok(mine.filter((x) => x.status === 'rejected').length === 2);
    assert.match(mine.find((x) => x.status === 'rejected')!.reason!, /트레이너 정보가 내려갔어요/);
    assert.equal(mine[0].trainer.name, '박강현'); // 내린 트레이너도 지난 요청에는 이름이 보임
    assert.equal((await s.call('post', '/pt/requests', m.token, { ...form, slots: [slot(9, 24)] })).status, 404); // 내린 트레이너

    assert.equal((await s.call('delete', '/me', m.token)).status, 200);
    assert.equal((await s.db.sql.query('SELECT 1 FROM pt_requests')).rows.length, 0);
  } finally {
    await s.db.close();
  }
});
