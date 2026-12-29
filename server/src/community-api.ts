// N7-1 커뮤니티 공유 (구축 계획서 4-18) — 글·댓글·좋아요·신고 · 닉네임
// 보기: 앱 토큰이 있으면 누구나 (익명 포함) · 쓰기·좋아요·신고: 카카오 회원만, 글·댓글은 닉네임이 있어야
// 신고: 서로 다른 회원 3명이면 자동 숨김 → 관리자 웹에서 되돌리기·지우기·이용 제한 (admin-api.ts)
// 차단: 차단한 회원의 글·댓글은 내 화면에서 빠지고 그 회원의 댓글 알림도 오지 않음 (009_blocks)
// 다른 사람의 사용자 ID는 내보내지 않는다 — 닉네임과 내 것인지(mine)만
import { auth, type Deps } from './app-auth.ts';
import { errorCode } from './db.ts';
import { HttpError, json, type Handler as H, type Route } from './http.ts';
import { member, tx } from './member-api.ts';
import { notify } from './notify.ts';
import type { Req } from './http.ts';
import type { TokenClaims } from './jwt.ts';

type Handler = H<Deps>;

export const postTags = ['운동 인증', '식단 인증', '꿀팁', '질문'] as const;
export const reportReasons = ['spam', 'abuse', 'adult', 'privacy', 'other'] as const;
export const hideAt = 3; // 서로 다른 회원의 신고 수 → 자동 숨김
export const maxPostChars = 1000, maxCommentChars = 300;
export const postsPerDay = 20, commentsPerDay = 100; // 하루(24시간) 쓰기 한도 — 도배 방지
const pageMax = 50;
export const maxBlocks = 500; // 한 회원이 차단할 수 있는 수

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const bad = (msg: string) => new HttpError(400, 'invalid-argument', msg);
const notFound = (what: string) => new HttpError(404, 'not-found', `${what}을(를) 찾을 수 없어요.`);
const iso = (v: Date | string) => new Date(v).toISOString();

function id(v: string, what: string): string {
  if (!uuidPattern.test(v)) throw notFound(what);
  return v;
}

/** 글자 수는 사람이 보는 글자 기준 (이모지 1개 = 1자) */
const chars = (s: string) => [...s].length;

function text(v: unknown, max: number, what: string): string {
  if (typeof v !== 'string') throw bad(`${what} 내용을 보내 주세요.`);
  const t = v.replace(/\r\n?/g, '\n').trim();
  if (t.length === 0) throw bad(`${what} 내용을 적어 주세요.`);
  if (chars(t) > max) throw bad(`${what}은(는) ${max}자까지 쓸 수 있어요.`);
  return t;
}

/* ---------- 닉네임 ---------- */

export const nicknamePattern = /^[가-힣A-Za-z0-9_]{2,12}$/;
// 운영자·서비스로 오해할 이름 + 대표적인 욕설 (완전한 목록이 아님 — 나머지는 신고·관리자 웹으로)
const reservedNames = ['운영자', '관리자', '매니저', '짐파인드', 'gymfind', '짐비아', 'gymvia', 'admin', 'official', '공식', '시발', '씨발', '개새', '병신', '좆', '섹스', 'fuck', 'shit'];

export function nicknameError(v: unknown): string | undefined {
  if (typeof v !== 'string') return '닉네임을 보내 주세요.';
  const n = v.trim();
  if (!nicknamePattern.test(n)) return '닉네임은 한글·영문·숫자·밑줄(_)로 2~12자예요.';
  const low = n.toLowerCase();
  if (reservedNames.some((w) => low.includes(w))) return '쓸 수 없는 단어가 들어 있어요.';
  return undefined;
}

const putNickname: Handler = async (req, _v, deps) => {
  const me = await member(req, deps);
  const err = nicknameError(req.body.nickname);
  if (err) throw bad(err);
  const nickname = (req.body.nickname as string).trim();
  try {
    await deps.sql.query('UPDATE users SET nickname = $2 WHERE id = $1', [me.sub, nickname]);
  } catch (e) {
    if (errorCode(e) === '23505') throw new HttpError(409, 'nickname-taken', '이미 쓰고 있는 닉네임이에요.');
    throw e;
  }
  return json(200, { nickname });
};

/* ---------- 쓰기 자격 ---------- */

interface Writer extends TokenClaims {
  nickname: string;
}

/** 회원 + 이용 제한 아님 (+ 글·댓글은 닉네임 필요) */
async function writer(req: Req, deps: Deps, needNickname: boolean): Promise<Writer> {
  const me = await member(req, deps);
  const { rows } = await deps.sql.query<{ nickname: string | null; banned_until: Date | string | null }>('SELECT nickname, banned_until FROM users WHERE id = $1', [me.sub]);
  const u = rows[0];
  if (u.banned_until !== null && new Date(u.banned_until).getTime() > deps.now().getTime()) {
    throw new HttpError(403, 'banned', `커뮤니티 이용이 제한돼 있어요 (${iso(u.banned_until).slice(0, 10)}까지).`);
  }
  if (needNickname && !u.nickname) throw new HttpError(409, 'nickname-required', '닉네임을 먼저 정해 주세요.');
  return { ...me, nickname: u.nickname ?? '' };
}

async function underLimit(deps: Deps, table: 'posts' | 'comments', userId: string, max: number) {
  const since = new Date(deps.now().getTime() - 86400_000).toISOString();
  const { rows } = await deps.sql.query<{ n: number }>(`SELECT count(*)::int AS n FROM ${table} WHERE user_id = $1 AND created_at > $2`, [userId, since]);
  if (rows[0].n >= max) throw new HttpError(429, 'too-many', `하루에 ${max}개까지 쓸 수 있어요. 내일 다시 써 주세요.`);
}

/* ---------- 글 ---------- */

interface PostRow {
  id: string;
  tag: string;
  body: string;
  created_at: Date | string;
  hidden: string | null;
  nickname: string | null;
  mine: boolean;
  likes: number;
  comments: number;
  liked: boolean;
}

const postOut = (p: PostRow) => ({
  id: p.id,
  nickname: p.nickname ?? '회원',
  tag: p.tag,
  text: p.body,
  at: iso(p.created_at),
  likes: p.likes,
  comments: p.comments,
  liked: p.liked,
  mine: p.mine,
  hidden: p.hidden !== null, // 내 글만 숨김 상태로 보임
});

// 보이는 글 + 내 글(숨김이어도), 내가 신고한 글 · 내가 차단한 회원의 글은 뺌
const postSelect = `
  SELECT p.id, p.tag, p.body, p.created_at, p.hidden, u.nickname, p.user_id = $1 AS mine,
         (SELECT count(*) FROM post_likes l WHERE l.post_id = p.id)::int AS likes,
         (SELECT count(*) FROM comments c WHERE c.post_id = p.id AND c.hidden IS NULL)::int AS comments,
         EXISTS (SELECT 1 FROM post_likes l WHERE l.post_id = p.id AND l.user_id = $1) AS liked
  FROM posts p JOIN users u ON u.id = p.user_id
  WHERE (p.hidden IS NULL OR p.user_id = $1)
    AND NOT EXISTS (SELECT 1 FROM post_reports r WHERE r.post_id = p.id AND r.user_id = $1)
    AND NOT EXISTS (SELECT 1 FROM user_blocks b WHERE b.user_id = $1 AND b.blocked_id = p.user_id)`;

const listPosts: Handler = async (req, _v, deps) => {
  const me = await auth(req, deps);
  const limit = Math.min(Math.max(Number(req.query.limit ?? 20) || 20, 1), pageMax);
  const before = req.query.before ? new Date(req.query.before) : null;
  if (before && Number.isNaN(before.getTime())) throw bad('before는 날짜·시각(ISO 8601)이어야 해요.');
  const { rows } = await deps.sql.query<PostRow>(
    `${postSelect} AND ($2::timestamptz IS NULL OR p.created_at < $2) ORDER BY p.created_at DESC, p.id LIMIT $3`,
    [me.sub, before?.toISOString() ?? null, limit],
  );
  return json(200, { posts: rows.map(postOut), next: rows.length === limit ? iso(rows[rows.length - 1].created_at) : null });
};

const createPost: Handler = async (req, _v, deps) => {
  const me = await writer(req, deps, true);
  const tag = req.body.tag;
  if (typeof tag !== 'string' || !(postTags as readonly string[]).includes(tag)) throw bad(`태그는 ${postTags.join(' · ')} 중 하나예요.`);
  const body = text(req.body.text, maxPostChars, '글');
  await underLimit(deps, 'posts', me.sub, postsPerDay);
  const { rows } = await deps.sql.query<{ id: string }>('INSERT INTO posts (user_id, tag, body, created_at) VALUES ($1, $2, $3, $4) RETURNING id', [
    me.sub,
    tag,
    body,
    deps.now().toISOString(),
  ]);
  const { rows: made } = await deps.sql.query<PostRow>(`${postSelect} AND p.id = $2`, [me.sub, rows[0].id]);
  return json(200, { post: postOut(made[0]) });
};

const deletePost: Handler = async (req, v, deps) => {
  const me = await member(req, deps);
  const { rows } = await deps.sql.query('DELETE FROM posts WHERE id = $1 AND user_id = $2 RETURNING id', [id(v.id, '글'), me.sub]);
  if (rows.length === 0) throw notFound('글');
  return json(200, { deleted: true });
};

/** 볼 수 있는 글인지 (보이는 글 또는 내 글) */
async function visiblePost(deps: Deps, postId: string, userId: string, forWrite = false): Promise<void> {
  const { rows } = await deps.sql.query<{ hidden: string | null; mine: boolean }>('SELECT hidden, user_id = $2 AS mine FROM posts WHERE id = $1', [postId, userId]);
  const p = rows[0];
  if (!p || (p.hidden !== null && (forWrite || !p.mine))) throw notFound('글');
}

const likePost: Handler = async (req, v, deps) => {
  const me = await writer(req, deps, false);
  const postId = id(v.id, '글');
  if (typeof req.body.liked !== 'boolean') throw bad('liked(좋아요 true / 취소 false)를 보내 주세요.');
  await visiblePost(deps, postId, me.sub, true);
  if (req.body.liked) await deps.sql.query('INSERT INTO post_likes (post_id, user_id) VALUES ($1, $2) ON CONFLICT DO NOTHING', [postId, me.sub]);
  else await deps.sql.query('DELETE FROM post_likes WHERE post_id = $1 AND user_id = $2', [postId, me.sub]);
  const { rows } = await deps.sql.query<{ n: number }>('SELECT count(*)::int AS n FROM post_likes WHERE post_id = $1', [postId]);
  return json(200, { liked: req.body.liked, likes: rows[0].n });
};

/* ---------- 댓글 ---------- */

interface CommentRow {
  id: string;
  body: string;
  created_at: Date | string;
  hidden: string | null;
  nickname: string | null;
  mine: boolean;
}

const commentOut = (c: CommentRow) => ({ id: c.id, nickname: c.nickname ?? '회원', text: c.body, at: iso(c.created_at), mine: c.mine, hidden: c.hidden !== null });

const commentSelect = `
  SELECT c.id, c.body, c.created_at, c.hidden, u.nickname, c.user_id = $1 AS mine
  FROM comments c JOIN users u ON u.id = c.user_id
  WHERE (c.hidden IS NULL OR c.user_id = $1)
    AND NOT EXISTS (SELECT 1 FROM comment_reports r WHERE r.comment_id = c.id AND r.user_id = $1)
    AND NOT EXISTS (SELECT 1 FROM user_blocks b WHERE b.user_id = $1 AND b.blocked_id = c.user_id)`;

const listComments: Handler = async (req, v, deps) => {
  const me = await auth(req, deps);
  const postId = id(v.id, '글');
  await visiblePost(deps, postId, me.sub);
  const { rows } = await deps.sql.query<CommentRow>(`${commentSelect} AND c.post_id = $2 ORDER BY c.created_at, c.id LIMIT 300`, [me.sub, postId]);
  return json(200, { comments: rows.map(commentOut) });
};

const createComment: Handler = async (req, v, deps) => {
  const me = await writer(req, deps, true);
  const postId = id(v.id, '글');
  const body = text(req.body.text, maxCommentChars, '댓글');
  await visiblePost(deps, postId, me.sub, true);
  await underLimit(deps, 'comments', me.sub, commentsPerDay);
  const { rows } = await deps.sql.query<{ id: string }>('INSERT INTO comments (post_id, user_id, body, created_at) VALUES ($1, $2, $3, $4) RETURNING id', [
    postId,
    me.sub,
    body,
    deps.now().toISOString(),
  ]);
  const { rows: made } = await deps.sql.query<CommentRow>(`${commentSelect} AND c.id = $2`, [me.sub, rows[0].id]);
  // 내 글에 남이 댓글을 달면 글쓴이에게 알림 (D-037) — 글쓴이가 댓글 단 회원을 차단했으면 보내지 않음
  const author = await deps.sql.query<{ user_id: string }>(
    `SELECT p.user_id FROM posts p WHERE p.id = $1 AND p.user_id <> $2
       AND NOT EXISTS (SELECT 1 FROM user_blocks b WHERE b.user_id = p.user_id AND b.blocked_id = $2)`,
    [postId, me.sub],
  );
  if (author.rows.length) {
    // 댓글 내용은 넣지 않음 (푸시는 구글을 거침)
    await notify(deps.sql, [author.rows[0].user_id], { kind: 'community.comment', title: '내 글에 댓글이 달렸어요', body: `${made[0].nickname ?? '회원'}님이 댓글을 남겼어요`, target: `comm:${postId}` }, deps.now());
  }
  return json(200, { comment: commentOut(made[0]) });
};

const deleteComment: Handler = async (req, v, deps) => {
  const me = await member(req, deps);
  const { rows } = await deps.sql.query('DELETE FROM comments WHERE id = $1 AND user_id = $2 RETURNING id', [id(v.id, '댓글'), me.sub]);
  if (rows.length === 0) throw notFound('댓글');
  return json(200, { deleted: true });
};

/* ---------- 신고 ---------- */

function reporter(table: 'post_reports' | 'comment_reports'): Handler {
  const target = table === 'post_reports' ? { t: 'posts', col: 'post_id', what: '글' } : { t: 'comments', col: 'comment_id', what: '댓글' };
  return async (req, v, deps) => {
    const me = await writer(req, deps, false);
    const targetId = id(v.id, target.what);
    const reason = req.body.reason;
    if (typeof reason !== 'string' || !(reportReasons as readonly string[]).includes(reason)) throw bad(`신고 사유는 ${reportReasons.join(' · ')} 중 하나예요.`);
    const hidden = await tx(deps.sql, async () => {
      const { rows } = await deps.sql.query<{ user_id: string; hidden: string | null }>(`SELECT user_id, hidden FROM ${target.t} WHERE id = $1 FOR UPDATE`, [targetId]);
      const row = rows[0];
      if (!row || row.hidden !== null) throw notFound(target.what);
      if (row.user_id === me.sub) throw bad(`내 ${target.what}은(는) 신고할 수 없어요.`);
      await deps.sql.query(`INSERT INTO ${table} (${target.col}, user_id, reason, created_at) VALUES ($1, $2, $3, $4) ON CONFLICT DO NOTHING`, [
        targetId,
        me.sub,
        reason,
        deps.now().toISOString(),
      ]);
      const { rows: n } = await deps.sql.query<{ n: number }>(`SELECT count(*)::int AS n FROM ${table} WHERE ${target.col} = $1 AND NOT resolved`, [targetId]);
      if (n[0].n < hideAt) return false;
      await deps.sql.query(`UPDATE ${target.t} SET hidden = 'reports' WHERE id = $1`, [targetId]);
      return true;
    });
    return json(200, { reported: true, hidden });
  };
}

/* ---------- 차단 ---------- */

interface BlockRow {
  id: string;
  nickname: string | null;
  created_at: Date | string;
}

const blockOut = (b: BlockRow) => ({ id: b.id, nickname: b.nickname ?? '회원', at: iso(b.created_at) });
const blockSelect = 'SELECT b.id, u.nickname, b.created_at FROM user_blocks b JOIN users u ON u.id = b.blocked_id WHERE b.user_id = $1';

/** 내 차단 목록 (최근 순) — 상대 회원 ID 대신 차단 번호와 지금 닉네임만 */
const listBlocks: Handler = async (req, _v, deps) => {
  const me = await member(req, deps);
  const { rows } = await deps.sql.query<BlockRow>(`${blockSelect} ORDER BY b.created_at DESC, b.id`, [me.sub]);
  return json(200, { blocks: rows.map(blockOut) });
};

/**
 * 차단하기 {post: 글 id} · {comment: 댓글 id} — 그 글·댓글을 쓴 회원을 차단 (이미 차단했으면 그대로)
 * 차단 풀기 {id: 차단 번호, remove: true} — 게이트웨이가 DELETE 본문을 넘기지 않아 PUT 하나로 (PUT /push/token 과 같은 방식)
 * 이용 제한 중이어도 차단은 할 수 있음 (자기 보호)
 */
const putBlock: Handler = async (req, _v, deps) => {
  const me = await member(req, deps);
  if (req.body.remove === true) {
    if (typeof req.body.id !== 'string') throw bad('풀 차단 번호(id)를 보내 주세요.');
    const { rows } = await deps.sql.query('DELETE FROM user_blocks WHERE id = $1 AND user_id = $2 RETURNING id', [id(req.body.id, '차단'), me.sub]);
    if (rows.length === 0) throw notFound('차단');
    return json(200, { removed: true });
  }
  const target =
    typeof req.body.post === 'string' ? { t: 'posts', what: '글', v: req.body.post } : typeof req.body.comment === 'string' ? { t: 'comments', what: '댓글', v: req.body.comment } : null;
  if (!target) throw bad('차단할 글(post) 또는 댓글(comment)을 보내 주세요.');
  const { rows } = await deps.sql.query<{ user_id: string; hidden: string | null }>(`SELECT user_id, hidden FROM ${target.t} WHERE id = $1`, [id(target.v, target.what)]);
  const row = rows[0];
  if (!row || row.hidden !== null) throw notFound(target.what);
  if (row.user_id === me.sub) throw bad('나는 차단할 수 없어요.');
  const block = await tx(deps.sql, async () => {
    const { rows: had } = await deps.sql.query<BlockRow>(`${blockSelect} AND b.blocked_id = $2`, [me.sub, row.user_id]);
    if (had.length) return had[0];
    const { rows: n } = await deps.sql.query<{ n: number }>('SELECT count(*)::int AS n FROM user_blocks WHERE user_id = $1', [me.sub]);
    if (n[0].n >= maxBlocks) throw new HttpError(429, 'too-many', `차단은 ${maxBlocks}명까지 할 수 있어요. 차단 목록에서 정리해 주세요.`);
    await deps.sql.query('INSERT INTO user_blocks (user_id, blocked_id, created_at) VALUES ($1, $2, $3) ON CONFLICT DO NOTHING', [me.sub, row.user_id, deps.now().toISOString()]);
    const { rows: made } = await deps.sql.query<BlockRow>(`${blockSelect} AND b.blocked_id = $2`, [me.sub, row.user_id]);
    return made[0];
  });
  return json(200, { block: blockOut(block) });
};

// 긴 경로를 먼저 (끝부분으로 맞춤)
export const communityRoutes: Route<Deps>[] = [
  { method: 'get', path: '/community/posts/:id/comments', handler: listComments },
  { method: 'post', path: '/community/posts/:id/comments', handler: createComment },
  { method: 'put', path: '/community/posts/:id/like', handler: likePost },
  { method: 'post', path: '/community/posts/:id/report', handler: reporter('post_reports') },
  { method: 'post', path: '/community/comments/:id/report', handler: reporter('comment_reports') },
  { method: 'delete', path: '/community/comments/:id', handler: deleteComment },
  { method: 'delete', path: '/community/posts/:id', handler: deletePost },
  { method: 'get', path: '/community/posts', handler: listPosts },
  { method: 'post', path: '/community/posts', handler: createPost },
  { method: 'get', path: '/community/blocks', handler: listBlocks },
  { method: 'put', path: '/community/blocks', handler: putBlock },
  { method: 'put', path: '/me/nickname', handler: putNickname },
];
