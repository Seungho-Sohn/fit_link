import { test } from 'node:test';
import assert from 'node:assert/strict';
import { handleAdmin, type AdminDeps } from '../src/admin-api.ts';
import { handle, type Deps } from '../src/app-api.ts';
import { issue } from '../src/app-auth.ts';
import type { Req } from '../src/http.ts';
import { signJwt } from '../src/jwt.ts';
import { migrate } from '../src/migrate.ts';
import { migrationFiles } from '../src/migrations.gen.ts';
import { bizNo } from '../src/operator-api.ts';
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

test('사업자등록번호 검증 숫자', () => {
  assert.equal(bizNo(BIZ), '2208162517');
  assert.equal(bizNo(' 220 81 62517 '), '2208162517');
  assert.equal(bizNo('220-81-62518'), undefined); // 마지막 자리 틀림
  assert.equal(bizNo('22081625'), undefined);
  assert.equal(bizNo(2208162517), undefined);
});

test('신청 — 회원만, 입력 검사, 중복·다시 신청, 내 신청 보기', async () => {
  const { db, call, user } = await setup();
  try {
    const anon = await user('anonymous');
    const a = await user('member');
    const form = { gym: 'gym1', businessNo: BIZ, contact: '김대표 010-1234-5678', note: '대표입니다' };
    assert.equal((await call('post', '/operator/apply', anon.token, form)).body.code, 'member-only');
    assert.equal((await call('post', '/operator/apply', a.token, { ...form, businessNo: '220-81-62518' })).body.code, 'invalid-argument');
    assert.equal((await call('post', '/operator/apply', a.token, { ...form, contact: '김대표' })).body.code, 'invalid-argument'); // 전화번호 없음
    assert.equal((await call('post', '/operator/apply', a.token, { ...form, gym: 'nope' })).status, 404);

    const made = await call('post', '/operator/apply', a.token, form);
    assert.equal(made.status, 200);
    assert.equal(made.body.status, 'pending');
    assert.equal((await call('post', '/operator/apply', a.token, form)).body.code, 'already-applied');
    const mine = (await call('get', '/operator/me', a.token)).body.applications;
    assert.deepEqual(mine.map((x: { gym: string; status: string }) => [x.gym, x.status]), [['gym1', 'pending']]);
    assert.ok(!JSON.stringify(mine).includes('2208162517')); // 번호는 돌려주지 않음
    // 확인 전에는 기구 등록 불가
    assert.equal((await call('put', '/operator/gyms/gym1/gear', a.token, { gear: ['g1'] })).body.code, 'not-operator');
  } finally {
    await db.close();
  }
});

test('관리자 승인 → 보유 기구 등록이 모든 회원의 기준 데이터에 바로 반영, 기록·되돌리기, 해제', async () => {
  const { db, call, admin, user, tick } = await setup();
  try {
    const op = await user('member');
    const other = await user('anonymous');
    await call('post', '/operator/apply', op.token, { gym: 'gym1', businessNo: BIZ, contact: '김대표 010-1234-5678' });

    assert.equal((await admin('get', '/admin/operators', 'view')).status, 403); // 연락처가 있어 ops 이상
    const list = (await admin('get', '/admin/operators', 'ops')).body.items;
    assert.equal(list.length, 1);
    assert.equal(list[0].businessNo, '220-81-62517');
    assert.equal(list[0].gymName, '스틸핏 강남점');
    assert.equal((await admin('get', '/admin/dashboard', 'view')).body.operatorsPending, 1);
    assert.equal((await admin('put', `/admin/operators/${list[0].id}`, 'ops', { status: 'rejected' })).body.code, 'invalid-argument'); // 거절은 사유 필수
    assert.equal((await admin('put', `/admin/operators/${list[0].id}`, 'ops', { status: 'approved' })).status, 200);
    assert.equal((await admin('put', `/admin/operators/${list[0].id}`, 'ops', { status: 'approved' })).body.code, 'wrong-status');

    const before = (await call('get', '/catalog', other.token)).body;
    assert.deepEqual(before.gymGear.gym1, ['g1', 'g2']);
    assert.deepEqual(before.operatorGyms, []);

    assert.equal((await call('put', '/operator/gyms/gym1/gear', op.token, { gear: ['g3', 'zz'] })).body.code, 'invalid-argument'); // 없는 기구
    assert.equal((await call('put', '/operator/gyms/gym2/gear', op.token, { gear: ['g3'] })).body.code, 'not-operator'); // 다른 헬스장
    tick(1000);
    assert.deepEqual((await call('put', '/operator/gyms/gym1/gear', op.token, { gear: ['g3', 'g1', 'g3'] })).body.gear, ['g3', 'g1']);
    const after = (await call('get', '/catalog', other.token, {}, { version: String(before.version) })).body;
    assert.equal(after.changed, true);
    assert.deepEqual(after.gymGear.gym1, ['g1', 'g3']);
    assert.deepEqual(after.operatorGyms, ['gym1']);
    assert.deepEqual((await admin('get', '/admin/catalog', 'view')).body.gymGear.gym1, ['g1', 'g2']); // 관리자 웹 기준 데이터는 기본 목록
    assert.deepEqual((await call('get', '/operator/me', op.token)).body.applications[0].gear, ['g3', 'g1']);

    tick(1000);
    await call('put', '/operator/gyms/gym1/gear', op.token, { gear: ['g2'] });
    const og = (await admin('get', '/admin/operator-gear', 'view')).body;
    assert.deepEqual(og.gyms.map((g: { gym: string; gear: string[] }) => [g.gym, g.gear]), [['gym1', ['g2']]]);
    assert.deepEqual(og.log.map((l: { prev: string[] | null; gear: string[] | null }) => [l.prev, l.gear]), [[['g3', 'g1'], ['g2']], [null, ['g3', 'g1']]]);
    assert.equal(og.log[0].by, '운영자');

    // 되돌리기: 최근 변경 → 그 전 목록, 첫 변경 → 기본 목록
    assert.equal((await admin('post', `/admin/operator-gear/${og.log[0].id}/revert`, 'ops', {})).body.code, 'invalid-argument'); // 사유 필수
    assert.deepEqual((await admin('post', `/admin/operator-gear/${og.log[0].id}/revert`, 'ops', { reason: '운영자 실수' })).body.gear, ['g3', 'g1']);
    assert.equal((await admin('post', `/admin/operator-gear/${og.log[1].id}/revert`, 'ops', { reason: '기본 목록으로' })).body.gear, null);
    const back = (await call('get', '/catalog', other.token)).body;
    assert.deepEqual(back.gymGear.gym1, ['g1', 'g2']);
    assert.deepEqual(back.operatorGyms, []);
    assert.match((await admin('get', '/admin/operator-gear', 'view')).body.log[0].by, /^관리자 ops@/);

    // 해제하면 더는 등록 못 함 (사유 필수), 다시 신청 가능
    assert.equal((await admin('put', `/admin/operators/${list[0].id}`, 'ops', { status: 'revoked', reason: '폐업 확인' })).status, 200);
    assert.equal((await call('put', '/operator/gyms/gym1/gear', op.token, { gear: ['g1'] })).body.code, 'not-operator');
    const me = (await call('get', '/operator/me', op.token)).body.applications[0];
    assert.equal(me.status, 'revoked');
    assert.equal(me.reason, '폐업 확인');
    assert.equal((await call('post', '/operator/apply', op.token, { gym: 'gym1', businessNo: BIZ, contact: '김대표 010-1234-5678' })).body.status, 'pending');

    const actions = (await db.sql.query<{ action: string }>('SELECT action FROM audit_logs')).rows.map((l) => l.action); // 감사 기록 화면은 full만
    for (const x of ['operator.approve', 'operator.gear.revert', 'operator.revoke']) assert.ok(actions.includes(x), x);
  } finally {
    await db.close();
  }
});

test('확인 필요 — 운영자 목록에 있는 기구에 회원 "없어요" 2명 이상', async () => {
  const { db, call, admin, user } = await setup();
  try {
    const op = await user('member');
    await call('post', '/operator/apply', op.token, { gym: 'gym1', businessNo: BIZ, contact: '010-1234-5678' });
    const id = (await admin('get', '/admin/operators', 'ops')).body.items[0].id;
    await admin('put', `/admin/operators/${id}`, 'ops', { status: 'approved' });
    await call('put', '/operator/gyms/gym1/gear', op.token, { gear: ['g1', 'g3'] });
    for (let i = 0; i < 3; i++) {
      const u = await user('anonymous');
      await call('put', '/gear-reports/gym1/g3', u.token, { present: i === 2 }); // 없어요 2 · 있어요 1
      await call('put', '/gear-reports/gym1/g2', u.token, { present: false }); // 운영자 목록에 없는 기구는 대상 아님
    }
    const u = await user('anonymous');
    await call('put', '/gear-reports/gym1/g1', u.token, { present: false }); // 1명뿐
    assert.deepEqual((await admin('get', '/admin/operator-gear', 'view')).body.check, [{ gym: 'gym1', name: '스틸핏 강남점', gear: 'g3', missing: 2, present: 1 }]);
  } finally {
    await db.close();
  }
});

test('탈퇴하면 신청이 지워지고, 등록한 목록은 헬스장에 남음', async () => {
  const { db, call, admin, user } = await setup();
  try {
    const op = await user('member');
    await call('post', '/operator/apply', op.token, { gym: 'gym1', businessNo: BIZ, contact: '010-1234-5678' });
    const id = (await admin('get', '/admin/operators', 'ops')).body.items[0].id;
    await admin('put', `/admin/operators/${id}`, 'ops', { status: 'approved' });
    await call('put', '/operator/gyms/gym1/gear', op.token, { gear: ['g1'] });
    assert.equal((await call('delete', '/me', op.token)).status, 200);
    assert.deepEqual((await admin('get', '/admin/operators', 'ops', undefined, { filter: 'all' })).body.items, []);
    const og = (await admin('get', '/admin/operator-gear', 'view')).body;
    assert.deepEqual(og.gyms[0].gear, ['g1']);
    assert.equal(og.gyms[0].by, null);
  } finally {
    await db.close();
  }
});
