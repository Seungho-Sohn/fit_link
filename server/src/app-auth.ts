// 앱 토큰 확인·발급 — app-api(익명·제보)와 member-api(회원)가 함께 쓴다
import { HttpError, type Req } from './http.ts';
import { signToken, verifyToken, type TokenClaims } from './jwt.ts';
import type { AiEnv } from './ai.ts';
import type { Sql } from './sql.ts';

export interface Deps {
  sql: Sql;
  secret: string; // JWT_SECRET
  now: () => Date;
  ai?: AiEnv; // N6 — 없으면 AI 주소는 'ai-not-ready'
}

export const tokenDays = 30;

/* ---------- 인증 ---------- */

/** Authorization: Bearer 토큰 → 사용자 (지워진 사용자면 401) */
export async function auth(req: Req, deps: Deps): Promise<TokenClaims> {
  const m = /^Bearer\s+(\S+)$/i.exec(req.headers.authorization ?? '');
  const claims = m ? verifyToken(m[1], deps.secret, Math.floor(deps.now().getTime() / 1000)) : undefined;
  if (!claims) throw new HttpError(401, 'unauthenticated', '로그인 정보가 없거나 만료됐어요. 앱을 다시 열어 주세요.');
  const { rows } = await deps.sql.query('UPDATE users SET last_seen = now() WHERE id = $1 RETURNING id', [claims.sub]);
  if (rows.length === 0) throw new HttpError(401, 'unknown-user', '사용자 정보를 찾을 수 없어요. 앱을 다시 열어 주세요.');
  return claims;
}

/** 앱 토큰 발급 (30일) */
export function issue(userId: string, role: TokenClaims['role'], deps: Deps) {
  const iat = Math.floor(deps.now().getTime() / 1000);
  const exp = iat + tokenDays * 86400;
  return { token: signToken({ sub: userId, role, iat, exp }, deps.secret), userId, expiresAt: new Date(exp * 1000).toISOString() };
}
