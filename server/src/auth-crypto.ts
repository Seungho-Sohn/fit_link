// 관리자 로그인용 암호 도구 — 비밀번호 해시(scrypt), OTP(TOTP, RFC 6238), OTP 비밀 암호화(AES-256-GCM). node:crypto만.
import { createCipheriv, createDecipheriv, createHash, createHmac, randomBytes, scrypt, timingSafeEqual } from 'node:crypto';

/* ---------- 비밀번호 ---------- */

const N = 16384, r = 8, p = 1, keyLen = 32;

const scryptAsync = (password: string, salt: Buffer, n: number, rr: number, pp: number): Promise<Buffer> =>
  new Promise((resolve, reject) => scrypt(password.normalize('NFKC'), salt, keyLen, { N: n, r: rr, p: pp, maxmem: 64 * 1024 * 1024 }, (e, k) => (e ? reject(e) : resolve(k))));

/** 'scrypt$N$r$p$salt$hash' (base64url) */
export async function hashPassword(password: string): Promise<string> {
  const salt = randomBytes(16);
  const key = await scryptAsync(password, salt, N, r, p);
  return ['scrypt', N, r, p, salt.toString('base64url'), key.toString('base64url')].join('$');
}

export async function verifyPassword(password: string, stored: string): Promise<boolean> {
  const parts = stored.split('$');
  if (parts.length !== 6 || parts[0] !== 'scrypt') return false;
  const [n, rr, pp] = parts.slice(1, 4).map(Number);
  const expected = Buffer.from(parts[5], 'base64url');
  const key = await scryptAsync(password, Buffer.from(parts[4], 'base64url'), n, rr, pp);
  return key.length === expected.length && timingSafeEqual(key, expected);
}

/** 비밀번호 규칙: 12~128자 */
export const passwordError = (pw: unknown): string | undefined =>
  typeof pw !== 'string' || pw.length < 12 || pw.length > 128 ? '비밀번호는 12~128자로 정해 주세요.' : undefined;

/* ---------- OTP (Google Authenticator 등, 30초 · 6자리 · SHA1) ---------- */

const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';

export function base32(buf: Buffer): string {
  let bits = 0, value = 0, out = '';
  for (const byte of buf) {
    value = (value << 8) | byte;
    bits += 8;
    while (bits >= 5) {
      out += alphabet[(value >>> (bits - 5)) & 31];
      bits -= 5;
    }
  }
  if (bits > 0) out += alphabet[(value << (5 - bits)) & 31];
  return out;
}

export function hotp(key: Buffer, counter: number, digits = 6): string {
  const msg = Buffer.alloc(8);
  msg.writeBigUInt64BE(BigInt(counter));
  const h = createHmac('sha1', key).update(msg).digest();
  const o = h[h.length - 1] & 0xf;
  return ((h.readUInt32BE(o) & 0x7fffffff) % 10 ** digits).toString().padStart(digits, '0');
}

export const totpStep = (nowSec: number): number => Math.floor(nowSec / 30);

/** 맞는 코드면 그 시간 칸 번호 (앞뒤 30초 허용, 이미 쓴 칸 이후만 — 같은 코드 재사용 막기) */
export function checkTotp(key: Buffer, code: unknown, nowSec: number, lastStep: number | null): number | undefined {
  if (typeof code !== 'string' || !/^\d{6}$/.test(code)) return undefined;
  const cur = totpStep(nowSec);
  for (const s of [cur - 1, cur, cur + 1]) {
    if (lastStep !== null && s <= lastStep) continue;
    const want = Buffer.from(hotp(key, s));
    if (timingSafeEqual(want, Buffer.from(code))) return s;
  }
  return undefined;
}

export const newTotpKey = (): Buffer => randomBytes(20);

export const otpauthUri = (key: Buffer, email: string): string =>
  `otpauth://totp/${encodeURIComponent(`GYMFIND 관리자:${email}`)}?secret=${base32(key)}&issuer=${encodeURIComponent('GYMFIND 관리자')}&algorithm=SHA1&digits=6&period=30`;

/* ---------- OTP 비밀 암호화 (DB에는 암호문만) ---------- */

const encKey = (secret: string) => createHash('sha256').update(`totp:${secret}`).digest();

export function sealSecret(plain: Buffer, secret: string): string {
  const iv = randomBytes(12);
  const c = createCipheriv('aes-256-gcm', encKey(secret), iv);
  const ct = Buffer.concat([c.update(plain), c.final()]);
  return [iv, c.getAuthTag(), ct].map((b) => b.toString('base64url')).join('.');
}

export function openSecret(sealed: string, secret: string): Buffer | undefined {
  const [iv, tag, ct] = sealed.split('.').map((s) => Buffer.from(s, 'base64url'));
  if (!iv || !tag || !ct) return undefined;
  try {
    const d = createDecipheriv('aes-256-gcm', encKey(secret), iv);
    d.setAuthTag(tag);
    return Buffer.concat([d.update(ct), d.final()]);
  } catch {
    return undefined;
  }
}

/** 두 문자열을 같은 시간에 비교 (부트스트랩 값 확인) */
export function sameText(a: string, b: string): boolean {
  const x = createHash('sha256').update(a).digest(), y = createHash('sha256').update(b).digest();
  return timingSafeEqual(x, y);
}
