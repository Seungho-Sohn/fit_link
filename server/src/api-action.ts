// api 액션 (구축 계획서 4-14) — API Gateway의 앱용 경로가 모두 여기로 온다. 웹 액션.
// 디폴트 파라미터(암호화, D-027): DB_HOST · DB_PORT · DB_NAME · DB_USER · DB_PASSWORD · JWT_SECRET
// N6 AI (없으면 AI만 'ai-not-ready'): CLOVA_CHAT_URL · CLOVA_API_KEY · (CLOVA_GW_KEY) · OCR_URL · OCR_SECRET
// 기구 사진 판단 서버 (선택, 2026-12-26~): GEAR_AI_URL · GEAR_AI_KEY — 있으면 /ai/gear가 HCX-005 대신 이 서버를 씀
import type { AiEnv } from './ai.ts';
import { handle, findRoute } from './app-api.ts';
import { errorCode, errorTag, readDbConfig, withPg, type DbConfig } from './db.ts';
import { fail, json, parseRequest, withReceived, type Http } from './http.ts';
import { minSecretLength } from './jwt.ts';
import type { Sql } from './sql.ts';

export type Connect = <T>(config: DbConfig, work: (sql: Sql) => Promise<T>) => Promise<T>;

const str = (v: unknown) => (typeof v === 'string' && v.trim() !== '' ? v.trim() : undefined);

/** AI 설정값 → AiEnv (하나도 없으면 undefined) */
export function readAiEnv(params: Record<string, unknown>, fetcher: typeof fetch = fetch): AiEnv | undefined {
  const env: AiEnv = {
    chatUrl: str(params.CLOVA_CHAT_URL),
    apiKey: str(params.CLOVA_API_KEY),
    gatewayKey: str(params.CLOVA_GW_KEY),
    ocrUrl: str(params.OCR_URL),
    ocrSecret: str(params.OCR_SECRET),
    gearUrl: str(params.GEAR_AI_URL),
    gearKey: str(params.GEAR_AI_KEY),
    fetch: fetcher,
  };
  return env.chatUrl || env.apiKey || env.ocrUrl || env.ocrSecret || env.gearUrl ? env : undefined;
}

export async function runApi(params: Record<string, unknown>, connect: Connect = withPg, now = () => new Date(), fetcher: typeof fetch = fetch): Promise<Http> {
  const req = parseRequest(params);
  if (req.method === 'options') return json(200, {}); // CORS 사전 확인 (웹 데모)
  const found = findRoute(req);
  if ('statusCode' in found) return withReceived(found, params, req);

  const secret = params.JWT_SECRET;
  const { config, missing } = readDbConfig(params);
  if (typeof secret !== 'string' || secret.length < minSecretLength) missing.push('JWT_SECRET');
  if (!config || missing.length > 0) {
    console.error('api: not configured', missing.join(','));
    return fail(500, 'not-configured', '서버 설정이 끝나지 않았어요.');
  }
  try {
    return await connect(config, (sql) => handle(req, { sql, secret: secret as string, now, ai: readAiEnv(params, fetcher) }, found));
  } catch (e) {
    const reason = errorTag(e);
    console.error('api: error', req.method, found.route.path, reason, errorCode(e));
    // 원인 코드만 함께 (콘솔에서 로그를 보기 어려워서 — 2026-12-14 장애 때 추가)
    return json(503, { code: 'unavailable', message: '잠시 후 다시 시도해 주세요.', reason });
  }
}

/** Cloud Functions 진입점 */
export function main(params: Record<string, unknown>): Promise<Http> {
  return runApi(params);
}
