// 카카오 로그인 확인 (D-030) — 앱이 받은 카카오 ID 토큰(OpenID Connect, RS256)을 카카오 공개키로 서버에서 직접 검증한다.
// 함수가 VPC 밖 인터넷에 못 나가므로(N5-0) 카카오 API를 부르지 않는다. 공개키(JWKS)·허용 앱 키는 관리자 웹이 login_settings에 넣는다.
import { createPublicKey, verify, type JsonWebKey } from 'node:crypto';

export const kakaoIssuer = 'https://kauth.kakao.com';
export const appKeyPattern = /^[0-9a-f]{32}$/;
const skewSec = 300; // 시계 차이 허용

export interface KakaoSettings {
  appKeys: string[]; // 허용 aud (네이티브 앱 키 등)
  jwks: { keys: JsonWebKey[] };
}

export type KakaoResult = { ok: true; subject: string; nonce?: string } | { ok: false; reason: 'malformed' | 'unknown-key' | 'signature' | 'claims'; kid?: string };

const part = (s: string): Record<string, unknown> | undefined => {
  try {
    const v = JSON.parse(Buffer.from(s, 'base64url').toString('utf8'));
    return typeof v === 'object' && v !== null && !Array.isArray(v) ? v : undefined;
  } catch {
    return undefined;
  }
};

/** 관리자가 넣은 설정 검사 — 잘못된 값이면 이유(한국어), 맞으면 undefined */
export function kakaoSettingsError(v: unknown): string | undefined {
  if (typeof v !== 'object' || v === null) return '설정은 { appKeys, jwks } 모양이어야 해요.';
  const s = v as Record<string, unknown>;
  if (!Array.isArray(s.appKeys) || s.appKeys.length < 1 || s.appKeys.length > 5 || !s.appKeys.every((k) => typeof k === 'string' && appKeyPattern.test(k)))
    return '앱 키는 1~5개, 각각 영문 소문자·숫자 32자예요.';
  const jwks = s.jwks as Record<string, unknown> | null;
  if (typeof jwks !== 'object' || jwks === null || !Array.isArray(jwks.keys) || jwks.keys.length < 1 || jwks.keys.length > 10)
    return '공개키는 카카오 주소(kauth.kakao.com/.well-known/jwks.json)의 내용을 그대로 넣어 주세요.';
  for (const k of jwks.keys as Record<string, unknown>[]) {
    if (typeof k !== 'object' || k === null || k.kty !== 'RSA' || typeof k.kid !== 'string' || typeof k.n !== 'string' || typeof k.e !== 'string')
      return '공개키 형식이 올바르지 않아요 (kty RSA, kid, n, e).';
    let bits = 0;
    try {
      bits = createPublicKey({ key: k as JsonWebKey, format: 'jwk' }).asymmetricKeyDetails?.modulusLength ?? 0;
    } catch {
      bits = 0;
    }
    if (bits < 2048) return `공개키 ${k.kid}를 읽을 수 없어요.`;
  }
  return undefined;
}

/** ID 토큰 검증: 서명(RS256, kid) · iss · aud · exp · iat → 카카오 회원번호(sub) */
export function verifyKakaoIdToken(token: unknown, settings: KakaoSettings, nowSec: number): KakaoResult {
  if (typeof token !== 'string' || token.length > 4096) return { ok: false, reason: 'malformed' };
  const parts = token.split('.');
  if (parts.length !== 3) return { ok: false, reason: 'malformed' };
  const header = part(parts[0]), claims = part(parts[1]);
  if (!header || !claims || header.alg !== 'RS256' || typeof header.kid !== 'string') return { ok: false, reason: 'malformed' };
  const jwk = settings.jwks.keys.find((k) => (k as Record<string, unknown>).kid === header.kid);
  if (!jwk) return { ok: false, reason: 'unknown-key', kid: header.kid.slice(0, 64) };
  let good = false;
  try {
    good = verify('sha256', Buffer.from(`${parts[0]}.${parts[1]}`), createPublicKey({ key: jwk, format: 'jwk' }), Buffer.from(parts[2], 'base64url'));
  } catch {
    good = false;
  }
  if (!good) return { ok: false, reason: 'signature' };
  const aud = Array.isArray(claims.aud) ? claims.aud : [claims.aud];
  if (
    claims.iss !== kakaoIssuer ||
    !aud.some((a) => typeof a === 'string' && settings.appKeys.includes(a)) ||
    typeof claims.exp !== 'number' || claims.exp <= nowSec - skewSec ||
    typeof claims.iat !== 'number' || claims.iat > nowSec + skewSec ||
    typeof claims.sub !== 'string' || !/^[0-9]{1,32}$/.test(claims.sub)
  )
    return { ok: false, reason: 'claims' };
  return { ok: true, subject: claims.sub, nonce: typeof claims.nonce === 'string' ? claims.nonce : undefined };
}
