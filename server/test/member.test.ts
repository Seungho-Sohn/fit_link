import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createSign, generateKeyPairSync, type JsonWebKey } from 'node:crypto';
import { handleAdmin, type AdminDeps } from '../src/admin-api.ts';
import { handle, type Deps } from '../src/app-api.ts';
import type { Req } from '../src/http.ts';
import { signJwt } from '../src/jwt.ts';
import { kakaoIssuer, kakaoSettingsError, verifyKakaoIdToken, type KakaoSettings } from '../src/kakao.ts';
import { migrate } from '../src/migrate.ts';
import { migrationFiles } from '../src/migrations.gen.ts';
import { freshDb } from './support/db.ts';

const secret = 'test-secret-0123456789-abcdefghijklmnop';
const adminSecret = 'admin-secret-0123456789-abcdefghijklmn';
const appKey = '0123456789abcdef0123456789abcdef';
const t0 = new Date('2026-12-12T03:00:00Z');
const nowSec = Math.floor(t0.getTime() / 1000);

// 가짜 카카오 공개키·비밀키 (실제 카카오 키 없이 시험)
const kakaoKey = generateKeyPairSync('rsa', { modulusLength: 2048 });
const otherKey = generateKeyPairSync('rsa', { modulusLength: 2048 });
const jwk = (k: typeof kakaoKey, kid: string): JsonWebKey => ({ ...k.publicKey.export({ format: 'jwk' }), kid, alg: 'RS256', use: 'sig' });
const settings: KakaoSettings = { appKeys: [appKey], jwks: { keys: [jwk(kakaoKey, 'kid-1')] } };

function idToken(claims: Record<string, unknown> = {}, { kid = 'kid-1', key = kakaoKey } = {}): string {
  const b = (o: object) => Buffer.from(JSON.stringify(o)).toString('base64url');
  const body = `${b({ alg: 'RS256', typ: 'JWT', kid })}.${b({ iss: kakaoIssuer, aud: appKey, sub: '1234567890', iat: nowSec - 10, exp: nowSec + 3600, ...claims })}`;
  return `${body}.${createSign('RSA-SHA256').update(body).sign(key.privateKey).toString('base64url')}`;
}

test('카카오 ID 토큰 검증 — 서명·발급자·앱 키·만료·모르는 공개키', () => {
  assert.deepEqual(verifyKakaoIdToken(idToken({ nonce: 'n-1' }), settings, nowSec), { ok: true, subject: '1234567890', nonce: 'n-1' });
  assert.equal(verifyKakaoIdToken(idToken({}, { key: otherKey }), settings, nowSec).ok, false); // 다른 키로 서명
  assert.deepEqual(verifyKakaoIdToken(idToken({}, { kid: 'kid-new' }), settings, nowSec), { ok: false, reason: 'unknown-key', kid: 'kid-new' });
  for (const bad of [{ iss: 'https://evil.example' }, { aud: 'ffffffffffffffffffffffffffffffff' }, { exp: nowSec - 3600 }, { iat: nowSec + 3600 }, { sub: 'abc' }]) {
    assert.deepEqual(verifyKakaoIdToken(idToken(bad), settings, nowSec), { ok: false, reason: 'claims' }, JSON.stringify(bad));
  }
  const [h, p, s] = idToken().split('.');
  const forged = Buffer.from(JSON.stringify({ iss: kakaoIssuer, aud: appKey, sub: '999', iat: nowSec, exp: nowSec + 60 })).toString('base64url');
  assert.equal(verifyKakaoIdToken(`${h}.${forged}.${s}`, settings, nowSec).ok, false); // 내용 바꿔치기
  assert.equal(verifyKakaoIdToken(`${Buffer.from('{"alg":"none","kid":"kid-1"}').toString('base64url')}.${p}.`, settings, nowSec).ok, false);
  assert.equal(verifyKakaoIdToken('x.y', settings, nowSec).ok, false);
  assert.equal(verifyKakaoIdToken(42, settings, nowSec).ok, false);
});

test('카카오 설정 검사', () => {
  assert.equal(kakaoSettingsError(settings), undefined);
  assert.match(kakaoSettingsError({ appKeys: ['NOT-A-KEY'], jwks: settings.jwks })!, /앱 키/);
  assert.match(kakaoSettingsError({ appKeys: [appKey], jwks: { keys: [] } })!, /공개키/);
  assert.match(kakaoSettingsError({ appKeys: [appKey], jwks: { keys: [{ kty: 'RSA', kid: 'k', n: 'AA', e: 'AQAB' }] } })!, /읽을 수 없어요|형식/);
  assert.ok(kakaoSettingsError(null));
});

async function setup() {
  const db = await freshDb();
  await migrate(db.sql, migrationFiles);
  await db.sql.exec(`
    INSERT INTO gear_catalog VALUES ('hs-pl-pulldown', 'Hammer Strength', 'Plate-Loaded', '프론트 풀다운', 'Front Pulldown', '랫풀다운', '플레이트 로디드', '광배근');
    INSERT INTO gyms (id, name, lat, lng) VALUES ('steelfit-gangnam', '스틸핏 강남점', 37.4997, 127.03);
    INSERT INTO admins (id, email, password_hash, role, password_changed_at) VALUES
      ('00000000-0000-4000-8000-000000000001', 'full@gymvia.kr', 'x', 'full', '2026-01-01'),
      ('00000000-0000-4000-8000-000000000002', 'view@gymvia.kr', 'x', 'view', '2026-01-01');
  `);
  let clock = t0;
  const deps: Deps = { sql: db.sql, secret, now: () => clock };
  const adeps: AdminDeps = { sql: db.sql, secret: adminSecret, now: () => clock };
  const req = (method: string, path: string, opts: { body?: object; token?: string; query?: Record<string, string> }): Req => ({
    method, path, query: opts.query ?? {}, headers: opts.token ? { authorization: `Bearer ${opts.token}` } : {}, body: (opts.body ?? {}) as Record<string, unknown>,
  });
  const call = async (method: string, path: string, opts: { body?: object; token?: string; query?: Record<string, string> } = {}) => {
    const r = await handle(req(method, path, opts), deps);
    return { status: r.statusCode, body: JSON.parse(r.body) };
  };
  const admin = async (method: string, path: string, who: 'full' | 'view', opts: { body?: object; query?: Record<string, string> } = {}) => {
    const s = Math.floor(clock.getTime() / 1000);
    const token = signJwt({ kind: 'admin', stage: 'session', sub: `00000000-0000-4000-8000-00000000000${who === 'full' ? 1 : 2}`, iat: s, exp: s + 3600 }, adminSecret);
    const r = await handleAdmin(req(method, path, { ...opts, token }), adeps);
    return { status: r.statusCode, body: JSON.parse(r.body) };
  };
  const anon = async (deviceId: string) => (await call('post', '/auth/anonymous', { body: { deviceId } })).body.token as string;
  const tick = (ms: number) => (clock = new Date(clock.getTime() + ms));
  return { db, call, admin, anon, tick };
}

test('로그인 설정 — full만 넣고 보기, 잘못된 값 거절, 감사 기록 · 설정 전에는 로그인 불가', async () => {
  const { db, call, admin } = await setup();
  try {
    assert.equal((await call('post', '/auth/kakao', { body: { idToken: idToken() } })).body.code, 'login-not-ready');
    assert.equal((await admin('put', '/admin/login-settings/kakao', 'view', { body: { value: settings } })).status, 403);
    assert.equal((await admin('put', '/admin/login-settings/kakao', 'full', { body: { value: { appKeys: ['x'], jwks: settings.jwks } } })).body.code, 'invalid-argument');
    assert.equal((await admin('put', '/admin/login-settings/kakao', 'full', { body: { value: settings } })).status, 200);
    const got = await admin('get', '/admin/login-settings', 'full');
    assert.deepEqual(got.body.kakao.appKeys, [appKey]);
    const { rows } = await db.sql.query<{ action: string }>("SELECT action FROM audit_logs WHERE action = 'login.kakao.set'");
    assert.equal(rows.length, 1);
  } finally {
    await db.close();
  }
});

test('카카오 로그인 — 익명에 연결(같은 ID·제보 유지), 새 기기 로그인은 같은 회원으로·제보 합치기, 로그아웃한 기기는 새 익명', async () => {
  const { db, call, admin, anon } = await setup();
  try {
    await admin('put', '/admin/login-settings/kakao', 'full', { body: { value: settings } });
    const a = await anon('device-phone-a-000000');
    const aId = (await call('get', '/me', { token: a })).body.userId;
    await call('put', '/gear-reports/steelfit-gangnam/hs-pl-pulldown', { token: a, body: { present: true } });

    assert.equal((await call('post', '/auth/kakao', { token: a, body: { idToken: idToken({}, { key: otherKey }) } })).body.code, 'invalid-login');
    assert.equal((await call('post', '/auth/kakao', { token: a, body: { idToken: idToken({ nonce: 'n1' }), nonce: 'n2' } })).body.code, 'invalid-login');
    const login = await call('post', '/auth/kakao', { token: a, body: { idToken: idToken({ nonce: 'n1' }), nonce: 'n1' } });
    assert.equal(login.status, 200, JSON.stringify(login.body));
    assert.equal(login.body.userId, aId); // 같은 사용자 ID
    assert.deepEqual(login.body.profile, { userId: aId, member: true, providers: ['kakao'], consent: { records: false, at: null, version: null }, records: 0, nickname: null, bannedUntil: null });
    const m = login.body.token;
    assert.equal((await call('get', '/gear-reports', { token: m })).body.reports[0].mine, true); // 제보 그대로

    // 새 기기: 익명으로 시작해 제보 → 같은 카카오로 로그인 → 같은 회원, 제보는 회원 쪽으로, 익명 사용자는 지워짐
    const b = await anon('device-phone-b-000000');
    const bId = (await call('get', '/me', { token: b })).body.userId;
    await call('put', '/gear-reports/steelfit-gangnam/hs-pl-pulldown', { token: b, body: { present: false } });
    const login2 = await call('post', '/auth/kakao', { token: b, body: { idToken: idToken() } });
    assert.equal(login2.body.userId, aId);
    const reps = (await call('get', '/gear-reports', { token: login2.body.token })).body.reports;
    assert.deepEqual(reps.map((r: { present: boolean; mine: boolean }) => [r.present, r.mine]), [[false, true]]); // 나중 것
    assert.equal((await call('get', '/me', { token: b })).body.code, 'unknown-user');
    assert.equal(bId === aId, false);

    // 로그아웃 후 같은 기기 ID로 익명 → 회원이 아닌 새 사용자
    const again = await anon('device-phone-a-000000');
    assert.notEqual((await call('get', '/me', { token: again })).body.userId, aId);

    // 다른 카카오 계정으로 로그인된 상태에서 또 로그인 → 거절
    assert.equal((await call('post', '/auth/kakao', { token: m, body: { idToken: idToken({ sub: '555' }) } })).body.code, 'already-member');
    // 토큰 없이 처음 보는 카카오 → 새 회원
    const fresh = await call('post', '/auth/kakao', { body: { idToken: idToken({ sub: '777' }) } });
    assert.equal(fresh.body.profile.member, true);
    assert.notEqual(fresh.body.userId, aId);

    // 모르는 공개키 → 503 + 관리자 대시보드 알림, 키를 다시 넣으면 알림 사라짐
    assert.equal((await call('post', '/auth/kakao', { body: { idToken: idToken({}, { kid: 'kid-new' }) } })).body.code, 'login-key-update');
    assert.equal((await admin('get', '/admin/dashboard', 'view')).body.kakaoKeyMiss.kid, 'kid-new');
    await admin('put', '/admin/login-settings/kakao', 'full', { body: { value: settings } });
    assert.equal((await admin('get', '/admin/dashboard', 'view')).body.kakaoKeyMiss, null);
    assert.equal((await admin('get', '/admin/dashboard', 'view')).body.members, 2);
  } finally {
    await db.close();
  }
});

test('토큰 새로 받기 · 동의 · 기록 동기화 · 철회하면 삭제 · 탈퇴', async () => {
  const { db, call, admin, anon, tick } = await setup();
  try {
    await admin('put', '/admin/login-settings/kakao', 'full', { body: { value: settings } });
    const a = await anon('device-phone-a-000000');
    const rec = [{ kind: 'workout', key: '2026-12-12', data: { bench: [{ kg: 60, reps: 8 }] } }];
    assert.equal((await call('put', '/me/records', { token: a, body: { records: rec } })).body.code, 'member-only');
    assert.equal((await call('put', '/me/consent', { token: a, body: { records: true, version: '2026-12' } })).body.code, 'member-only');

    let m = (await call('post', '/auth/kakao', { token: a, body: { idToken: idToken() } })).body.token;
    assert.equal((await call('put', '/me/records', { token: m, body: { records: rec } })).body.code, 'no-consent');
    assert.equal((await call('put', '/me/consent', { token: m, body: { records: true } })).body.code, 'invalid-argument');
    const c = await call('put', '/me/consent', { token: m, body: { records: true, version: '2026-12' } });
    assert.equal(c.body.consent.records, true);

    const put = await call('put', '/me/records', { token: m, body: { records: rec } });
    assert.equal(put.body.saved, 1);
    for (const bad of [[], [{ kind: 'Bad Kind', key: 'k', data: 1 }], [{ kind: 'water', key: '', data: 1 }], [{ kind: 'water', key: 'k' }], [{ kind: 'water', key: 'k', data: 'x'.repeat(70_000) }]]) {
      assert.equal((await call('put', '/me/records', { token: m, body: { records: bad } })).body.code, 'invalid-argument', JSON.stringify(bad).slice(0, 60));
    }
    const full = await call('get', '/me/records', { token: m });
    assert.deepEqual(full.body.records.map((r: { kind: string; data: unknown }) => [r.kind, r.data]), [['workout', rec[0].data]]);
    const since = full.body.serverTime;

    tick(60_000);
    await call('put', '/me/records', { token: m, body: { records: [{ kind: 'water', key: '2026-12-12', data: 5 }, { kind: 'workout', key: '2026-12-12', data: null }] } });
    const changed = await call('get', '/me/records', { token: m, query: { since } });
    assert.deepEqual(changed.body.records.map((r: { kind: string; data: unknown }) => [r.kind, r.data]).sort(), [['water', 5], ['workout', null]]); // 지운 것도 옴
    assert.equal((await call('get', '/me/records', { token: m })).body.records.length, 1); // 전체 받기는 지운 것 빼고
    assert.equal((await call('get', '/me', { token: m })).body.records, 1);

    tick(20 * 86400_000);
    m = (await call('post', '/auth/refresh', { token: m })).body.token; // 만료 전 새로 받기
    tick(20 * 86400_000);
    assert.equal((await call('get', '/me', { token: m })).status, 200);

    // 관리자: 회원 목록은 개수만 (기록 내용 없음)
    const list = (await admin('get', '/admin/members', 'view')).body.members;
    assert.equal(list.length, 1);
    assert.equal(list[0].records, 1);
    assert.equal(list[0].recordsConsent, true);
    assert.ok(!JSON.stringify(list).includes('1234567890')); // 카카오 회원번호는 내보내지 않음
    assert.equal((await admin('get', '/admin/members', 'view', { query: { q: 'a b' } })).body.code, 'invalid-argument');
    // 닉네임으로 찾기 (웹 탈퇴 요청) — 대소문자 무시, 정확히 같을 때만
    assert.equal((await call('put', '/me/nickname', { token: m, body: { nickname: 'SquatQueen' } })).status, 200);
    const found = (await admin('get', '/admin/members', 'view', { query: { q: 'squatqueen' } })).body.members;
    assert.deepEqual(found.map((x: { id: string; nickname: string }) => [x.id, x.nickname]), [[list[0].id, 'SquatQueen']]);
    assert.equal((await admin('get', '/admin/members', 'view', { query: { q: 'squat' } })).body.members.length, 0);

    const off = await call('put', '/me/consent', { token: m, body: { records: false } });
    assert.equal(off.body.deleted, 2);
    assert.equal(off.body.consent.records, false);
    assert.equal((await call('get', '/me/records', { token: m })).body.code, 'no-consent');

    assert.deepEqual((await call('delete', '/me', { token: m })).body, { deleted: true });
    assert.equal((await call('get', '/me', { token: m })).body.code, 'unknown-user');
    const { rows } = await db.sql.query<{ n: number }>('SELECT (SELECT count(*) FROM user_logins)::int + (SELECT count(*) FROM user_records)::int AS n');
    assert.equal(rows[0].n, 0);
  } finally {
    await db.close();
  }
});

test('관리자 탈퇴 처리 — full만, 사유 필수, 감사 기록', async () => {
  const { db, call, admin } = await setup();
  try {
    await admin('put', '/admin/login-settings/kakao', 'full', { body: { value: settings } });
    const id = (await call('post', '/auth/kakao', { body: { idToken: idToken() } })).body.userId;
    assert.equal((await admin('delete', `/admin/members/${id}`, 'view', { body: { reason: '본인 요청' } })).status, 403);
    assert.equal((await admin('delete', `/admin/members/${id}`, 'full')).body.code, 'invalid-argument');
    assert.equal((await admin('delete', `/admin/members/${id}`, 'full', { body: { reason: '본인 요청 (문의)' } })).status, 200);
    assert.equal((await admin('delete', `/admin/members/${id}`, 'full', { body: { reason: '본인 요청 (문의)' } })).status, 404);
    const { rows } = await db.sql.query<{ reason: string }>("SELECT reason FROM audit_logs WHERE action = 'member.delete'");
    assert.equal(rows[0].reason, '본인 요청 (문의)');
  } finally {
    await db.close();
  }
});
