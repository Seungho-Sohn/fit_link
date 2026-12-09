// API Gateway → Cloud Functions 요청·응답 (NCP Cloud Functions = OpenWhisk 방식 웹 액션)
// 요청: __ow_method · __ow_path · __ow_headers · __ow_query · __ow_body(원문일 때) — JSON 본문은 params에 합쳐져 올 수도 있다.
// 응답: { statusCode, headers, body(문자열) }
export interface Http {
  statusCode: number;
  headers: Record<string, string>;
  body: string;
}

export interface Req {
  method: string; // 소문자
  path: string; // '/gear-reports/steelfit-gangnam/hs-pl-pulldown' (앞에 스테이지 등이 붙어 있을 수 있음)
  query: Record<string, string>;
  headers: Record<string, string>; // 이름은 소문자
  body: Record<string, unknown>;
}

const cors = {
  'Access-Control-Allow-Origin': '*', // 토큰은 Authorization 머리글로만 (쿠키 없음)
  'Access-Control-Allow-Headers': 'Authorization, Content-Type',
  'Access-Control-Allow-Methods': 'GET, POST, PUT, DELETE, OPTIONS',
};

export const json = (statusCode: number, body: unknown): Http => ({
  statusCode,
  headers: { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store', ...cors },
  body: JSON.stringify(body),
});

/** 오류 응답: code(영문, 앱이 구분) + message(한국어, 사람이 읽음) — DB 주소·오류 원문은 넣지 않는다 */
export const fail = (statusCode: number, code: string, message: string): Http => json(statusCode, { code, message });

export class HttpError extends Error {
  readonly status: number;
  readonly code: string;
  constructor(status: number, code: string, message: string) {
    super(message);
    this.status = status;
    this.code = code;
  }
}

const isRecord = (v: unknown): v is Record<string, unknown> => typeof v === 'object' && v !== null && !Array.isArray(v);

function parseBody(raw: unknown): Record<string, unknown> {
  if (typeof raw !== 'string' || raw.trim() === '') return {};
  const tryJson = (s: string) => {
    try {
      const v = JSON.parse(s);
      return isRecord(v) ? v : undefined;
    } catch {
      return undefined;
    }
  };
  return tryJson(raw) ?? tryJson(Buffer.from(raw, 'base64').toString('utf8')) ?? {};
}

/** 액션 params → 요청. 비밀값(디폴트 파라미터)은 body·query에 넣지 않는다 (대문자 이름은 모두 설정값으로 봄). */
export function parseRequest(params: Record<string, unknown>): Req {
  const headers: Record<string, string> = {};
  if (isRecord(params.__ow_headers)) for (const [k, v] of Object.entries(params.__ow_headers)) if (typeof v === 'string') headers[k.toLowerCase()] = v;
  const merged: Record<string, unknown> = {};
  for (const [k, v] of Object.entries(params)) if (!k.startsWith('__ow_') && !/^[A-Z][A-Z0-9_]*$/.test(k)) merged[k] = v;
  const query: Record<string, string> = {};
  if (typeof params.__ow_query === 'string') {
    for (const [k, v] of new URLSearchParams(params.__ow_query)) query[k] = v;
  } else {
    for (const [k, v] of Object.entries(merged)) if (typeof v === 'string' || typeof v === 'number') query[k] = String(v);
  }
  const body = typeof params.__ow_body === 'string' ? parseBody(params.__ow_body) : merged;
  return {
    method: String(params.__ow_method ?? 'get').toLowerCase(),
    path: '/' + String(params.__ow_path ?? '').split('/').filter(Boolean).join('/'),
    query,
    headers,
    body,
  };
}

/** 경로 규칙 '/gear-reports/:gym/:gear' — 요청 경로의 끝부분과 맞으면 변수들 (앞에 스테이지·기본 경로가 붙어도 됨) */
export function matchPath(pattern: string, path: string): Record<string, string> | undefined {
  const p = pattern.split('/').filter(Boolean);
  const s = path.split('/').filter(Boolean);
  if (s.length < p.length) return undefined;
  const tail = s.slice(s.length - p.length);
  const vars: Record<string, string> = {};
  for (let i = 0; i < p.length; i++) {
    if (p[i].startsWith(':')) vars[p[i].slice(1)] = decodeURIComponent(tail[i]);
    else if (p[i] !== tail[i]) return undefined;
  }
  return vars;
}
