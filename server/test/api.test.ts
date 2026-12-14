import { test } from 'node:test';
import { defaultAiSettings } from '../src/ai.ts';
import assert from 'node:assert/strict';
import { runApi } from '../src/api-action.ts';
import { handle, tokenDays, type Deps } from '../src/app-api.ts';
import { matchPath, parseRequest, type Http, type Req } from '../src/http.ts';
import { deviceHash, signToken, verifyToken } from '../src/jwt.ts';
import { migrate } from '../src/migrate.ts';
import { migrationFiles } from '../src/migrations.gen.ts';
import { freshDb, type TestDb } from './support/db.ts';

const secret = 'test-secret-0123456789-abcdefghijklmnop';
const t0 = new Date('2026-12-09T03:00:00Z');

/* ---------- 요청 해석 · 경로 · 토큰 (DB 없음) ---------- */

test('OpenWhisk 요청 해석 — JSON이 params에 합쳐진 경우 · 원문 본문 · base64 · 쿼리 문자열', () => {
  const merged = parseRequest({ __ow_method: 'POST', __ow_path: '/dev/auth/anonymous', __ow_headers: { 'Content-Type': 'application/json' }, deviceId: 'abc', DB_PASSWORD: 'x', JWT_SECRET: 'y' });
  assert.equal(merged.method, 'post');
  assert.equal(merged.path, '/dev/auth/anonymous');
  assert.deepEqual(merged.body, { deviceId: 'abc' }); // 디폴트 파라미터(대문자)는 섞이지 않음
  assert.equal(merged.headers['content-type'], 'application/json');

  const raw = parseRequest({ __ow_method: 'put', __ow_path: 'gear-reports/a/b', __ow_body: '{"present":true}', __ow_query: 'since=2026-12-01T00:00:00Z' });
  assert.equal(raw.path, '/gear-reports/a/b');
  assert.deepEqual(raw.body, { present: true });
  assert.equal(raw.query.since, '2026-12-01T00:00:00Z');

  // NCP API Gateway는 경로를 넘기지 않음 → 머리글 X-Gymvia-Path, 브라우저 시험은 ?_path=
  assert.equal(parseRequest({ __ow_path: '', __ow_headers: { 'X-Gymvia-Path': '/gear-reports/a/b?x=1' } }).path, '/gear-reports/a/b');
  assert.equal(parseRequest({ __ow_path: '/', __ow_headers: { 'x-gymvia-path': '/catalog' } }).path, '/catalog'); // 실제로는 '/'가 온다
  assert.equal(parseRequest({ __ow_path: '/', _path: '/app-config' }).path, '/app-config');
  const q = parseRequest({ __ow_query: '_path=/app-config&since=1' });
  assert.equal(q.path, '/app-config');
  assert.deepEqual(q.query, { since: '1' });
  assert.equal(parseRequest({ _path: '/catalog', version: '3' }).path, '/catalog'); // 쿼리가 params에 합쳐져 온 경우
  assert.equal(parseRequest({ __ow_path: '/dev/catalog', __ow_headers: { 'x-gymvia-path': '/other' } }).path, '/dev/catalog'); // 경로가 오면 그쪽이 우선

  const b64 = parseRequest({ __ow_body: Buffer.from('{"present":false}').toString('base64') });
  assert.deepEqual(b64.body, { present: false });
  assert.deepEqual(parseRequest({ __ow_body: 'not json' }).body, {});
  assert.equal(parseRequest({}).method, 'get');
});

test('경로 맞추기 — 앞에 스테이지가 붙어도 끝부분으로', () => {
  assert.deepEqual(matchPath('/gear-reports/:gym/:gear', '/dev/gear-reports/steelfit-gangnam/hs-pl-pulldown'), { gym: 'steelfit-gangnam', gear: 'hs-pl-pulldown' });
  assert.equal(matchPath('/gear-reports/:gym/:gear', '/gear-reports/mine'), undefined);
  assert.deepEqual(matchPath('/catalog', '/gymvia-api/dev/catalog'), {});
  assert.equal(matchPath('/catalog', '/catalog/extra'), undefined);
});

test('토큰 — 서명·만료·변조·다른 키', () => {
  const now = Math.floor(t0.getTime() / 1000);
  const token = signToken({ sub: 'u1', role: 'anonymous', iat: now, exp: now + 60 }, secret);
  assert.equal(verifyToken(token, secret, now)?.sub, 'u1');
  assert.equal(verifyToken(token, secret, now + 60), undefined); // 만료
  assert.equal(verifyToken(token, 'other-secret-0123456789-abcdefghijklmn', now), undefined);
  const [h, , s] = token.split('.');
  const forged = `${h}.${Buffer.from(JSON.stringify({ sub: 'admin', role: 'admin', iat: now, exp: now + 999 })).toString('base64url')}.${s}`;
  assert.equal(verifyToken(forged, secret, now), undefined);
  const none = `${Buffer.from('{"alg":"none","typ":"JWT"}').toString('base64url')}.${token.split('.')[1]}.`;
  assert.equal(verifyToken(none, secret, now), undefined);
  assert.notEqual(deviceHash('device-1234567890ab', secret), deviceHash('device-1234567890ab', 'other-secret-0123456789-abcdefghijklmn'));
});

/* ---------- API (DB: CI PostgreSQL 또는 PGlite) ---------- */

async function setup(): Promise<{ db: TestDb; call: (method: string, path: string, opts?: { body?: object; token?: string; query?: Record<string, string> }) => Promise<{ status: number; body: any }>; deps: Deps }> {
  const db = await freshDb();
  await migrate(db.sql, migrationFiles);
  await db.sql.exec(`
    INSERT INTO gear_catalog VALUES ('hs-pl-pulldown', 'Hammer Strength', 'Plate-Loaded', '프론트 풀다운', 'Front Pulldown', '랫풀다운', '플레이트 로디드', '광배근');
    INSERT INTO gyms (id, name, lat, lng, area, rating, hours, perk, chain) VALUES ('steelfit-gangnam', '스틸핏 강남점', 37.4997, 127.03, 150, 4.8, '06:00–24:00', 'PT 가능', '스틸핏');
    INSERT INTO gym_gear (gym_id, gear_id) VALUES ('steelfit-gangnam', 'hs-pl-pulldown');
    INSERT INTO exercises VALUES ('lat-pulldown', '랫풀다운', '등', '{랫풀다운}');
    UPDATE catalog_meta SET version = 3;
  `);
  let clock = t0;
  const deps: Deps = { sql: db.sql, secret, now: () => clock };
  const call = async (method: string, path: string, opts: { body?: object; token?: string; query?: Record<string, string> } = {}) => {
    const req: Req = { method, path, query: opts.query ?? {}, headers: opts.token ? { authorization: `Bearer ${opts.token}` } : {}, body: (opts.body ?? {}) as Record<string, unknown> };
    const r: Http = await handle(req, deps);
    return { status: r.statusCode, body: JSON.parse(r.body) };
  };
  (deps as { tick?: (ms: number) => void }).tick = (ms) => (clock = new Date(clock.getTime() + ms));
  return { db, call, deps };
}

test('익명 토큰 — 같은 기기는 같은 사용자, 기기 ID 검사, 30일 만료', async () => {
  const { db, call } = await setup();
  try {
    const a = await call('post', '/auth/anonymous', { body: { deviceId: 'device-1234567890ab' } });
    assert.equal(a.status, 200);
    assert.equal(a.body.expiresAt, new Date(t0.getTime() + tokenDays * 86400_000).toISOString());
    const again = await call('post', '/auth/anonymous', { body: { deviceId: 'device-1234567890ab' } });
    assert.equal(again.body.userId, a.body.userId);
    const other = await call('post', '/auth/anonymous', { body: { deviceId: 'device-other-000000' } });
    assert.notEqual(other.body.userId, a.body.userId);
    for (const deviceId of [undefined, 'short', 'has space 1234567890', 42]) {
      assert.equal((await call('post', '/auth/anonymous', { body: { deviceId } })).body.code, 'invalid-argument');
    }
    // 기기 ID 원래 값은 DB에 없다
    const { rows } = await db.sql.query<{ device_hash: string }>('SELECT device_hash FROM users');
    assert.ok(rows.every((r) => !r.device_hash.includes('device')));
  } finally {
    await db.close();
  }
});

test('기구 제보 — 쓰기·다시 쓰기·읽기(mine)·since·지우기, 토큰 없으면 401', async () => {
  const { db, call, deps } = await setup();
  try {
    const me = (await call('post', '/auth/anonymous', { body: { deviceId: 'device-me-000000000' } })).body.token;
    const you = (await call('post', '/auth/anonymous', { body: { deviceId: 'device-you-00000000' } })).body.token;
    const put = (token: string, present: unknown, gym = 'steelfit-gangnam', gear = 'hs-pl-pulldown') => call('put', `/gear-reports/${gym}/${gear}`, { token, body: { present } });

    assert.equal((await call('get', '/gear-reports')).status, 401);
    assert.equal((await call('get', '/gear-reports', { token: 'x.y.z' })).body.code, 'unauthenticated');
    assert.equal((await put(me, true)).status, 200);
    assert.equal((await put(me, false)).status, 200); // 다시 보내면 바뀜 (한 줄)
    assert.equal((await put(you, true)).status, 200);
    assert.equal((await put(me, 'yes')).body.code, 'invalid-argument');
    assert.equal((await put(me, true, 'nowhere')).status, 404);
    assert.equal((await put(me, true, 'Bad_ID')).body.code, 'invalid-argument');

    const list = await call('get', '/gear-reports', { token: me });
    assert.equal(list.body.full, true);
    assert.deepEqual(
      list.body.reports.map((r: { present: boolean; mine: boolean }) => [r.present, r.mine]).sort(),
      [[false, true], [true, false]],
    );
    assert.ok(list.body.reports.every((r: object) => !('userId' in r))); // 다른 사람 ID는 내보내지 않음

    const since = await call('get', '/gear-reports', { token: me, query: { since: '2999-01-01T00:00:00Z' } });
    assert.deepEqual(since.body.reports, []);
    assert.equal(since.body.full, false);
    assert.equal((await call('get', '/gear-reports', { token: me, query: { since: 'yesterday' } })).body.code, 'invalid-argument');

    assert.deepEqual((await call('delete', '/gear-reports/mine', { token: me })).body, { deleted: 1 });
    assert.equal((await call('get', '/gear-reports', { token: me })).body.reports.length, 1);

    // 만료된 토큰
    (deps as unknown as { tick: (ms: number) => void }).tick((tokenDays + 1) * 86400_000);
    assert.equal((await call('get', '/gear-reports', { token: me })).status, 401);
  } finally {
    await db.close();
  }
});

test('지워진 사용자의 토큰은 401', async () => {
  const { db, call } = await setup();
  try {
    const r = (await call('post', '/auth/anonymous', { body: { deviceId: 'device-gone-0000000' } })).body;
    await db.sql.query('DELETE FROM users WHERE id = $1', [r.userId]);
    assert.equal((await call('get', '/catalog', { token: r.token })).body.code, 'unknown-user');
  } finally {
    await db.close();
  }
});

test('기준 데이터 — 버전이 같으면 changed:false, 새로우면 전체', async () => {
  const { db, call } = await setup();
  try {
    const token = (await call('post', '/auth/anonymous', { body: { deviceId: 'device-cat-0000000' } })).body.token;
    const full = await call('get', '/catalog', { token, query: { version: '2' } });
    assert.equal(full.body.version, 3);
    assert.equal(full.body.changed, true);
    assert.deepEqual(full.body.gyms[0], { id: 'steelfit-gangnam', name: '스틸핏 강남점', lat: 37.4997, lng: 127.03, area: 150, rating: 4.8, hours: '06:00–24:00', perk: 'PT 가능', chain: '스틸핏' });
    assert.equal(full.body.gear[0].nameKo, '프론트 풀다운');
    assert.deepEqual(full.body.exercises[0].needs, ['랫풀다운']);
    assert.deepEqual(full.body.gymGear, { 'steelfit-gangnam': ['hs-pl-pulldown'] });
    assert.deepEqual((await call('get', '/catalog', { token, query: { version: '3' } })).body, { version: 3, changed: false });
    assert.equal((await call('get', '/catalog', { token })).body.changed, true);
    assert.equal((await call('get', '/catalog')).status, 401);
  } finally {
    await db.close();
  }
});

test('앱 설정 — 설정값과 지금 보이는 공지만 (토큰 없이)', async () => {
  const { db, call } = await setup();
  try {
    await db.sql.exec(`
      INSERT INTO app_config (key, value) VALUES ('minAppVersion', '"2.15.0"'), ('features', '{"ncpReports": false}');
      INSERT INTO notices (title, body, starts_at, ends_at) VALUES
        ('지금 공지', '보여요', '2026-12-01T00:00:00Z', NULL),
        ('지난 공지', '안 보여요', '2026-11-01T00:00:00Z', '2026-11-30T00:00:00Z'),
        ('예정 공지', '안 보여요', '2026-12-31T00:00:00Z', NULL);
    `);
    const r = await call('get', '/app-config');
    assert.equal(r.status, 200);
    assert.deepEqual(r.body.config, { ai: defaultAiSettings, features: { ncpReports: false }, minAppVersion: '2.15.0' }); // ai: 004_ai.sql의 처음 값
    assert.deepEqual(r.body.notices.map((n: { title: string }) => n.title), ['지금 공지']);
  } finally {
    await db.close();
  }
});

test('없는 주소 404 · 다른 메서드 405', async () => {
  const { db, call } = await setup();
  try {
    assert.equal((await call('get', '/nope')).status, 404);
    assert.equal((await call('post', '/catalog')).status, 405);
    assert.equal((await call('put', '/gear-reports/mine')).status, 405);
  } finally {
    await db.close();
  }
});

test('api 액션 — 설정 없음 500 · DB 오류 503 · 없는 주소는 DB 연결 없이 · 원문 없음', async () => {
  const params = { DB_HOST: 'db.internal', DB_NAME: 'gymvia', DB_USER: 'gymvia_app', DB_PASSWORD: 's3cret', JWT_SECRET: secret };
  const never = async () => assert.fail('DB에 연결하면 안 됨');
  const notFound = await runApi({ ...params, __ow_method: 'get', __ow_path: '/nope', __ow_headers: { 'X-Test': 'v' }, gym: 'g1' }, never);
  assert.equal(notFound.statusCode, 404);
  // 받은 모양(경로·칸 이름)만 — 값과 비밀값 이름은 없음
  assert.deepEqual(JSON.parse(notFound.body).received, { router: 3, method: 'get', path: '/nope', params: ['__ow_headers', '__ow_method', '__ow_path', 'gym'], headers: ['x-test'] });
  assert.ok(!notFound.body.includes('JWT_SECRET') && !notFound.body.includes('DB_HOST') && !notFound.body.includes('g1'));
  assert.equal((await runApi({ ...params, __ow_method: 'options', __ow_path: '/catalog' }, never)).statusCode, 200);

  const short = await runApi({ ...params, JWT_SECRET: 'short', __ow_method: 'get', __ow_path: '/app-config' }, never);
  assert.equal(short.statusCode, 500);
  assert.equal(JSON.parse(short.body).code, 'not-configured');

  const down = await runApi({ ...params, __ow_method: 'get', __ow_path: '/app-config' }, async () => {
    throw Object.assign(new Error('password authentication failed for user "gymvia_app" at db.internal'), { code: '28P01' });
  });
  assert.equal(down.statusCode, 503);
  for (const r of [notFound, short, down]) for (const s of ['s3cret', 'gymvia_app', 'db.internal', secret]) assert.ok(!r.body.includes(s), s);
});
