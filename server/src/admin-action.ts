// admin 액션 (구축 계획서 4-14) — API Gateway의 /admin/... 경로가 여기로 온다. 웹 액션.
// 디폴트 파라미터(암호화, D-027): DB_HOST · DB_PORT · DB_NAME · DB_USER · DB_PASSWORD · ADMIN_SECRET(32자 이상)
//   ADMIN_BOOTSTRAP(16자 이상) — 첫 관리자를 만들 때만 넣고, 만든 뒤 바로 지운다
import { findAdminRoute, handleAdmin } from './admin-api.ts';
import type { Connect } from './api-action.ts';
import { dbErrorReason, errorCode, readDbConfig, withPg } from './db.ts';
import { fail, json, parseRequest, withReceived, type Http } from './http.ts';
import { minSecretLength } from './jwt.ts';

export async function runAdmin(params: Record<string, unknown>, connect: Connect = withPg, now = () => new Date()): Promise<Http> {
  const req = parseRequest(params);
  if (req.method === 'options') return json(200, {});
  const found = findAdminRoute(req);
  if ('statusCode' in found) return withReceived(found, params, req);

  const secret = params.ADMIN_SECRET;
  const { config, missing } = readDbConfig(params);
  if (typeof secret !== 'string' || secret.length < minSecretLength) missing.push('ADMIN_SECRET');
  if (!config || missing.length > 0) {
    console.error('admin: not configured', missing.join(','));
    return fail(500, 'not-configured', '서버 설정이 끝나지 않았어요.');
  }
  const bootstrap = typeof params.ADMIN_BOOTSTRAP === 'string' ? params.ADMIN_BOOTSTRAP : undefined;
  try {
    return await connect(config, (sql) => handleAdmin(req, { sql, secret: secret as string, bootstrap, now }, found));
  } catch (e) {
    console.error('admin: error', req.method, found.route.path, dbErrorReason(e), errorCode(e));
    return fail(503, 'unavailable', '잠시 후 다시 시도해 주세요.');
  }
}

/** Cloud Functions 진입점 */
export function main(params: Record<string, unknown>): Promise<Http> {
  return runAdmin(params);
}
