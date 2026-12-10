// api 액션 (구축 계획서 4-14) — API Gateway의 앱용 경로가 모두 여기로 온다. 웹 액션.
// 디폴트 파라미터(암호화, D-027): DB_HOST · DB_PORT · DB_NAME · DB_USER · DB_PASSWORD · JWT_SECRET
import { handle, findRoute } from './app-api.ts';
import { dbErrorReason, errorCode, readDbConfig, withPg, type DbConfig } from './db.ts';
import { fail, json, parseRequest, withReceived, type Http } from './http.ts';
import { minSecretLength } from './jwt.ts';
import type { Sql } from './sql.ts';

export type Connect = <T>(config: DbConfig, work: (sql: Sql) => Promise<T>) => Promise<T>;

export async function runApi(params: Record<string, unknown>, connect: Connect = withPg, now = () => new Date()): Promise<Http> {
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
    return await connect(config, (sql) => handle(req, { sql, secret: secret as string, now }, found));
  } catch (e) {
    const reason = dbErrorReason(e);
    console.error('api: error', req.method, found.route.path, reason, errorCode(e));
    return fail(503, 'unavailable', '잠시 후 다시 시도해 주세요.');
  }
}

/** Cloud Functions 진입점 */
export function main(params: Record<string, unknown>): Promise<Http> {
  return runApi(params);
}
