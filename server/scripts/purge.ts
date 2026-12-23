// 관리자 웹을 올린 뒤 Global Edge 캐시 비우기 (Purge) — GitHub Actions "NCP 배포"의 관리자 웹 작업이 실행한다.
// Edge는 압축(gzip)본을 따로 저장해, 새 파일을 올려도 예전 화면이 나오던 문제(2026-12-21) → 올릴 때마다 전체 Purge.
//   1) 엣지 찾기: GET /api/v1/profiles → GET /api/v1/profiles/{id}/cdn-edges 중 domainName이 관리자 웹 주소인 것 (EDGE_ID를 주면 그대로)
//   2) POST /api/v1/purge {edgeId, purgeType: 'ALL'} → 퍼지 요청 아이디
// 인증키는 NCP_ACCESS_KEY · NCP_SECRET_KEY (gymvia-deploy 서브 계정, Global Edge 권한 NCP_GLOBAL_EDGE_MANAGER 필요) — 출력에 남기지 않는다.
// 사용: node scripts/purge.ts --domain xxxx.edge.naverncp.com [--edge 12345]
import { fileURLToPath } from 'node:url';
import { ncpRequest, type Fetch, type NcpKeys } from './ncp.ts';
import { errorDetail } from './deploy.ts';

export const host = 'https://edge.apigw.ntruss.com';

export type PurgeResult = { ok: true; edgeId: number; requestIds: unknown[] } | { ok: false; step: 'find' | 'purge'; detail: string };

const list = (body: any): any[] => (Array.isArray(body?.result) ? body.result : []);
/** Global Edge 오류는 맨 위 code·message (예: 0032 허용되지 않은 요청 = 권한 없음) */
const why = (status: number, body: any) => [status, typeof body?.code === 'string' ? body.code : '', errorDetail(body)].filter(Boolean).join(' ');
const failed = (status: number, body: any) => status < 200 || status >= 300 || (body?.code !== undefined && body.code !== '0000');

/** 관리자 웹 주소(domainName)로 엣지 아이디 찾기 */
export async function findEdge(keys: NcpKeys, domain: string, fetchFn?: Fetch): Promise<number | string> {
  const want = domain.replace(/^https?:\/\//, '').replace(/\/.*$/, '').toLowerCase();
  const p = await ncpRequest(keys, 'GET', host, '/api/v1/profiles', undefined, fetchFn);
  if (failed(p.status, p.body)) return `프로필 목록 ${why(p.status, p.body)}`;
  for (const profile of list(p.body)) {
    const e = await ncpRequest(keys, 'GET', host, `/api/v1/profiles/${profile.id}/cdn-edges`, undefined, fetchFn);
    if (failed(e.status, e.body)) return `엣지 목록 ${why(e.status, e.body)}`;
    const edge = list(e.body).find((x) => String(x.domainName ?? '').toLowerCase() === want);
    if (edge) return Number(edge.id);
  }
  return `주소가 ${want}인 엣지를 찾지 못했어요`;
}

export async function purgeAdmin(keys: NcpKeys, domain: string, edge?: number, fetchFn?: Fetch): Promise<PurgeResult> {
  const id = edge ?? (await findEdge(keys, domain, fetchFn));
  if (typeof id === 'string') return { ok: false, step: 'find', detail: id };
  const r = await ncpRequest(keys, 'POST', host, '/api/v1/purge', { edgeId: id, purgeType: 'ALL' }, fetchFn);
  if (failed(r.status, r.body)) return { ok: false, step: 'purge', detail: why(r.status, r.body) };
  return { ok: true, edgeId: id, requestIds: list(r.body) };
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const arg = (name: string) => {
    const i = process.argv.indexOf(name);
    return i > 0 ? process.argv[i + 1] : undefined;
  };
  const domain = arg('--domain') ?? '';
  const edge = arg('--edge') ? Number(arg('--edge')) : undefined;
  const keys = { accessKey: process.env.NCP_ACCESS_KEY ?? '', secretKey: process.env.NCP_SECRET_KEY ?? '' };
  if (!keys.accessKey || !keys.secretKey || (!domain && !edge)) {
    console.error('NCP_ACCESS_KEY · NCP_SECRET_KEY와 --domain(또는 --edge)이 필요해요.');
    process.exit(1);
  }
  const r = await purgeAdmin(keys, domain, edge);
  const summary = process.env.GITHUB_STEP_SUMMARY;
  const line = r.ok
    ? `### Global Edge Purge 요청함 — 엣지 ${r.edgeId}, 요청 ${r.requestIds.join(', ') || '-'} (전체 Purge, 반영까지 몇 분 걸릴 수 있음)`
    : `### Global Edge Purge 실패 (${r.step === 'find' ? '엣지 찾기' : 'Purge 요청'}: ${r.detail}) — 콘솔 Global Edge → Purge 수행으로 직접 비워 주세요`;
  console.log(line);
  if (summary) {
    const { appendFileSync } = await import('node:fs');
    appendFileSync(summary, line + '\n');
  }
  process.exit(r.ok ? 0 : 1);
}
