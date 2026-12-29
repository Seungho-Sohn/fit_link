import { test } from 'node:test';
import assert from 'node:assert/strict';
import { handleAdmin, type AdminDeps } from '../src/admin-api.ts';
import { handle, type Deps } from '../src/app-api.ts';
import { issue } from '../src/app-auth.ts';
import { nicknameError, postsPerDay } from '../src/community-api.ts';
import type { Req } from '../src/http.ts';
import { signJwt } from '../src/jwt.ts';
import { migrate } from '../src/migrate.ts';
import { migrationFiles } from '../src/migrations.gen.ts';
import { freshDb } from './support/db.ts';

const secret = 'test-secret-0123456789-abcdefghijklmnop';
const adminSecret = 'admin-secret-0123456789-abcdefghijklmn';

async function setup() {
  const db = await freshDb();
  await migrate(db.sql, migrationFiles);
  await db.sql.exec(`
    INSERT INTO admins (id, email, password_hash, role, password_changed_at) VALUES
      ('00000000-0000-4000-8000-000000000001', 'ops@gymvia.kr', 'x', 'ops', '2026-01-01'),
      ('00000000-0000-4000-8000-000000000002', 'view@gymvia.kr', 'x', 'view', '2026-01-01');
  `);
  let clock = new Date('2026-12-20T03:00:00Z');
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
  /** 회원(닉네임 있으면 정해 둠) 또는 익명 사용자 토큰 */
  const user = async (kind: 'member' | 'anonymous', nickname?: string) => {
    const { rows } = await db.sql.query<{ id: string }>('INSERT INTO users (kind) VALUES ($1) RETURNING id', [kind]);
    const t = issue(rows[0].id, kind, deps).token;
    if (nickname) assert.equal((await call('put', '/me/nickname', t, { nickname })).status, 200);
    return t;
  };
  const tick = (ms: number) => (clock = new Date(clock.getTime() + ms));
  return { db, call, admin, user, tick };
}

test('닉네임 규칙', () => {
  assert.equal(nicknameError('철봉왕'), undefined);
  assert.equal(nicknameError('iron_man7'), undefined);
  assert.ok(nicknameError('a')); // 짧음
  assert.ok(nicknameError('열세글자를넘는아주긴닉네임')); // 김
  assert.ok(nicknameError('공백 있음'));
  assert.ok(nicknameError('짐파인드운영자'));
  assert.ok(nicknameError('짐비아운영자')); // 옛 이름도 막음
  assert.ok(nicknameError('GymVia1'));
  assert.ok(nicknameError(3));
});

test('닉네임 — 회원만, 대소문자 무시 중복 거절, /me에 보임', async () => {
  const { db, call, user } = await setup();
  try {
    const anon = await user('anonymous');
    assert.equal((await call('put', '/me/nickname', anon, { nickname: '익명이' })).body.code, 'member-only');
    const a = await user('member', 'IronMan');
    const b = await user('member');
    assert.equal((await call('put', '/me/nickname', b, { nickname: 'ironman' })).body.code, 'nickname-taken');
    assert.equal((await call('put', '/me/nickname', b, { nickname: '바' })).body.code, 'invalid-argument');
    assert.equal((await call('put', '/me/nickname', a, { nickname: '  철봉왕  ' })).body.nickname, '철봉왕'); // 바꾸기
    assert.equal((await call('get', '/me', a)).body.nickname, '철봉왕');
    assert.equal((await call('get', '/me', b)).body.nickname, null);
  } finally {
    await db.close();
  }
});

test('글 — 회원+닉네임만 쓰기, 누구나 보기, 최신순·다음 쪽, 내 글만 지우기, 다른 사람 ID는 안 보임', async () => {
  const { db, call, user, tick } = await setup();
  try {
    const anon = await user('anonymous');
    const noNick = await user('member');
    const a = await user('member', '철봉왕');
    const b = await user('member', '스쿼트퀸');
    assert.equal((await call('post', '/community/posts', anon, { tag: '꿀팁', text: '안녕' })).body.code, 'member-only');
    assert.equal((await call('post', '/community/posts', noNick, { tag: '꿀팁', text: '안녕' })).body.code, 'nickname-required');
    assert.equal((await call('post', '/community/posts', a, { tag: '잡담', text: '안녕' })).body.code, 'invalid-argument');
    assert.equal((await call('post', '/community/posts', a, { tag: '꿀팁', text: '   ' })).body.code, 'invalid-argument');
    assert.equal((await call('post', '/community/posts', a, { tag: '꿀팁', text: 'x'.repeat(1001) })).body.code, 'invalid-argument');

    const made = await call('post', '/community/posts', a, { tag: '운동 인증', text: ' 오운완!\r\n등 운동 ' });
    assert.equal(made.status, 200);
    assert.equal(made.body.post.text, '오운완!\n등 운동');
    assert.equal(made.body.post.nickname, '철봉왕');
    assert.equal(made.body.post.mine, true);
    tick(60_000);
    const second = (await call('post', '/community/posts', b, { tag: '질문', text: '하체 루틴 추천?' })).body.post;

    const feed = await call('get', '/community/posts', anon);
    assert.deepEqual(feed.body.posts.map((p: { text: string }) => p.text), ['하체 루틴 추천?', '오운완!\n등 운동']);
    assert.equal(feed.body.posts[0].mine, false);
    assert.ok(!JSON.stringify(feed.body).includes('user')); // 사용자 ID 없음
    const page = await call('get', '/community/posts', anon, {}, { limit: '1' });
    assert.equal(page.body.posts.length, 1);
    const page2 = await call('get', '/community/posts', anon, {}, { limit: '1', before: page.body.next });
    assert.equal(page2.body.posts[0].text, '오운완!\n등 운동');

    assert.equal((await call('delete', `/community/posts/${second.id}`, a)).status, 404); // 남의 글
    assert.equal((await call('delete', `/community/posts/${second.id}`, b)).status, 200);
    assert.equal((await call('get', '/community/posts', anon)).body.posts.length, 1);
    assert.equal((await call('get', '/community/posts')).status, 401); // 앱 토큰은 필요
  } finally {
    await db.close();
  }
});

test('하루 쓰기 한도 · 좋아요(회원만, 두 번 눌러도 1) · 댓글', async () => {
  const { db, call, user, tick } = await setup();
  try {
    const a = await user('member', '철봉왕');
    const b = await user('member', '스쿼트퀸');
    const anon = await user('anonymous');
    let last = '';
    for (let i = 0; i < postsPerDay; i++) last = (await call('post', '/community/posts', a, { tag: '꿀팁', text: `팁 ${i}` })).body.post.id;
    assert.equal((await call('post', '/community/posts', a, { tag: '꿀팁', text: '하나 더' })).body.code, 'too-many');
    tick(86400_000 + 1000);
    assert.equal((await call('post', '/community/posts', a, { tag: '꿀팁', text: '다음 날' })).status, 200);

    assert.equal((await call('put', `/community/posts/${last}/like`, anon, { liked: true })).body.code, 'member-only');
    assert.equal((await call('put', `/community/posts/${last}/like`, b, { liked: true })).body.likes, 1);
    assert.equal((await call('put', `/community/posts/${last}/like`, b, { liked: true })).body.likes, 1);
    const seen = (await call('get', '/community/posts', b, {}, { limit: '50' })).body.posts.find((p: { id: string }) => p.id === last);
    assert.equal(seen.liked, true);
    assert.equal((await call('put', `/community/posts/${last}/like`, b, { liked: false })).body.likes, 0);
    assert.equal((await call('put', '/community/posts/not-a-uuid/like', b, { liked: true })).status, 404);

    const c = (await call('post', `/community/posts/${last}/comments`, b, { text: '좋은 팁!' })).body.comment;
    assert.equal(c.nickname, '스쿼트퀸');
    assert.equal((await call('post', `/community/posts/${last}/comments`, b, { text: 'y'.repeat(301) })).body.code, 'invalid-argument');
    const list = await call('get', `/community/posts/${last}/comments`, anon);
    assert.deepEqual(list.body.comments.map((x: { text: string; mine: boolean }) => [x.text, x.mine]), [['좋은 팁!', false]]);
    assert.equal((await call('get', '/community/posts', anon, {}, { limit: '50' })).body.posts.find((p: { id: string }) => p.id === last).comments, 1);
    assert.equal((await call('delete', `/community/comments/${c.id}`, a)).status, 404);
    assert.equal((await call('delete', `/community/comments/${c.id}`, b)).status, 200);
  } finally {
    await db.close();
  }
});

test('신고 — 내 것은 불가, 같은 사람은 한 번, 신고한 글은 내 피드에서 빠짐, 3명이면 숨김(작성자에게만 숨김 표시)', async () => {
  const { db, call, user } = await setup();
  try {
    const author = await user('member', '작성자');
    const r = [await user('member', '신고1'), await user('member', '신고2'), await user('member', '신고3')];
    const other = await user('member', '구경꾼');
    const post = (await call('post', '/community/posts', author, { tag: '꿀팁', text: '광고 글' })).body.post;
    assert.equal((await call('post', `/community/posts/${post.id}/report`, author, { reason: 'spam' })).body.code, 'invalid-argument');
    assert.equal((await call('post', `/community/posts/${post.id}/report`, r[0], { reason: 'nope' })).body.code, 'invalid-argument');
    assert.equal((await call('post', `/community/posts/${post.id}/report`, r[0], { reason: 'spam' })).body.hidden, false);
    assert.equal((await call('post', `/community/posts/${post.id}/report`, r[0], { reason: 'spam' })).body.hidden, false); // 같은 사람 두 번 = 1
    assert.equal((await call('get', '/community/posts', r[0])).body.posts.length, 0); // 신고한 사람에게는 안 보임
    assert.equal((await call('get', '/community/posts', other)).body.posts.length, 1);
    await call('post', `/community/posts/${post.id}/report`, r[1], { reason: 'abuse' });
    assert.equal((await call('post', `/community/posts/${post.id}/report`, r[2], { reason: 'spam' })).body.hidden, true);
    assert.equal((await call('get', '/community/posts', other)).body.posts.length, 0);
    const mine = (await call('get', '/community/posts', author)).body.posts;
    assert.equal(mine.length, 1);
    assert.equal(mine[0].hidden, true);
    assert.equal((await call('post', `/community/posts/${post.id}/comments`, other, { text: '댓글' })).status, 404); // 숨긴 글에는 못 씀
  } finally {
    await db.close();
  }
});

test('관리자 웹 — 신고 목록(회원 ID 없음), 되돌리기·숨기기·지우기(사유)·이용 제한, view는 보기만, 감사 기록', async () => {
  const { db, call, admin, user, tick } = await setup();
  try {
    const author = await user('member', '작성자');
    const rs = [await user('member', '신고1'), await user('member', '신고2'), await user('member', '신고3')];
    const post = (await call('post', '/community/posts', author, { tag: '꿀팁', text: '문제 글' })).body.post;
    const cmt = (await call('post', `/community/posts/${post.id}/comments`, rs[0], { text: '문제 댓글' })).body.comment;
    for (const t of rs) await call('post', `/community/posts/${post.id}/report`, t, { reason: 'abuse' });
    await call('post', `/community/comments/${cmt.id}/report`, author, { reason: 'spam' });

    const list = await admin('get', '/admin/community', 'view');
    assert.equal(list.status, 200);
    assert.deepEqual(list.body.items.map((i: { kind: string; reports: number }) => [i.kind, i.reports]), [['post', 3], ['comment', 1]]);
    assert.equal(list.body.items[0].hidden, 'reports');
    assert.deepEqual(list.body.items[0].reasons, { abuse: 3 });
    assert.ok(!JSON.stringify(list.body).includes('user_id'));
    assert.equal((await admin('get', '/admin/dashboard', 'view')).body.communityReported, 2);

    assert.equal((await admin('put', `/admin/community/post/${post.id}`, 'view', { hidden: false })).status, 403);
    assert.equal((await admin('put', `/admin/community/post/${post.id}`, 'ops', { hidden: false })).status, 200); // 되돌리기
    assert.equal((await call('get', '/community/posts', author)).body.posts[0].hidden, false);
    assert.equal((await admin('get', '/admin/community', 'view')).body.items.length, 1); // 처리된 신고는 빠짐
    assert.equal((await admin('put', `/admin/community/comment/${cmt.id}`, 'ops', { hidden: true })).status, 200);
    assert.equal((await admin('get', '/admin/community', 'view', undefined, { filter: 'hidden' })).body.items[0].hidden, 'admin');

    assert.equal((await admin('delete', `/admin/community/post/${post.id}`, 'ops', {})).body.code, 'invalid-argument'); // 사유 필요
    assert.equal((await admin('put', `/admin/community/comment/${cmt.id}/ban`, 'ops', { days: 7, reason: '욕설 반복' })).status, 200);
    assert.equal((await call('post', '/community/posts', rs[0], { tag: '꿀팁', text: '또 씀' })).body.code, 'banned');
    assert.ok((await call('get', '/me', rs[0])).body.bannedUntil);
    tick(8 * 86400_000);
    assert.equal((await call('post', '/community/posts', rs[0], { tag: '꿀팁', text: '기간 끝' })).status, 200);
    assert.equal((await admin('delete', `/admin/community/post/${post.id}`, 'ops', { reason: '운영 정책 위반' })).status, 200);
    assert.equal((await call('get', `/community/posts/${post.id}/comments`, author)).status, 404);
    assert.equal((await admin('put', `/admin/community/other/${post.id}`, 'ops', { hidden: true })).status, 404);

    const { rows } = await db.sql.query<{ action: string }>("SELECT action FROM audit_logs WHERE action LIKE 'community.%' ORDER BY id");
    assert.deepEqual(rows.map((x) => x.action), ['community.post.restore', 'community.comment.hide', 'community.ban', 'community.post.delete']);
  } finally {
    await db.close();
  }
});

test('탈퇴하면 글·댓글·좋아요·신고가 함께 지워짐', async () => {
  const { db, call, user } = await setup();
  try {
    const a = await user('member', '떠날사람');
    const b = await user('member', '남는사람');
    const p = (await call('post', '/community/posts', a, { tag: '꿀팁', text: '글' })).body.post;
    const pb = (await call('post', '/community/posts', b, { tag: '꿀팁', text: '남는 글' })).body.post;
    await call('post', `/community/posts/${pb.id}/comments`, a, { text: '댓글' });
    await call('put', `/community/posts/${pb.id}/like`, a, { liked: true });
    await call('post', `/community/posts/${pb.id}/report`, a, { reason: 'other' });
    assert.equal((await call('delete', '/me', a)).status, 200);
    const feed = (await call('get', '/community/posts', b)).body.posts;
    assert.deepEqual(feed.map((x: { id: string }) => x.id), [pb.id]);
    assert.equal(feed[0].likes, 0);
    assert.equal(feed[0].comments, 0);
    assert.ok(!feed.some((x: { id: string }) => x.id === p.id));
    const { rows } = await db.sql.query<{ n: number }>('SELECT count(*)::int AS n FROM post_reports');
    assert.equal(rows[0].n, 0);
  } finally {
    await db.close();
  }
});
