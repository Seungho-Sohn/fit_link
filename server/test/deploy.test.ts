import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createHmac } from 'node:crypto';
import { crc32, inflateRawSync } from 'node:zlib';
import { runMigrate, updateCode } from '../scripts/deploy.ts';
import { signature, zip, type Fetch } from '../scripts/ncp.ts';

const keys = { accessKey: 'AK', secretKey: 'SK' };

test('서명 — "METHOD uri\\ntimestamp\\naccessKey"를 HMAC-SHA256 → base64', () => {
  const want = createHmac('sha256', 'SK').update('PATCH /api/v3/packages/gymvia/actions/api?platform=VPC\n1700000000000\nAK').digest('base64');
  assert.equal(signature('PATCH', '/api/v3/packages/gymvia/actions/api?platform=VPC', '1700000000000', 'AK', 'SK'), want);
});

test('zip — 파일 이름·CRC·압축 풀기', () => {
  const files = [
    { name: 'index.js', data: Buffer.from('exports.main = () => ({ ok: true });\n'.repeat(50)) },
    { name: 'package.json', data: Buffer.from('{"main":"index.js"}') },
  ];
  const z = zip(files);
  let at = 0;
  for (const f of files) {
    assert.equal(z.readUInt32LE(at), 0x04034b50);
    assert.equal(z.readUInt32LE(at + 14), crc32(f.data));
    const size = z.readUInt32LE(at + 18), nameLen = z.readUInt16LE(at + 26);
    assert.equal(z.subarray(at + 30, at + 30 + nameLen).toString(), f.name);
    const data = inflateRawSync(z.subarray(at + 30 + nameLen, at + 30 + nameLen + size));
    assert.deepEqual(data, f.data);
    at += 30 + nameLen + size;
  }
  assert.equal(z.readUInt32LE(z.length - 22), 0x06054b50);
  assert.equal(z.readUInt16LE(z.length - 22 + 10), 2);
});

/** 가짜 NCP — 요청을 기록하고 차례대로 답한다 */
function fakeNcp(answers: { status: number; body: unknown }[]) {
  const calls: { url: string; method: string; headers: Record<string, string>; body?: string }[] = [];
  const fetchFn: Fetch = async (url, init) => {
    calls.push({ url, ...init });
    const a = answers.shift() ?? { status: 500, body: {} };
    return { status: a.status, text: async () => JSON.stringify(a.body) };
  };
  return { calls, fetchFn };
}

test('코드 올리기 — v3 PATCH(코드만), 암호화 액션은 409로 알려 줌', async () => {
  const ok = fakeNcp([{ status: 200, body: { action: {} } }]);
  assert.deepEqual(await updateCode(keys, 'gymvia', 'api', Buffer.from('zip'), ok.fetchFn), { action: 'api', outcome: 'updated' });
  const c = ok.calls[0];
  assert.equal(c.method, 'PATCH');
  assert.equal(c.url, 'https://kr-cloudfunctions.apigw.ntruss.com/api/v3/packages/gymvia/actions/api?platform=VPC');
  assert.deepEqual(JSON.parse(c.body!), { type: 'WEB', code: { source: Buffer.from('zip').toString('base64'), binary: true, main: 'main' } }); // parameters는 보내지 않음
  assert.equal(c.headers['x-ncp-iam-access-key'], 'AK');
  assert.equal(c.headers['x-ncp-apigw-signature-v2'], signature('PATCH', '/api/v3/packages/gymvia/actions/api?platform=VPC', c.headers['x-ncp-apigw-timestamp'], 'AK', 'SK'));

  const enc = fakeNcp([{ status: 409, body: { error: { errorCode: 'Conflict' } } }]);
  assert.equal((await updateCode(keys, 'gymvia', 'admin', Buffer.from('z'), enc.fetchFn)).outcome, 'encrypted');
  const busy = fakeNcp([{ status: 409, body: { error: { errorCode: 'ConcurrentAccess' } } }]);
  assert.equal((await updateCode(keys, 'gymvia', 'admin', Buffer.from('z'), busy.fetchFn)).outcome, 'failed');
  const auth = fakeNcp([{ status: 401, body: { error: { errorCode: 'Unauthorized' } } }]);
  assert.deepEqual(await updateCode(keys, 'gymvia', 'health', Buffer.from('z'), auth.fetchFn), { action: 'health', outcome: 'failed', detail: '401 Unauthorized' });
  assert.equal(JSON.parse((await (async () => { const m = fakeNcp([{ status: 200, body: {} }]); await updateCode(keys, 'gymvia', 'migrate', Buffer.from('z'), m.fetchFn); return m.calls[0].body!; })())).type, 'BASIC');
});

test('migrate 실행 — 성공 · 60초 넘으면 기록 확인 · 실패 이유', async () => {
  const done = fakeNcp([{ status: 200, body: { activation: { id: 'a'.repeat(32), status: 'SUCCEEDED', result: { ok: true, applied: ['001_init', '002_admin_login'], version: 2, ahead: [] } } } }]);
  const r = await runMigrate(keys, 'gymvia', done.fetchFn, async () => {});
  assert.deepEqual(r, { ok: true, detail: 'DB 버전 2, 이번에 적용 001_init, 002_admin_login' });
  assert.deepEqual(JSON.parse(done.calls[0].body!), { parameters: {} });

  const slow = fakeNcp([
    { status: 200, body: { activation: { id: 'b'.repeat(32), status: 'RUNNING' } } },
    { status: 404, body: { error: { errorCode: 'ActivationNotFound' } } },
    { status: 200, body: { activation: { id: 'b'.repeat(32), status: 'SUCCEEDED', result: { ok: true, applied: [], version: 2, ahead: [] } } } },
  ]);
  assert.equal((await runMigrate(keys, 'gymvia', slow.fetchFn, async () => {})).ok, true);
  assert.match(slow.calls[2].url, /\/api\/v3\/activations\/b{32}\?platform=VPC$/);

  const denied = fakeNcp([{ status: 403, body: { error: { errorCode: '210', message: 'Permission Denied' } } }]);
  assert.deepEqual(await runMigrate(keys, 'gymvia', denied.fetchFn, async () => {}), { ok: false, detail: '실행 요청 실패 403 210 Permission Denied' });
  const need = fakeNcp([{ status: 403, body: { error: { errorCode: 'Forbidden', message: 'no permission', detail: 'Change/invokeAction' } } }]);
  assert.deepEqual(await runMigrate(keys, 'gymvia', need.fetchFn, async () => {}), { ok: false, detail: '실행 요청 실패 403 Forbidden no permission Change/invokeAction' });
  const lost = fakeNcp([
    { status: 404, body: { error: { errorCode: 'ActionNotFound', message: 'The action does not exist.' } } },
    { status: 200, body: { actions: [{ packageName: 'gymvia', name: 'migrate' }, { packageName: 'gymvia', name: 'api' }] } },
    { status: 400, body: { error: { errorCode: 'InvalidParameter' } } },
  ]);
  assert.deepEqual(await runMigrate(keys, 'default', lost.fetchFn, async () => {}), { ok: false, detail: '실행 요청 실패 404 ActionNotFound The action does not exist. · 찾은 곳: gymvia/migrate (VPC) — NCP_FUNCTIONS_PACKAGE를 이 패키지로' });
  assert.match(lost.calls[1].url, /\/api\/v3\/packages\/-\/actions\?platform=VPC&pageSize=100$/);
  const html = fakeNcp([{ status: 403, body: '<html>\n  Forbidden\n</html>' }]);
  assert.deepEqual(await runMigrate(keys, 'gymvia', html.fetchFn, async () => {}), { ok: false, detail: '실행 요청 실패 403 <html> Forbidden </html>' });

  const bad = fakeNcp([{ status: 200, body: { activation: { status: 'SUCCEEDED', result: { ok: false, error: 'password' } } } }]);
  assert.deepEqual(await runMigrate(keys, 'gymvia', bad.fetchFn, async () => {}), { ok: false, detail: 'migrate 실패: password' });
  const crashed = fakeNcp([{ status: 200, body: { activation: { status: 'FAILED', failureTypeCode: 'DEVELOPER' } } }]);
  assert.equal((await runMigrate(keys, 'gymvia', crashed.fetchFn, async () => {})).detail, '실행 상태 FAILED (DEVELOPER)');
});
