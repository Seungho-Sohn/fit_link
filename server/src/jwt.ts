// 토큰(JWT, HS256) — 서명 키는 액션 디폴트 파라미터(암호화, D-027): 앱 JWT_SECRET, 관리자 ADMIN_SECRET. 라이브러리 없이 node:crypto로.
import { createHmac, timingSafeEqual } from 'node:crypto';

export const minSecretLength = 32;
const b64 = (v: Buffer | string) => Buffer.from(v).toString('base64url');
const header = b64(JSON.stringify({ alg: 'HS256', typ: 'JWT' }));
const sig = (data: string, secret: string) => createHmac('sha256', secret).update(data).digest();

/** 내용(exp 포함)에 서명 */
export function signJwt(claims: object, secret: string): string {
  const body = `${header}.${b64(JSON.stringify(claims))}`;
  return `${body}.${b64(sig(body, secret))}`;
}

/** 서명·만료(exp, 초)·형식이 맞으면 내용, 아니면 undefined (이유는 알려 주지 않음) */
export function verifyJwt(token: string, secret: string, nowSec: number): Record<string, unknown> | undefined {
  const parts = token.split('.');
  if (parts.length !== 3 || parts[0] !== header) return undefined;
  const expected = sig(`${parts[0]}.${parts[1]}`, secret);
  const given = Buffer.from(parts[2], 'base64url');
  if (given.length !== expected.length || !timingSafeEqual(given, expected)) return undefined;
  let c: unknown;
  try {
    c = JSON.parse(Buffer.from(parts[1], 'base64url').toString('utf8'));
  } catch {
    return undefined;
  }
  if (typeof c !== 'object' || c === null || Array.isArray(c)) return undefined;
  const claims = c as Record<string, unknown>;
  if (typeof claims.exp !== 'number' || claims.exp <= nowSec || typeof claims.iat !== 'number') return undefined;
  return claims;
}

/* ---------- 앱 토큰 ---------- */

export interface TokenClaims {
  sub: string; // users.id
  role: 'anonymous' | 'member';
  iat: number; // 발급 (초)
  exp: number; // 만료 (초)
}

export const signToken = (claims: TokenClaims, secret: string): string => signJwt(claims, secret);

export function verifyToken(token: string, secret: string, nowSec: number): TokenClaims | undefined {
  const c = verifyJwt(token, secret, nowSec);
  if (!c || typeof c.sub !== 'string' || (c.role !== 'anonymous' && c.role !== 'member')) return undefined;
  return { sub: c.sub, role: c.role, iat: c.iat as number, exp: c.exp as number };
}

/** 기기 ID → 저장용 해시 (원래 값은 DB에 두지 않음) */
export const deviceHash = (deviceId: string, secret: string): string => createHmac('sha256', secret).update(`device:${deviceId}`).digest('hex');
