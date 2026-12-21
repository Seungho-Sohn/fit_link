// FCM HTTP v1 보내기 (D-037) — 서비스 계정으로 OAuth 토큰을 받아 기기 토큰마다 한 번씩 보낸다.
// 함수(VPC)는 인터넷에 직접 못 나가서(2026-12-11 확인) API Gateway의 HTTP(S) 프록시 주소를 쓴다 (FCM_SEND_URL · FCM_TOKEN_URL).
import { createSign } from 'node:crypto';

export interface ServiceAccount {
  projectId: string;
  clientEmail: string;
  privateKey: string;
}

export interface FcmEnv {
  account: ServiceAccount;
  sendUrl: string; // {project} 자리에 프로젝트 ID
  tokenUrl: string;
  gatewayKey?: string; // 게이트웨이 API에 API Key를 켰을 때
  fetch: typeof fetch;
  timeoutMs?: number;
}

export const googleTokenUrl = 'https://oauth2.googleapis.com/token';
export const googleSendUrl = 'https://fcm.googleapis.com/v1/projects/{project}/messages:send';
const scope = 'https://www.googleapis.com/auth/firebase.messaging';

/** 서비스 계정 JSON(그대로 또는 base64) → 필요한 세 값. 틀리면 undefined (값은 로그에 남기지 않음) */
export function parseServiceAccount(raw: unknown): ServiceAccount | undefined {
  if (typeof raw !== 'string' || raw.trim() === '') return undefined;
  let text = raw.trim();
  if (!text.startsWith('{')) {
    try {
      text = Buffer.from(text, 'base64').toString('utf8');
    } catch {
      return undefined;
    }
  }
  try {
    const j = JSON.parse(text) as Record<string, unknown>;
    const projectId = j.project_id, clientEmail = j.client_email, privateKey = j.private_key;
    if (typeof projectId !== 'string' || typeof clientEmail !== 'string' || typeof privateKey !== 'string' || !privateKey.includes('PRIVATE KEY')) return undefined;
    return { projectId, clientEmail, privateKey };
  } catch {
    return undefined;
  }
}

const b64url = (b: Buffer | string) => Buffer.from(b).toString('base64url');

/** 서비스 계정으로 서명한 JWT (aud는 항상 구글 토큰 주소 — 프록시를 거쳐도 같음) */
export function signAssertion(a: ServiceAccount, nowSec: number): string {
  const head = b64url(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const body = b64url(JSON.stringify({ iss: a.clientEmail, scope, aud: googleTokenUrl, iat: nowSec, exp: nowSec + 3600 }));
  const s = createSign('RSA-SHA256');
  s.update(`${head}.${body}`);
  return `${head}.${body}.${b64url(s.sign(a.privateKey))}`;
}

export class FcmError extends Error {
  readonly reason: string;
  readonly status: number;
  constructor(reason: string, status = 0) {
    super(reason);
    this.reason = reason;
    this.status = status;
  }
}

let cached: { key: string; token: string; until: number } | undefined; // 따뜻한 컨테이너에서는 다시 씀

export function resetFcmCache() {
  cached = undefined;
}

function headers(env: FcmEnv, extra: Record<string, string>) {
  return { ...extra, ...(env.gatewayKey ? { 'x-ncp-apigw-api-key': env.gatewayKey } : {}) };
}

async function call(env: FcmEnv, url: string, init: RequestInit): Promise<Response> {
  try {
    return await env.fetch(url, { ...init, signal: AbortSignal.timeout(env.timeoutMs ?? 10_000) });
  } catch (e) {
    throw new FcmError(e instanceof Error && e.name === 'TimeoutError' ? 'timeout' : 'network');
  }
}

export async function accessToken(env: FcmEnv, now: Date): Promise<string> {
  const key = env.account.clientEmail;
  if (cached && cached.key === key && cached.until > now.getTime()) return cached.token;
  const assertion = signAssertion(env.account, Math.floor(now.getTime() / 1000));
  const res = await call(env, env.tokenUrl, {
    method: 'POST',
    headers: headers(env, { 'Content-Type': 'application/x-www-form-urlencoded' }),
    body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion }).toString(),
  });
  const j = (await res.json().catch(() => ({}))) as Record<string, unknown>;
  if (!res.ok || typeof j.access_token !== 'string') throw new FcmError(`token-${res.status}`, res.status);
  const ttl = typeof j.expires_in === 'number' ? j.expires_in : 3600;
  cached = { key, token: j.access_token, until: now.getTime() + (ttl - 120) * 1000 };
  return j.access_token;
}

export interface PushMessage {
  id: number;
  kind: string;
  title: string;
  body: string;
  target: string;
}

/** 'ok' · 'invalid-token'(지워야 할 토큰) · 'retry'(나중에 다시) */
export type SendResult = 'ok' | 'invalid-token' | 'retry';

export async function sendOne(env: FcmEnv, token: string, m: PushMessage, now: Date): Promise<SendResult> {
  const url = env.sendUrl.replace('{project}', encodeURIComponent(env.account.projectId));
  const payload = {
    message: {
      token,
      notification: { title: m.title, body: m.body },
      data: { id: String(m.id), kind: m.kind, target: m.target },
      android: { priority: 'high', notification: { channel_id: 'gymvia_push' } },
    },
  };
  for (let i = 0; i < 2; i++) {
    const at = await accessToken(env, now);
    const res = await call(env, url, { method: 'POST', headers: headers(env, { 'Content-Type': 'application/json', Authorization: `Bearer ${at}` }), body: JSON.stringify(payload) });
    if (res.ok) return 'ok';
    const j = (await res.json().catch(() => ({}))) as { error?: { status?: string; details?: { errorCode?: string }[] } };
    const code = j.error?.details?.find((d) => d.errorCode)?.errorCode ?? j.error?.status ?? '';
    if (res.status === 401 && i === 0) {
      cached = undefined; // 토큰 만료 → 한 번 다시
      continue;
    }
    if (res.status === 404 || code === 'UNREGISTERED' || (res.status === 400 && code === 'INVALID_ARGUMENT')) return 'invalid-token';
    if (res.status === 429 || res.status >= 500) return 'retry';
    throw new FcmError(`send-${res.status}${code ? `-${code}` : ''}`, res.status); // 설정 문제 (권한·프로젝트) — 이번 실행 멈춤
  }
  return 'retry';
}
