import { test } from 'node:test';
import assert from 'node:assert/strict';
import { health } from '../src/health.ts';
import { readDbConfig } from '../src/db.ts';

const params = { DB_HOST: 'db.internal', DB_NAME: 'gymvia', DB_USER: 'gymvia_app', DB_PASSWORD: 's3cret' };

test('접속 정보가 빠지면 빠진 이름만 알려 준다', () => {
  assert.deepEqual(readDbConfig({}).missing, ['DB_HOST', 'DB_NAME', 'DB_USER', 'DB_PASSWORD']);
  assert.deepEqual(readDbConfig({ ...params, DB_PORT: 'x' }).missing, ['DB_PORT']);
  assert.equal(readDbConfig(params).config?.port, 5432);
  assert.equal(readDbConfig({ ...params, DB_PORT: '6432' }).config?.port, 6432);
});

test('DB가 응답하면 200 {db: ok}', async () => {
  let seen = '';
  const r = await health(params, async (c) => {
    seen = c.host;
  });
  assert.equal(r.statusCode, 200);
  assert.equal(JSON.parse(r.body).db, 'ok');
  assert.equal(seen, 'db.internal');
  assert.equal(r.headers['Cache-Control'], 'no-store');
});

test('DB 오류는 503, 응답에 접속 정보·오류 원문이 없다', async () => {
  const r = await health(params, async () => {
    throw new Error('password authentication failed for user "gymvia_app" at db.internal');
  });
  assert.equal(r.statusCode, 503);
  assert.deepEqual(JSON.parse(r.body), { db: 'error', reason: 'other' });
  for (const secret of ['s3cret', 'gymvia_app', 'db.internal', 'password']) assert.ok(!r.body.includes(secret), secret);
});

test('오류 종류(reason)로 원인을 구분한다 — 원문은 넣지 않음', async () => {
  const err = (code: string, message = 'x') => Object.assign(new Error(message), { code });
  const cases: [Error, string][] = [
    [err('28P01', 'password authentication failed for user "gymvia_app"'), 'password'],
    [err('28000', 'no pg_hba.conf entry for host "10.10.2.5", user "gymvia_app", database "gymvia", no encryption'), 'access'],
    [err('28000', 'no pg_hba.conf entry for host "10.10.2.5", SSL off'), 'ssl'],
    [err('3D000', 'database "gymvia" does not exist'), 'no-database'],
    [err('ETIMEDOUT'), 'timeout'],
    [new Error('Connection terminated due to connection timeout'), 'timeout'],
    [err('ECONNREFUSED'), 'refused'],
    [err('ENOTFOUND', 'getaddrinfo ENOTFOUND db.internal'), 'dns'],
  ];
  for (const [e, reason] of cases) {
    const r = await health(params, async () => {
      throw e;
    });
    assert.deepEqual(JSON.parse(r.body), { db: 'error', reason }, e.message);
    for (const secret of ['s3cret', 'gymvia_app', 'db.internal', '10.10.2.5']) assert.ok(!r.body.includes(secret), secret);
  }
});

test('설정이 없으면 500 not-configured', async () => {
  const r = await health({}, async () => assert.fail('호출되면 안 됨'));
  assert.equal(r.statusCode, 500);
  assert.equal(JSON.parse(r.body).db, 'not-configured');
});
