import { test } from 'node:test';
import { defaultAiSettings } from '../src/ai.ts';
import assert from 'node:assert/strict';
import { handleAdmin, lockMinutes, sessionHours, type AdminDeps } from '../src/admin-api.ts';
import { runAdmin } from '../src/admin-action.ts';
import { base32, checkTotp, hashPassword, hotp, openSecret, sealSecret, totpStep, verifyPassword } from '../src/auth-crypto.ts';
import type { Req } from '../src/http.ts';
import { migrate } from '../src/migrate.ts';
import { migrationFiles } from '../src/migrations.gen.ts';
import { freshDb, type TestDb } from './support/db.ts';

const secret = 'admin-secret-0123456789-abcdefghijklmn';
const bootstrapValue = 'bootstrap-value-123456';

/* ---------- 암호 도구 ---------- */

test('OTP — RFC 6238 시험값, 앞뒤 30초, 같은 칸 재사용 막기', () => {
  const key = Buffer.from('12345678901234567890');
  assert.equal(hotp(key, totpStep(59), 8), '94287082'); // RFC 6238 부록 B
  assert.equal(hotp(key, totpStep(1111111109), 8), '07081804');
  const now = 1_800_000_000;
  const code = hotp(key, totpStep(now));
  assert.equal(checkTotp(key, code, now, null), totpStep(now));
  assert.equal(checkTotp(key, code, now + 30, null), totpStep(now)); // 30초 늦어도 됨
  assert.equal(checkTotp(key, code, now + 90, null), undefined);
  assert.equal(checkTotp(key, code, now, totpStep(now)), undefined); // 이미 쓴 코드
  assert.equal(checkTotp(key, '12345', now, null), undefined);
  assert.equal(base32(Buffer.from('foobar')), 'MZXW6YTBOI'); // RFC 4648
});

test('비밀번호 해시 · OTP 비밀 암호화', async () => {
  const h = await hashPassword('correct horse battery');
  assert.ok(h.startsWith('scrypt$'));
  assert.equal(await verifyPassword('correct horse battery', h), true);
  assert.equal(await verifyPassword('wrong horse battery', h), false);
  assert.notEqual(await hashPassword('correct horse battery'), h); // 소금이 달라 매번 다름
  const sealed = sealSecret(Buffer.from('otp-key'), secret);
  assert.equal(openSecret(sealed, secret)?.toString(), 'otp-key');
  assert.equal(openSecret(sealed, 'other-secret-0123456789-abcdefghijkl'), undefined);
  assert.ok(!sealed.includes(Buffer.from('otp-key').toString('base64url')));
});

/* ---------- 관리자 API ---------- */

type Call = (method: string, path: string, opts?: { body?: object; token?: string; query?: Record<string, string> }) => Promise<{ status: number; body: any }>;

async function setup(bootstrap?: string) {
  const db: TestDb = await freshDb();
  await migrate(db.sql, migrationFiles);
  let clock = new Date('2026-12-10T01:00:00Z');
  const deps: AdminDeps = { sql: db.sql, secret, bootstrap, now: () => clock };
  const call: Call = async (method, path, opts = {}) => {
    const req: Req = { method, path, query: opts.query ?? {}, headers: opts.token ? { authorization: `Bearer ${opts.token}` } : {}, body: (opts.body ?? {}) as Record<string, unknown> };
    const r = await handleAdmin(req, deps);
    return { status: r.statusCode, body: JSON.parse(r.body) };
  };
  const tick = (ms: number) => (clock = new Date(clock.getTime() + ms));
  const nowSec = () => Math.floor(clock.getTime() / 1000);
  /** 로그인 끝까지 (처음이면 OTP 등록) → 세션 토큰 */
  const keys = new Map<string, Buffer>();
  const signIn = async (email: string, password: string): Promise<string> => {
    const l = await call('post', '/admin/login', { body: { email, password } });
    assert.equal(l.status, 200, JSON.stringify(l.body));
    if (l.body.next === 'enroll') {
      const en = await call('post', '/admin/totp/enroll', { token: l.body.ticket });
      keys.set(email, Buffer.from(base32Decode(en.body.secret)));
    }
    tick(30_000); // 같은 칸 재사용 막기 때문에 다음 칸에서
    const v = await call('post', '/admin/totp/verify', { token: l.body.ticket, body: { code: hotp(keys.get(email)!, totpStep(nowSec())) } });
    assert.equal(v.status, 200, JSON.stringify(v.body));
    return v.body.token;
  };
  return { db, deps, call, tick, nowSec, signIn, keys };
}

function base32Decode(s: string): number[] {
  const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
  let bits = 0, value = 0;
  const out: number[] = [];
  for (const ch of s) {
    value = (value << 5) | alphabet.indexOf(ch);
    bits += 5;
    if (bits >= 8) {
      out.push((value >>> (bits - 8)) & 255);
      bits -= 8;
    }
  }
  return out;
}

test('첫 관리자 — 준비 값이 없으면 주소가 없고, 맞으면 한 번만', async () => {
  const off = await setup();
  try {
    assert.equal((await off.call('post', '/admin/bootstrap', { body: { token: 'x', email: 'a@b.kr', password: 'p'.repeat(12) } })).status, 404);
  } finally {
    await off.db.close();
  }
  const { db, call } = await setup(bootstrapValue);
  try {
    const body = { token: bootstrapValue, email: 'Boss@Gymvia.kr', password: 'long-enough-password' };
    assert.equal((await call('post', '/admin/bootstrap', { body: { ...body, token: 'wrong-value-12345678' } })).status, 403);
    assert.equal((await call('post', '/admin/bootstrap', { body: { ...body, password: 'short' } })).body.code, 'invalid-argument');
    assert.equal((await call('post', '/admin/bootstrap', { body })).status, 200);
    assert.equal((await call('post', '/admin/bootstrap', { body: { ...body, email: 'two@gymvia.kr' } })).status, 409);
    const { rows } = await db.sql.query<{ email: string; role: string; password_hash: string }>('SELECT email, role, password_hash FROM admins');
    assert.deepEqual([rows[0].email, rows[0].role], ['boss@gymvia.kr', 'full']);
    assert.ok(!rows[0].password_hash.includes('long-enough'));
  } finally {
    await db.close();
  }
});

test('로그인 — 비밀번호 → OTP 등록 → 코드 → 토큰, 틀리면 5번에 잠금', async () => {
  const { db, call, tick, nowSec, signIn, keys } = await setup(bootstrapValue);
  try {
    await call('post', '/admin/bootstrap', { body: { token: bootstrapValue, email: 'boss@gymvia.kr', password: 'long-enough-password' } });
    assert.equal((await call('get', '/admin/me')).status, 401);
    assert.equal((await call('post', '/admin/login', { body: { email: 'nobody@gymvia.kr', password: 'whatever-password' } })).body.code, 'invalid-login');

    const token = await signIn('boss@gymvia.kr', 'long-enough-password');
    assert.deepEqual((await call('get', '/admin/me', { token })).body.role, 'full');

    // 두 번째 로그인은 OTP 코드만 (등록은 한 번)
    const l = await call('post', '/admin/login', { body: { email: 'BOSS@gymvia.kr', password: 'long-enough-password' } });
    assert.equal(l.body.next, 'totp');
    assert.equal((await call('post', '/admin/totp/enroll', { token: l.body.ticket })).status, 409);
    assert.equal((await call('get', '/admin/me', { token: l.body.ticket })).status, 401); // 비밀번호 단계 토큰으로는 못 씀
    tick(30_000);
    const code = hotp(keys.get('boss@gymvia.kr')!, totpStep(nowSec()));
    assert.equal((await call('post', '/admin/totp/verify', { token: l.body.ticket, body: { code } })).status, 200);
    assert.equal((await call('post', '/admin/totp/verify', { token: l.body.ticket, body: { code } })).body.code, 'invalid-code'); // 같은 코드 다시

    // 비밀번호 5번 틀리면 잠금 → 맞아도 423 → 15분 뒤 풀림
    // (위에서 OTP 재사용 1번도 실패로 셈 — 비밀번호·OTP 실패를 합쳐 5번)
    const tries: number[] = [];
    for (let i = 0; i < 5; i++) tries.push((await call('post', '/admin/login', { body: { email: 'boss@gymvia.kr', password: 'wrong-password-xx' } })).status);
    assert.deepEqual(tries, [401, 401, 401, 401, 423]);
    assert.equal((await call('post', '/admin/login', { body: { email: 'boss@gymvia.kr', password: 'long-enough-password' } })).status, 423);
    tick(lockMinutes * 60_000 + 1000);
    assert.equal((await call('post', '/admin/login', { body: { email: 'boss@gymvia.kr', password: 'long-enough-password' } })).status, 200);

    // 세션은 8시간
    tick(sessionHours * 3600_000);
    assert.equal((await call('get', '/admin/me', { token })).status, 401);

    const { rows } = await db.sql.query<{ action: string }>('SELECT action FROM audit_logs ORDER BY id');
    const actions = rows.map((r) => r.action);
    for (const a of ['admin.bootstrap', 'admin.otp-enrolled', 'admin.login', 'admin.otp-failed', 'admin.login-failed']) assert.ok(actions.includes(a), a);
  } finally {
    await db.close();
  }
});

test('권한 — view는 보기만, ops는 운영, 관리자 계정은 full만 · 비밀번호를 바꾸면 이전 토큰 무효', async () => {
  const { db, call, signIn, tick } = await setup(bootstrapValue);
  try {
    await call('post', '/admin/bootstrap', { body: { token: bootstrapValue, email: 'boss@gymvia.kr', password: 'long-enough-password' } });
    const boss = await signIn('boss@gymvia.kr', 'long-enough-password');
    for (const [email, role] of [['ops@gymvia.kr', 'ops'], ['view@gymvia.kr', 'view']]) {
      assert.equal((await call('post', '/admin/admins', { token: boss, body: { email, role, password: 'temp-password-123' } })).status, 200);
    }
    assert.equal((await call('post', '/admin/admins', { token: boss, body: { email: 'ops@gymvia.kr', role: 'ops', password: 'temp-password-123' } })).body.code, 'conflict');
    const ops = await signIn('ops@gymvia.kr', 'temp-password-123');
    const view = await signIn('view@gymvia.kr', 'temp-password-123');

    assert.equal((await call('get', '/admin/dashboard', { token: view })).status, 200);
    assert.equal((await call('post', '/admin/notices', { token: view, body: { title: 't', body: 'b' } })).status, 403);
    assert.equal((await call('post', '/admin/notices', { token: ops, body: { title: 't', body: 'b' } })).status, 200);
    assert.equal((await call('get', '/admin/admins', { token: ops })).status, 403);
    assert.equal((await call('get', '/admin/admins', { token: boss })).body.admins.length, 3);

    // 내 권한은 못 낮춤 · 다른 사람은 끌 수 있음 → 그 사람 토큰 무효
    const list = (await call('get', '/admin/admins', { token: boss })).body.admins as { id: string; email: string }[];
    const bossId = list.find((a) => a.email === 'boss@gymvia.kr')!.id, opsId = list.find((a) => a.email === 'ops@gymvia.kr')!.id;
    assert.equal((await call('put', `/admin/admins/${bossId}`, { token: boss, body: { role: 'view' } })).body.code, 'invalid-argument');
    assert.equal((await call('put', `/admin/admins/${opsId}`, { token: boss, body: { disabled: true } })).status, 200);
    assert.equal((await call('get', '/admin/me', { token: ops })).status, 401);

    // 비밀번호 바꾸기 → 이전 토큰 무효
    tick(2000);
    assert.equal((await call('post', '/admin/password', { token: view, body: { current: 'temp-password-123', next: 'my-new-password-1' } })).status, 200);
    assert.equal((await call('get', '/admin/me', { token: view })).status, 401);
  } finally {
    await db.close();
  }
});

test('기준 데이터 — 저장·보유 기구·삭제(사유 필수, 제보도 지워짐)·CSV 한 번에 바꾸기(dryRun)', async () => {
  const { db, call, signIn } = await setup(bootstrapValue);
  try {
    await call('post', '/admin/bootstrap', { body: { token: bootstrapValue, email: 'boss@gymvia.kr', password: 'long-enough-password' } });
    const t = await signIn('boss@gymvia.kr', 'long-enough-password');
    const gear = { brand: 'Hammer Strength', line: 'Plate-Loaded', nameKo: '프론트 풀다운', nameEn: 'Front Pulldown', category: '랫풀다운', drive: '플레이트 로디드', target: '광배근' };
    const gym = { name: '스틸핏 강남점', lat: 37.4997, lng: 127.03, area: 150, rating: 4.8, hours: '06:00–24:00', perk: 'PT 가능', chain: '스틸핏' };
    assert.equal((await call('put', '/admin/gear/hs-pl-pulldown', { token: t, body: gear })).status, 200);
    assert.equal((await call('put', '/admin/gyms/steelfit-gangnam', { token: t, body: { ...gym, gear: ['hs-pl-pulldown'] } })).status, 200);
    assert.equal((await call('put', '/admin/gyms/Bad_ID', { token: t, body: gym })).body.code, 'invalid-argument');
    assert.equal((await call('put', '/admin/gyms/far', { token: t, body: { ...gym, name: '먼 곳', lat: 40.7 } })).body.code, 'invalid-argument');
    assert.equal((await call('put', '/admin/gyms/other', { token: t, body: gym })).body.code, 'conflict'); // 같은 이름
    assert.equal((await call('put', '/admin/gyms/x-gym', { token: t, body: { ...gym, name: 'X', gear: ['no-such-gear'] } })).body.code, 'conflict');
    assert.equal((await call('put', '/admin/exercises/lat-pulldown', { token: t, body: { name: '랫풀다운', part: '등', needs: ['랫풀다운'] } })).status, 200);

    const cat = (await call('get', '/admin/catalog', { token: t })).body;
    assert.deepEqual(cat.gymGear, { 'steelfit-gangnam': ['hs-pl-pulldown'] });
    assert.equal(cat.version, 3); // 저장 3번 → 버전 3

    // 제보가 있는 헬스장을 지우면 제보도 지워짐 — 사유 필수
    const { rows: u } = await db.sql.query<{ id: string }>("INSERT INTO users (device_hash) VALUES ('h') RETURNING id");
    await db.sql.query("INSERT INTO gear_reports (user_id, gym_id, gear_id, present) VALUES ($1, 'steelfit-gangnam', 'hs-pl-pulldown', false)", [u[0].id]);
    const reports = (await call('get', '/admin/reports', { token: t })).body.reports;
    assert.deepEqual([reports[0].gymName, reports[0].gearName, reports[0].yes, reports[0].no], ['스틸핏 강남점', '프론트 풀다운', 0, 1]);

    // CSV 한 번에 바꾸기: 미리 보기(dryRun)는 바꾸지 않음
    const importBody = {
      gyms: [{ id: 'coregym24-yeoksam', ...gym, name: '코어짐24 역삼', chain: '코어짐24' }],
      gear: [{ id: 'hs-pl-pulldown', ...gear }],
      exercises: [{ id: 'lat-pulldown', name: '랫풀다운', part: '등', needs: ['랫풀다운'] }],
      gymGear: { 'coregym24-yeoksam': ['hs-pl-pulldown'] },
    };
    const dry = (await call('post', '/admin/catalog/import', { token: t, body: { ...importBody, dryRun: true } })).body;
    assert.deepEqual([dry.dryRun, dry.removed.gyms, dry.reportsRemoved], [true, 1, 1]);
    assert.equal((await call('get', '/admin/catalog', { token: t })).body.gyms[0].id, 'steelfit-gangnam'); // 그대로
    assert.equal((await call('post', '/admin/catalog/import', { token: t, body: importBody })).body.code, 'invalid-argument'); // 사유 없음
    const done = (await call('post', '/admin/catalog/import', { token: t, body: { ...importBody, reason: '제휴 헬스장 목록 교체' } })).body;
    assert.deepEqual([done.dryRun, done.gyms, done.gymGear, done.reportsRemoved], [false, 1, 1, 1]);
    const after = (await call('get', '/admin/catalog', { token: t })).body;
    assert.deepEqual(after.gyms.map((g: { id: string }) => g.id), ['coregym24-yeoksam']);
    assert.equal(after.version, 4);

    assert.equal((await call('delete', '/admin/gyms/coregym24-yeoksam', { token: t })).body.code, 'invalid-argument'); // 사유 없음
    assert.equal((await call('delete', '/admin/gyms/coregym24-yeoksam', { token: t, body: { reason: '폐업' } })).status, 200);
    assert.equal((await call('delete', '/admin/gyms/coregym24-yeoksam', { token: t, body: { reason: '폐업' } })).status, 404);
    const { rows: logs } = await db.sql.query<{ action: string; reason: string | null }>("SELECT action, reason FROM audit_logs WHERE action IN ('catalog.import', 'gym.delete')");
    assert.deepEqual(logs.map((l) => [l.action, l.reason]), [['catalog.import', '제휴 헬스장 목록 교체'], ['gym.delete', '폐업']]);
  } finally {
    await db.close();
  }
});

test('제보 정리 · 공지 · 앱 설정 · 감사 기록', async () => {
  const { db, call, signIn } = await setup(bootstrapValue);
  try {
    await call('post', '/admin/bootstrap', { body: { token: bootstrapValue, email: 'boss@gymvia.kr', password: 'long-enough-password' } });
    const t = await signIn('boss@gymvia.kr', 'long-enough-password');
    await db.sql.exec(`
      INSERT INTO gear_catalog VALUES ('g1', 'B', 'L', '기구', 'Gear', '랫풀다운', '셀렉토라이즈드', '등');
      INSERT INTO gyms (id, name, lat, lng) VALUES ('gym1', '짐1', 37.5, 127.0);
      INSERT INTO users (device_hash) VALUES ('a'), ('b');
      INSERT INTO gear_reports (user_id, gym_id, gear_id, present) SELECT id, 'gym1', 'g1', false FROM users;
    `);
    assert.equal((await call('delete', '/admin/reports/gym1/g1', { token: t })).body.code, 'invalid-argument');
    assert.deepEqual((await call('delete', '/admin/reports/gym1/g1', { token: t, body: { reason: '같은 사람의 장난 제보' } })).body, { deleted: 2 });

    const n = (await call('post', '/admin/notices', { token: t, body: { title: '점검 안내', body: '12월 20일 새벽 점검', endsAt: '2026-12-21T00:00:00Z' } })).body;
    assert.equal(n.title, '점검 안내');
    assert.equal((await call('post', '/admin/notices', { token: t, body: { title: '', body: 'x' } })).body.code, 'invalid-argument');
    assert.equal((await call('put', `/admin/notices/${n.id}`, { token: t, body: { title: '점검 안내(변경)', body: '12월 21일' } })).body.title, '점검 안내(변경)');
    assert.equal((await call('get', '/admin/notices', { token: t })).body.notices.length, 1);
    assert.equal((await call('delete', `/admin/notices/${n.id}`, { token: t })).status, 200);

    assert.equal((await call('put', '/admin/config/minAppVersion', { token: t, body: { value: '2.15.0' } })).status, 200);
    assert.equal((await call('put', '/admin/config/features', { token: t, body: { value: { ncpReports: true } } })).status, 200);
    assert.equal((await call('put', '/admin/config/1bad', { token: t, body: { value: 1 } })).body.code, 'invalid-argument');
    assert.deepEqual((await call('get', '/admin/config', { token: t })).body.config.map((c: { key: string; value: unknown }) => [c.key, c.value]), [
      ['ai', defaultAiSettings], // 004_ai.sql의 처음 값
      ['features', { ncpReports: true }],
      ['minAppVersion', '2.15.0'],
    ]);

    const page1 = (await call('get', '/admin/audit', { token: t, query: { limit: '3' } })).body;
    assert.equal(page1.logs.length, 3);
    assert.equal(page1.logs[0].action, 'config.set');
    assert.equal(page1.logs[0].admin, 'boss@gymvia.kr');
    const page2 = (await call('get', '/admin/audit', { token: t, query: { limit: '3', before: String(page1.next) } })).body;
    assert.ok(page2.logs[0].id < page1.logs[2].id + 1);
    const all = JSON.stringify((await call('get', '/admin/audit', { token: t, query: { limit: '200' } })).body);
    assert.ok(!all.includes('long-enough-password')); // 비밀번호는 기록에 없음
  } finally {
    await db.close();
  }
});

test('admin 액션 — ADMIN_SECRET 없으면 500, 없는 주소는 DB 연결 없이', async () => {
  const params = { DB_HOST: 'db.internal', DB_NAME: 'gymvia', DB_USER: 'gymvia_app', DB_PASSWORD: 's3cret' };
  const never = async () => assert.fail('DB에 연결하면 안 됨');
  assert.equal((await runAdmin({ ...params, ADMIN_SECRET: secret, __ow_method: 'get', __ow_path: '/admin/nope' }, never)).statusCode, 404);
  const r = await runAdmin({ ...params, __ow_method: 'get', __ow_path: '/admin/me' }, never);
  assert.equal(r.statusCode, 500);
  assert.ok(!r.body.includes('s3cret'));
});
