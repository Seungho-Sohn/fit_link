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

// CORS 머리글은 API Gateway의 CORS 설정이 붙인다 (사전 요청 OPTIONS도 게이트웨이가 답함).
// 함수도 붙이면 Access-Control-Allow-Origin이 두 번 가서 브라우저가 응답을 버린다 ("서버에 연결할 수 없어요", 2026-12-11 확인).
// 토큰은 Authorization 머리글로만 보낸다 (쿠키 없음) — 게이트웨이의 허용 출처는 *로 둬도 된다.

export const json = (statusCode: number, body: unknown): Http => ({
  statusCode,
  headers: { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' },
  body: JSON.stringify(body),
});

/** 오류 응답: code(영문, 앱이 구분) + message(한국어, 사람이 읽음) — DB 주소·오류 원문은 넣지 않는다 */
export const fail = (statusCode: number, code: string, message: string, reason?: string): Http =>
  json(statusCode, reason ? { code, message, reason } : { code, message });

export class HttpError extends Error {
  readonly status: number;
  readonly code: string;
  /** 원인 코드만 (원문·키 없음) — 예: AI 실패 'http-400:40063' */
  readonly reason?: string;
  constructor(status: number, code: string, message: string, reason?: string) {
    super(message);
    this.status = status;
    this.code = code;
    this.reason = reason;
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
  // NCP API Gateway(Cloud Functions 연결)는 요청 주소를 넘겨주지 않는다(__ow_path가 비어 있음, 2026-12-10 확인).
  // 그래서 부르는 쪽이 주소를 머리글 X-Gymvia-Path에 담아 보낸다 (브라우저 시험은 ?_path=).
  // 어느 함수로 갈지는 API Gateway 리소스가 정하므로, 이 값은 그 함수 안의 경로만 고른다.
  // (__ow_path는 빈 값이 아니라 '/' 한 글자로 온다 — 정리한 뒤 비었으면 없는 것으로 본다)
  const owPath = String(params.__ow_path ?? '').split('/').filter(Boolean).join('/');
  const given = owPath || headers['x-gymvia-path'] || query._path || '';
  delete query._path;
  delete body._path;
  return {
    method: String(params.__ow_method ?? 'get').toLowerCase(),
    path: '/' + given.split('?')[0].split('/').filter(Boolean).join('/'),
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

/* ---------- 경로표 ---------- */

export type Handler<D> = (req: Req, vars: Record<string, string>, deps: D) => Promise<Http>;
export interface Route<D> {
  method: string;
  path: string;
  handler: Handler<D>;
}
export type Found<D> = { route: Route<D>; vars: Record<string, string> };

/** 경로에 맞는 처리 (DB 연결 전에 판단). 끝부분으로 맞추므로 경로표는 긴 것부터. */
export function findIn<D>(routes: Route<D>[], req: Req): Found<D> | Http {
  let pathMatched = false;
  for (const route of routes) {
    const vars = matchPath(route.path, req.path);
    if (!vars) continue;
    if (route.method === req.method) return { route, vars };
    pathMatched = true;
  }
  return pathMatched ? fail(405, 'method-not-allowed', '이 주소에서는 지원하지 않는 요청이에요.') : fail(404, 'not-found', '없는 주소예요.');
}

/** 처리 실행 — HttpError는 {code, message} 응답으로, 그 밖의 오류는 위로 (액션이 503으로) */
export async function run<D>(found: Found<D> | Http, req: Req, deps: D): Promise<Http> {
  if ('statusCode' in found) return found;
  try {
    return await found.route.handler(req, found.vars, deps);
  } catch (e) {
    if (e instanceof HttpError) return fail(e.status, e.code, e.message, e.reason);
    throw e;
  }
}

/**
 * 경로를 못 찾았을 때(404·405) 받은 모양을 함께 알려 준다 — 배포한 API Gateway가 경로를 어떤 칸으로 넘기는지 확인용.
 * 값은 넣지 않는다: 경로·메서드와 칸 이름만 (대문자 이름 = 디폴트 파라미터(비밀값)는 이름도 빼고, 머리글은 이름만).
 */
export function withReceived(res: Http, params: Record<string, unknown>, req: Req): Http {
  if (res.statusCode !== 404 && res.statusCode !== 405) return res;
  const body = JSON.parse(res.body) as Record<string, unknown>;
  body.received = {
    router: 3, // 이 판단 코드의 판 (올린 파일이 새 것인지 확인용)
    method: req.method,
    path: req.path,
    params: Object.keys(params).filter((k) => !/^[A-Z][A-Z0-9_]*$/.test(k)).sort(),
    headers: Object.keys(req.headers).sort(),
  };
  return { ...res, body: JSON.stringify(body) };
}
