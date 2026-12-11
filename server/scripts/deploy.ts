// 함수 배포 (구축 계획서 4-14 사 5단계) — GitHub Actions "NCP 배포"가 실행한다.
//   1) npm run build의 dist/<액션>/ → zip → Cloud Functions v3 PATCH (코드만 바꿈 — 디폴트 파라미터·VPC 연결은 그대로)
//   2) migrate 액션 실행 → DB 표 정의 적용 결과 확인
// 콘솔에서 파라미터를 암호화한 액션은 API로 코드를 바꿀 수 없다(409) → 그 액션은 "콘솔에서 올릴 것"으로 알려 주고 계속한다.
// 사용: node scripts/deploy.ts --package gymvia [--actions health,api,admin,migrate] [--no-code] [--no-migrate]
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { join } from 'node:path';
import { ncpRequest, zip, type Fetch, type NcpKeys } from './ncp.ts';

export const host = 'https://kr-cloudfunctions.apigw.ntruss.com';

/** 액션 종류 (콘솔에서 만든 종류와 같아야 함) */
export const actionTypes: Record<string, 'WEB' | 'BASIC'> = { health: 'WEB', api: 'WEB', admin: 'WEB', migrate: 'BASIC' };

export type CodeResult = { action: string; outcome: 'updated' | 'encrypted' | 'failed'; detail?: string };

const root = fileURLToPath(new URL('..', import.meta.url));

export function actionZip(action: string, dist = join(root, 'dist')): Buffer {
  return zip([
    { name: 'index.js', data: readFileSync(join(dist, action, 'index.js')) },
    { name: 'package.json', data: readFileSync(join(dist, action, 'package.json')) },
  ]);
}

const errorCode = (body: any): string => body?.error?.errorCode ?? body?.errorCode ?? body?.error?.code ?? '';

/** 실패 이유 — 오류 코드와 메시지, 형식을 모르면 응답 앞부분 (NCP 응답에는 키가 들어 있지 않음) */
export function errorDetail(body: any): string {
  const code = errorCode(body);
  const msg = body?.error?.message ?? body?.message ?? '';
  const more = body?.error?.detail ?? body?.error?.details ?? body?.detail ?? body?.details ?? ''; // 403이면 빠진 권한 이름
  const extra = typeof more === 'string' ? more : JSON.stringify(more);
  const text = code || msg || extra ? [code, msg, extra].filter(Boolean).join(' ') : typeof body === 'string' ? body : JSON.stringify(body ?? '');
  return String(text).replace(/\s+/g, ' ').trim().slice(0, 200);
}

export async function updateCode(keys: NcpKeys, pkg: string, action: string, code: Buffer, fetchFn?: Fetch): Promise<CodeResult> {
  const type = actionTypes[action];
  if (!type) return { action, outcome: 'failed', detail: '모르는 액션' };
  const uri = `/api/v3/packages/${encodeURIComponent(pkg)}/actions/${encodeURIComponent(action)}?platform=VPC`;
  const r = await ncpRequest(keys, 'PATCH', host, uri, { type, code: { source: code.toString('base64'), binary: true, main: 'main' } }, fetchFn);
  if (r.status === 200) return { action, outcome: 'updated' };
  const code409 = errorCode(r.body);
  if (r.status === 409 && code409 !== 'ConcurrentAccess') return { action, outcome: 'encrypted', detail: code409 || 'Conflict' };
  return { action, outcome: 'failed', detail: `${r.status} ${errorDetail(r.body)}`.trim() };
}

/** 액션이 없다고 할 때 — 모든 패키지(-)에서 같은 이름을 찾아 "패키지/이름 (플랫폼)"으로 알려 줌 */
export async function whereIs(keys: NcpKeys, name: string, fetchFn?: Fetch): Promise<string> {
  const found: string[] = [];
  const names: string[] = [];
  for (const platform of ['VPC', 'CLASSIC']) {
    const r = await ncpRequest(keys, 'GET', host, `/api/v3/packages/-/actions?platform=${platform}&pageSize=100`, undefined, fetchFn);
    if (r.status !== 200) continue;
    const list: any[] = (r.body?.actions ?? r.body?.content ?? r.body?.actionList ?? (Array.isArray(r.body) ? r.body : [])) as any[];
    for (const a of list) {
      const label = `${a?.packageName ?? '?'}/${a?.name ?? a?.actionName ?? '?'} (${platform})`;
      names.push(label);
      if ((a?.name ?? a?.actionName) === name) found.push(label);
    }
  }
  if (found.length) return `찾은 곳: ${found.join(', ')} — NCP_FUNCTIONS_PACKAGE를 이 패키지로`;
  return names.length ? `'${name}' 없음. 있는 액션: ${names.slice(0, 20).join(', ')}` : '액션 목록을 못 읽음';
}

export type MigrateCheck = { ok: boolean; detail: string };

/** migrate 액션 실행 → 결과 {ok:true, applied, version} 확인 (60초 넘게 걸리면 실행 기록을 10초마다 확인) */
export async function runMigrate(keys: NcpKeys, pkg: string, fetchFn?: Fetch, wait = (ms: number) => new Promise((r) => setTimeout(r, ms))): Promise<MigrateCheck> {
  const r = await ncpRequest(keys, 'POST', host, `/api/v3/packages/${encodeURIComponent(pkg)}/actions/migrate/invoke?platform=VPC`, { parameters: {} }, fetchFn);
  if (r.status === 404) return { ok: false, detail: `실행 요청 실패 404 ${errorDetail(r.body)} · ${await whereIs(keys, 'migrate', fetchFn)}` };
  if (r.status !== 200) return { ok: false, detail: `실행 요청 실패 ${r.status} ${errorDetail(r.body)}`.trim() };
  let act = r.body?.activation;
  for (let i = 0; act?.status === 'RUNNING' && i < 18; i++) {
    await wait(10_000);
    const g = await ncpRequest(keys, 'GET', host, `/api/v3/activations/${act.id}?platform=VPC`, undefined, fetchFn);
    if (g.status === 200) act = g.body?.activation;
  }
  if (act?.status !== 'SUCCEEDED') return { ok: false, detail: `실행 상태 ${act?.status ?? '알 수 없음'}${act?.failureTypeCode ? ` (${act.failureTypeCode})` : ''}` };
  const result = typeof act.result === 'string' ? JSON.parse(act.result) : act.result;
  if (result?.ok !== true) return { ok: false, detail: `migrate 실패: ${result?.error ?? '알 수 없음'}${result?.migration ? ` · ${result.migration}` : ''}` };
  return { ok: true, detail: `DB 버전 ${result.version}, 이번에 적용 ${result.applied?.length ? result.applied.join(', ') : '없음'}${result.ahead?.length ? ` · DB가 더 새로움: ${result.ahead.join(', ')}` : ''}` };
}

function arg(name: string): string | undefined {
  const i = process.argv.indexOf(`--${name}`);
  return i > 0 ? process.argv[i + 1] : undefined;
}

async function cli() {
  const keys = { accessKey: process.env.NCP_ACCESS_KEY ?? '', secretKey: process.env.NCP_SECRET_KEY ?? '' };
  if (!keys.accessKey || !keys.secretKey) {
    console.error('NCP_ACCESS_KEY · NCP_SECRET_KEY가 없어요 (GitHub Secrets).');
    process.exit(1);
  }
  const pkg = arg('package') ?? 'gymvia';
  const actions = (arg('actions') ?? 'health,api,admin,migrate').split(',').filter(Boolean);
  let failed = false;
  const summary: string[] = [];

  if (!process.argv.includes('--no-code')) {
    for (const a of actions) {
      const r = await updateCode(keys, pkg, a, actionZip(a));
      const line =
        r.outcome === 'updated'
          ? `✅ ${a}: 코드 올림`
          : r.outcome === 'encrypted'
            ? `⚠️ ${a}: 파라미터가 암호화된 액션이라 API로 바꿀 수 없음 — 결과물 gymvia-function-${a}를 콘솔에서 올려 주세요`
            : `❌ ${a}: 실패 (${r.detail})`;
      if (r.outcome === 'failed') failed = true;
      summary.push(line);
      console.log(line);
    }
  }
  if (!failed && !process.argv.includes('--no-migrate')) {
    const m = await runMigrate(keys, pkg);
    const line = m.ok ? `✅ migrate: ${m.detail}` : `❌ migrate: ${m.detail}`;
    if (!m.ok) failed = true;
    summary.push(line);
    console.log(line);
  }
  if (process.env.GITHUB_STEP_SUMMARY) {
    const { appendFileSync } = await import('node:fs');
    appendFileSync(process.env.GITHUB_STEP_SUMMARY, `### 함수 배포 (${pkg})\n\n${summary.map((s) => `- ${s}`).join('\n')}\n`);
  }
  process.exit(failed ? 1 : 0);
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) await cli();
