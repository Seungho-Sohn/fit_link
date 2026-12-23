import { test } from 'node:test';
import assert from 'node:assert/strict';
import { handleAdmin, type AdminDeps } from '../src/admin-api.ts';
import { handle, type Deps } from '../src/app-api.ts';
import { issue } from '../src/app-auth.ts';
import type { Req } from '../src/http.ts';
import { signJwt } from '../src/jwt.ts';
import { migrate } from '../src/migrate.ts';
import { migrationFiles } from '../src/migrations.gen.ts';
import { generateKeyPairSync } from 'node:crypto';
import { resetFcmCache, type FcmEnv } from '../src/fcm.ts';
import { pushOnce, readFcmEnv, runPush } from '../src/push-action.ts';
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
  return { db, call, admin, user, tick, now: () => clock };
}


/** 운영자 신청 → 승인까지 */
async function operatorOf(s: Awaited<ReturnType<typeof setup>>, gym = 'gym1') {
  const op = await s.user('member');
  await s.call('post', '/operator/apply', op.token, { gym, businessNo: BIZ, contact: '김대표 010-1234-5678' });
  const items = (await s.admin('get', '/admin/operators', 'ops')).body.items as { id: string; gym: string }[];
  await s.admin('put', `/admin/operators/${items.find((x) => x.gym === gym)!.id}`, 'ops', { status: 'approved' });
  return op;
}

const slot = (h: number, d = 23) => `2026-12-${d}T${String(h).padStart(2, '0')}:00:00.000Z`;
const TOKEN = (n: number) => `fcm-token-${String(n).padStart(20, '0')}`;

test('알림: PT·운영자·댓글 이벤트가 알림함에 쌓이고 읽음 처리', async (t) => {
  const s = await setup();
  t.after(() => s.db.close()); // CI의 PostgreSQL 연결을 닫아야 테스트가 끝남
  const op = await operatorOf(s); // 승인 → 신청자에게 알림
  const inboxOp = (await s.call('get', '/notifications', op.token)).body;
  assert.equal(inboxOp.unread, 1);
  assert.equal(inboxOp.items[0].kind, 'operator.approved');
  assert.match(inboxOp.items[0].body, /스틸핏 강남점/);

  const tr = (await s.call('post', '/operator/gyms/gym1/trainers', op.token, { name: '박지훈', specialties: ['근비대'], price: 60000 })).body.trainer;
  const m = await s.user('member');
  const r = (await s.call('post', '/pt/requests', m.token, { trainer: tr.id, slots: [slot(9)], phone: '010-9876-5432', note: '비밀 메모' })).body.request;
  let n = (await s.call('get', '/notifications', op.token)).body.items[0];
  assert.equal(n.kind, 'pt.request');
  assert.equal(n.target, 'pt.gym:gym1');
  assert.doesNotMatch(JSON.stringify(n), /9876|비밀/); // 전화번호·메모는 알림에 넣지 않음

  await s.call('put', `/operator/pt-requests/${r.id}`, op.token, { status: 'accepted', slot: slot(9) });
  n = (await s.call('get', '/notifications', m.token)).body.items[0];
  assert.equal(n.kind, 'pt.accepted');
  assert.match(n.body, /박지훈 트레이너 · 12월 23일\(수\) 18:00/); // 09:00Z = 한국 18:00
  await s.call('delete', `/pt/requests/${r.id}`, m.token);
  assert.equal((await s.call('get', '/notifications', op.token)).body.items[0].kind, 'pt.canceled');

  // 댓글: 남이 달면 글쓴이에게, 내가 달면 없음
  await s.db.sql.query("UPDATE users SET nickname = '글쓴이' WHERE id = $1", [m.id]);
  await s.db.sql.query("UPDATE users SET nickname = '댓글러' WHERE id = $1", [op.id]);
  const post = (await s.call('post', '/community/posts', m.token, { tag: '운동 인증', text: '오늘 하체' })).body.post;
  await s.call('post', `/community/posts/${post.id}/comments`, m.token, { text: '내 댓글' });
  await s.call('post', `/community/posts/${post.id}/comments`, op.token, { text: '멋져요\n화이팅' });
  const mine = (await s.call('get', '/notifications', m.token)).body;
  assert.equal(mine.items[0].kind, 'community.comment');
  assert.equal(mine.items[0].body, '댓글러님이 댓글을 남겼어요');
  assert.doesNotMatch(JSON.stringify(mine.items), /멋져요/); // 댓글 내용은 알림에 넣지 않음
  assert.equal(mine.items[0].target, `comm:${post.id}`);
  assert.equal(mine.items.filter((x: { kind: string }) => x.kind === 'community.comment').length, 1);
  // 관리자가 숨기면 글쓴이에게
  await s.admin('put', `/admin/community/post/${post.id}`, 'ops', { hidden: true, reason: '광고' });
  assert.equal((await s.call('get', '/notifications', m.token)).body.items[0].kind, 'community.hidden');

  // 읽음
  const before = (await s.call('get', '/notifications', m.token)).body;
  assert.equal(before.unread, 3);
  await s.call('put', '/notifications/read', m.token, { ids: [before.items[0].id] });
  assert.equal((await s.call('get', '/notifications', m.token)).body.unread, 2);
  await s.call('put', '/notifications/read', m.token, {});
  const after = (await s.call('get', '/notifications', m.token)).body;
  assert.equal(after.unread, 0);
  assert.ok(after.items.every((x: { read: boolean }) => x.read));
  assert.equal((await s.call('put', '/notifications/read', m.token, { ids: ['x'] })).status, 400);
  // 남의 알림은 안 보임
  assert.ok((await s.call('get', '/notifications', op.token)).body.items.every((x: { kind: string }) => x.kind !== 'pt.accepted'));
  // 익명은 회원 전용
  const anon = await s.user('anonymous');
  assert.equal((await s.call('get', '/notifications', anon.token)).body.code, 'member-only');
});

test('푸시 토큰: 등록·옮기기·지우기, 탈퇴하면 사라짐', async (t) => {
  const s = await setup();
  t.after(() => s.db.close()); // CI의 PostgreSQL 연결을 닫아야 테스트가 끝남
  const a = await s.user('member'), b = await s.user('member');
  assert.equal((await s.call('put', '/push/token', a.token, { token: 'short' })).status, 400);
  assert.equal((await s.call('put', '/push/token', a.token, { token: TOKEN(1), platform: 'pc' })).status, 400);
  await s.call('put', '/push/token', a.token, { token: TOKEN(1) });
  const owner = async () => (await s.db.sql.query<{ user_id: string }>('SELECT user_id FROM push_tokens WHERE token = $1', [TOKEN(1)])).rows[0]?.user_id;
  assert.equal(await owner(), a.id);
  await s.call('put', '/push/token', b.token, { token: TOKEN(1) }); // 같은 기기에 다른 회원
  assert.equal(await owner(), b.id);
  await s.call('put', '/push/token', a.token, { token: TOKEN(1), remove: true }); // 남의 토큰은 못 지움
  assert.equal(await owner(), b.id);
  await s.call('put', '/push/token', b.token, { token: TOKEN(1), remove: true });
  assert.equal(await owner(), undefined);
  await s.call('put', '/push/token', a.token, { token: TOKEN(2) });
  await s.call('delete', '/me', a.token);
  assert.equal((await s.db.sql.query('SELECT 1 FROM push_tokens')).rows.length, 0);
});

/** 가짜 구글 — 토큰 받기·보내기 기록 */
function fakeGoogle(answer: (token: string) => { status: number; body?: object }) {
  const sent: { token: string; title: string; data: Record<string, string> }[] = [];
  let tokenCalls = 0;
  const fetcher = (async (url: string, init: RequestInit) => {
    if (url.includes('/token')) {
      tokenCalls++;
      assert.match(String(init.body), /grant_type=urn%3Aietf%3Aparams%3Aoauth%3Agrant-type%3Ajwt-bearer&assertion=/);
      return new Response(JSON.stringify({ access_token: 'at-1', expires_in: 3600 }), { status: 200 });
    }
    assert.match(url, /\/v1\/projects\/gymvia-test\/messages:send$/);
    assert.equal((init.headers as Record<string, string>).Authorization, 'Bearer at-1');
    const m = JSON.parse(String(init.body)).message;
    sent.push({ token: m.token, title: m.notification.title, data: m.data });
    const a = answer(m.token);
    return new Response(JSON.stringify(a.body ?? { name: 'projects/x/messages/1' }), { status: a.status });
  }) as unknown as typeof fetch;
  return { fetcher, sent, tokenCalls: () => tokenCalls };
}

const { privateKey } = generateKeyPairSync('rsa', { modulusLength: 2048 });
const account = JSON.stringify({ type: 'service_account', project_id: 'gymvia-test', client_email: 'push@gymvia-test.iam.gserviceaccount.com', private_key: privateKey.export({ type: 'pkcs8', format: 'pem' }) });

test('push 액션: 대기 알림을 기기마다 보내고, 지워진 토큰 정리 · 재시도 · 만료', async (t) => {
  resetFcmCache();
  const s = await setup();
  t.after(() => s.db.close()); // CI의 PostgreSQL 연결을 닫아야 테스트가 끝남
  assert.equal(readFcmEnv({}), undefined);
  assert.equal(readFcmEnv({ FCM_SERVICE_ACCOUNT: '{"x":1}' }), undefined);
  assert.equal(readFcmEnv({ FCM_SERVICE_ACCOUNT: Buffer.from(account).toString('base64') })?.account.projectId, 'gymvia-test');
  const nc = await runPush({ DB_HOST: 'h', DB_PORT: 'ncpkms:abc', FCM_SEND_URL: 'u' });
  assert.equal(nc.error, 'not-configured (빠짐: DB_NAME,DB_USER,DB_PASSWORD,DB_PORT / 받음: DB_HOST,DB_PORT,FCM_SEND_URL)');
  assert.deepEqual(nc.missing, ['DB_NAME', 'DB_USER', 'DB_PASSWORD', 'DB_PORT']);
  assert.deepEqual(nc.received, ['DB_HOST', 'DB_PORT', 'FCM_SEND_URL']);
  assert.doesNotMatch(JSON.stringify(nc), /ncpkms|"h"/); // 값은 넣지 않음
  const nf = await runPush({ DB_HOST: 'h', DB_NAME: 'n', DB_USER: 'u', DB_PASSWORD: 'p', FCM_SERVICE_ACCOUNT: 'ncpkms:x' });
  assert.match(nf.error!, /^fcm-not-configured \(빠짐: FCM_SERVICE_ACCOUNT/);

  const a = await s.user('member'), b = await s.user('member'), c = await s.user('member');
  await s.call('put', '/push/token', a.token, { token: TOKEN(1) });
  await s.call('put', '/push/token', a.token, { token: TOKEN(2) }); // 기기 두 대 — 하나는 지워진 토큰
  await s.call('put', '/push/token', b.token, { token: TOKEN(3) }); // 구글이 잠시 오류
  const add = async (who: string, title: string) =>
    s.db.sql.query("INSERT INTO notifications (user_id, kind, title, created_at) VALUES ($1, 'test', $2, $3)", [who, title, s.now().toISOString()]);
  await add(a.id, '에이');
  await add(b.id, '비');
  await add(c.id, '씨'); // 토큰 없음
  const g = fakeGoogle((t) => (t === TOKEN(2) ? { status: 404, body: { error: { status: 'NOT_FOUND', details: [{ errorCode: 'UNREGISTERED' }] } } } : t === TOKEN(3) ? { status: 503 } : { status: 200 }));
  const env = readFcmEnv({ FCM_SERVICE_ACCOUNT: account }, g.fetcher) as FcmEnv;
  let r = await pushOnce(s.db.sql, env, s.now);
  assert.deepEqual({ sent: r.sent, none: r.none, retry: r.retry, removed: r.removedTokens, ok: r.ok }, { sent: 1, none: 1, retry: 1, removed: 1, ok: true });
  assert.equal(g.tokenCalls(), 1); // 액세스 토큰은 한 번만
  assert.deepEqual(g.sent.find((x) => x.token === TOKEN(1))?.data.kind, 'test');
  assert.deepEqual((await s.db.sql.query<{ token: string }>('SELECT token FROM push_tokens ORDER BY token')).rows.map((x) => x.token), [TOKEN(1), TOKEN(3)]);
  const state = async () => Object.fromEntries((await s.db.sql.query<{ title: string; push_state: string }>('SELECT title, push_state FROM notifications')).rows.map((x) => [x.title, x.push_state]));
  assert.deepEqual(await state(), { 에이: 'sent', 비: 'pending', 씨: 'none' });
  const d = (await s.admin('get', '/admin/dashboard', 'view')).body;
  assert.deepEqual([d.pushMembers, d.pushSent1d, d.pushFailed1d, d.pushPending], [2, 1, 0, 1]);

  // 2분 안에는 다시 안 보냄, 지나면 다시 — 3번째 실패에서 failed
  r = await pushOnce(s.db.sql, env, s.now);
  assert.equal(r.retry + r.sent + r.failed, 0);
  s.tick(3 * 60_000);
  await pushOnce(s.db.sql, env, s.now);
  s.tick(3 * 60_000);
  r = await pushOnce(s.db.sql, env, s.now);
  assert.equal(r.failed, 1);
  assert.equal((await state())['비'], 'failed');

  // 하루 지난 대기 알림은 보내지 않음
  await add(a.id, '늦음');
  s.tick(25 * 3600_000);
  r = await pushOnce(s.db.sql, env, s.now);
  assert.equal(r.expired, 1);
  assert.equal((await state())['늦음'], 'expired');

  // 설정 문제(403)면 멈추고 알림은 다음에
  await add(a.id, '권한');
  const bad = fakeGoogle(() => ({ status: 403, body: { error: { status: 'PERMISSION_DENIED' } } }));
  resetFcmCache();
  r = await pushOnce(s.db.sql, readFcmEnv({ FCM_SERVICE_ACCOUNT: account }, bad.fetcher) as FcmEnv, s.now);
  assert.equal(r.ok, false);
  assert.equal(r.error, 'send-403-PERMISSION_DENIED');
  assert.equal((await state())['권한'], 'pending');
});
