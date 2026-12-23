// 관리자 웹 배포 뒤 Global Edge Purge (scripts/purge.ts)
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { purgeAdmin } from '../scripts/purge.ts';
import type { Fetch } from '../scripts/ncp.ts';

const keys = { accessKey: 'AK', secretKey: 'SK' };
const domain = 'admin123.edge.naverncp.com';

function fake(routes: Record<string, { status?: number; body: unknown }>) {
  const calls: { method: string; url: string; headers: Record<string, string>; body?: string }[] = [];
  const f: Fetch = async (url, init) => {
    calls.push({ url, ...init });
    const r = routes[`${init.method} ${url.replace('https://edge.apigw.ntruss.com', '')}`];
    return { status: r?.status ?? (r ? 200 : 404), text: async () => JSON.stringify(r?.body ?? { code: '9999', message: 'no route' }) };
  };
  return { f, calls };
}

test('주소로 엣지를 찾아 전체 Purge 요청 — 서명 헤더, 키는 본문에 없음', async () => {
  const { f, calls } = fake({
    'GET /api/v1/profiles': { body: { code: '0000', result: [{ id: 1 }, { id: 2 }] } },
    'GET /api/v1/profiles/1/cdn-edges': { body: { code: '0000', result: [{ id: 10, domainName: 'other.edge.naverncp.com' }] } },
    'GET /api/v1/profiles/2/cdn-edges': { body: { code: '0000', result: [{ id: 20, domainName: domain }] } },
    'POST /api/v1/purge': { body: { code: '0000', message: 'Success', result: [3721] } },
  });
  const r = await purgeAdmin(keys, `https://${domain}/index.html`, undefined, f);
  assert.deepEqual(r, { ok: true, edgeId: 20, requestIds: [3721] });
  const purge = calls.at(-1)!;
  assert.deepEqual(JSON.parse(purge.body!), { edgeId: 20, purgeType: 'ALL' });
  assert.equal(purge.headers['x-ncp-iam-access-key'], 'AK');
  assert.ok(purge.headers['x-ncp-apigw-signature-v2']);
  assert.ok(!JSON.stringify(calls).includes('SK'));
});

test('엣지 아이디를 주면 찾지 않고 바로 · 권한이 없으면 이유를 돌려줌', async () => {
  const ok = fake({ 'POST /api/v1/purge': { body: { code: '0000', result: [1] } } });
  assert.deepEqual(await purgeAdmin(keys, '', 77, ok.f), { ok: true, edgeId: 77, requestIds: [1] });
  assert.equal(ok.calls.length, 1);

  const denied = fake({ 'GET /api/v1/profiles': { status: 403, body: { code: '0032', message: '허용되지 않은 요청입니다.' } } });
  const r = await purgeAdmin(keys, domain, undefined, denied.f);
  assert.equal(r.ok, false);
  assert.match(JSON.stringify(r), /403 0032 허용되지 않은 요청입니다/);

  const none = fake({ 'GET /api/v1/profiles': { body: { code: '0000', result: [] } } });
  assert.match(JSON.stringify(await purgeAdmin(keys, domain, undefined, none.f)), /찾지 못했어요/);
});
