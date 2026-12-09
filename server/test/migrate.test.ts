import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { checksum, migrate, MigrationError, prepare } from '../src/migrate.ts';
import { runMigrate } from '../src/migrate-action.ts';
import { migrationFiles } from '../src/migrations.gen.ts';
import { generatedPath, readMigrationFiles, renderMigrations } from '../scripts/gen-migrations.ts';
import { freshDb, pgCodeOf } from './support/db.ts';

test('src/migrations.gen.ts가 db/migrations/*.sql과 같다 (다르면 npm run gen)', () => {
  const onDisk = readFileSync(generatedPath, 'utf8').replace(/\r\n/g, '\n');
  assert.equal(onDisk, renderMigrations(readMigrationFiles()));
});

test('파일 이름 규칙 · 번호 중복 · 순서', () => {
  const kind = (f: () => unknown) => {
    try {
      f();
    } catch (e) {
      return e instanceof MigrationError ? e.kind : 'other';
    }
    return 'ok';
  };
  assert.equal(kind(() => prepare([{ name: 'init', sql: '' }])), 'bad-name');
  assert.equal(kind(() => prepare([{ name: '001_Init', sql: '' }])), 'bad-name');
  assert.equal(kind(() => prepare([{ name: '000_zero', sql: '' }])), 'duplicate');
  assert.equal(kind(() => prepare([{ name: '001_a', sql: '' }, { name: '001_b', sql: '' }])), 'duplicate');
  const ok = prepare([{ name: '002_b', sql: 'b' }, { name: '001_a', sql: 'a' }]);
  assert.deepEqual(ok.map((m) => m.version), [1, 2]);
  assert.equal(checksum('x\r\ny'), checksum('x\ny')); // 줄바꿈(Windows·Linux)이 달라도 같은 파일
});

test('빈 DB에 모두 적용 → 다시 실행하면 아무것도 안 함', async () => {
  const db = await freshDb();
  try {
    const first = await migrate(db.sql, migrationFiles);
    assert.deepEqual(first.applied, migrationFiles.map((f) => f.name));
    assert.equal(first.version, migrationFiles.length);
    const again = await migrate(db.sql, migrationFiles);
    assert.deepEqual(again.applied, []);
    assert.deepEqual(again.ahead, []);
    const { rows } = await db.sql.query<{ n: number }>('SELECT count(*)::int AS n FROM schema_version');
    assert.equal(rows[0].n, migrationFiles.length);
  } finally {
    await db.close();
  }
});

test('적용한 파일을 고치면 멈춘다 (changed) · 새 번호 파일만 추가 적용', async () => {
  const db = await freshDb();
  try {
    const base = [{ name: '001_a', sql: 'CREATE TABLE a (x int);' }];
    await migrate(db.sql, base);
    await assert.rejects(migrate(db.sql, [{ name: '001_a', sql: 'CREATE TABLE a (x bigint);' }]), (e: unknown) => e instanceof MigrationError && e.kind === 'changed');
    const next = await migrate(db.sql, [...base, { name: '002_b', sql: 'CREATE TABLE b (y int);' }]);
    assert.deepEqual(next.applied, ['002_b']);
    // 옛 코드(001만 아는)로 실행하면 DB가 앞서 있음을 알려 준다
    assert.deepEqual((await migrate(db.sql, base)).ahead, [2]);
  } finally {
    await db.close();
  }
});

test('파일 중간에 실패하면 그 파일 전체가 취소되고 기록도 없다', async () => {
  const db = await freshDb();
  try {
    const files = [
      { name: '001_ok', sql: 'CREATE TABLE ok (x int);' },
      { name: '002_bad', sql: 'CREATE TABLE half (x int);\nCREATE TABLE broken (x nosuchtype);' },
    ];
    await assert.rejects(migrate(db.sql, files), (e: unknown) => e instanceof MigrationError && e.kind === 'failed' && e.migration === '002_bad');
    const { rows } = await db.sql.query<{ version: number }>('SELECT version FROM schema_version');
    assert.deepEqual(rows.map((r) => Number(r.version)), [1]);
    assert.equal(await pgCodeOf(db.sql.query('SELECT * FROM half')), '42P01'); // 표가 없음
  } finally {
    await db.close();
  }
});

test('001_init 표 규칙 — 제보 한 줄·연결 삭제·기준 데이터 검사', async () => {
  const db = await freshDb();
  const q = db.sql.query.bind(db.sql);
  try {
    await migrate(db.sql, migrationFiles);
    const { rows: users } = await q<{ id: string; kind: string }>("INSERT INTO users (device_hash) VALUES ('h1') RETURNING id, kind");
    const uid = users[0].id;
    assert.match(uid, /^[0-9a-f-]{36}$/);
    assert.equal(users[0].kind, 'anonymous');
    assert.equal(await pgCodeOf(q("INSERT INTO users (device_hash) VALUES ('h1')")), '23505'); // 같은 기기 두 번

    await q("INSERT INTO gear_catalog VALUES ('hs-pl-pulldown', 'Hammer Strength', 'Plate-Loaded', '프론트 풀다운', 'Front Pulldown', '랫풀다운', '플레이트 로디드', '광배근')");
    await q("INSERT INTO gyms (id, name, lat, lng, area, rating, hours, perk, chain) VALUES ('steelfit-gangnam', '스틸핏 강남점', 37.4997, 127.03, 150, 4.8, '06:00–24:00', 'PT 가능', '스틸핏')");
    await q("INSERT INTO gym_gear (gym_id, gear_id) VALUES ('steelfit-gangnam', 'hs-pl-pulldown')");
    assert.equal(await pgCodeOf(q("INSERT INTO gyms (id, name, lat, lng) VALUES ('Bad ID', 'x', 0, 0)")), '23514'); // ID 규칙
    assert.equal(await pgCodeOf(q("INSERT INTO gyms (id, name, lat, lng) VALUES ('far', 'y', 91, 0)")), '23514'); // 위도 범위
    assert.equal(await pgCodeOf(q("INSERT INTO exercises VALUES ('none', '없음', '기타', '{}')")), '23514'); // 필요 기구 없음

    // 제보: 같은 (사용자·헬스장·기구)는 한 줄 — 다시 보내면 바뀜
    const upsert = `INSERT INTO gear_reports (user_id, gym_id, gear_id, present) VALUES ($1, 'steelfit-gangnam', 'hs-pl-pulldown', $2)
                    ON CONFLICT (user_id, gym_id, gear_id) DO UPDATE SET present = EXCLUDED.present, at = now()`;
    await q(upsert, [uid, true]);
    await q(upsert, [uid, false]);
    const { rows: reports } = await q<{ present: boolean }>('SELECT present FROM gear_reports');
    assert.deepEqual(reports.map((r) => r.present), [false]);
    assert.equal(await pgCodeOf(q("INSERT INTO gear_reports (user_id, gym_id, gear_id, present) VALUES ($1, 'nowhere', 'hs-pl-pulldown', true)", [uid])), '23503'); // 없는 헬스장

    // 사용자를 지우면 제보도 지워진다 (N5 탈퇴)
    await q('DELETE FROM users WHERE id = $1', [uid]);
    const { rows: left } = await q<{ n: number }>('SELECT count(*)::int AS n FROM gear_reports');
    assert.equal(left[0].n, 0);

    // 기준 데이터 버전은 한 줄
    assert.equal(await pgCodeOf(q('INSERT INTO catalog_meta DEFAULT VALUES')), '23505');
    const { rows: meta } = await q<{ version: number }>('SELECT version FROM catalog_meta');
    assert.deepEqual(meta.map((r) => r.version), [0]);

    // 관리자: 이메일은 소문자, 권한은 정해진 셋
    assert.equal(await pgCodeOf(q("INSERT INTO admins (email, password_hash, role) VALUES ('Boss@x.kr', 'h', 'full')")), '23514');
    assert.equal(await pgCodeOf(q("INSERT INTO admins (email, password_hash, role) VALUES ('boss@x.kr', 'h', 'owner')")), '23514');
    const { rows: admins } = await q<{ id: string }>("INSERT INTO admins (email, password_hash, role) VALUES ('boss@x.kr', 'h', 'full') RETURNING id");
    await q("INSERT INTO audit_logs (admin_id, action, target) VALUES ($1, 'gym.update', 'steelfit-gangnam')", [admins[0].id]);
    await q('DELETE FROM admins');
    const { rows: logs } = await q<{ admin_id: string | null }>('SELECT admin_id FROM audit_logs');
    assert.deepEqual(logs, [{ admin_id: null }]); // 관리자를 지워도 감사 기록은 남는다
  } finally {
    await db.close();
  }
});

test('migrate 액션 — 설정 없음 · DB 오류 · 파일 오류를 원문 없이 알려 준다', async () => {
  const params = { DB_HOST: 'db.internal', DB_NAME: 'gymvia', DB_USER: 'gymvia_app', DB_PASSWORD: 's3cret' };
  assert.deepEqual(await runMigrate({}), { ok: false, error: 'not-configured', missing: ['DB_HOST', 'DB_NAME', 'DB_USER', 'DB_PASSWORD'] });

  const pwErr = Object.assign(new Error('password authentication failed for user "gymvia_app"'), { code: '28P01' });
  const r1 = await runMigrate(params, async () => {
    throw pwErr;
  });
  assert.deepEqual(r1, { ok: false, error: 'password' });

  const r2 = await runMigrate(params, async () => {
    throw new MigrationError('failed', '002_bad', '42704');
  });
  assert.deepEqual(r2, { ok: false, error: 'failed', migration: '002_bad', code: '42704' });

  const r3 = await runMigrate(params, async (config, files) => {
    assert.equal(config.host, 'db.internal');
    return { applied: files.map((f) => f.name), version: files.length, ahead: [] };
  });
  assert.equal(r3.ok, true);
  for (const r of [r1, r2, r3]) for (const secret of ['s3cret', 'gymvia_app', 'db.internal']) assert.ok(!JSON.stringify(r).includes(secret), secret);
});
