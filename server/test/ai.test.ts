import { test } from 'node:test';
import assert from 'node:assert/strict';
import { handleAdmin, type AdminDeps } from '../src/admin-api.ts';
import { defaultAiSettings, gearFromClasses, gearMessages, kstDay, parseAiSettings, parseGear, parseInbody, plainText, type AiEnv } from '../src/ai.ts';
import { readAiEnv, runApi } from '../src/api-action.ts';
import { handle, type Deps } from '../src/app-api.ts';
import type { Req } from '../src/http.ts';
import { signJwt } from '../src/jwt.ts';
import { migrate } from '../src/migrate.ts';
import { migrationFiles } from '../src/migrations.gen.ts';
import { freshDb } from './support/db.ts';

const secret = 'test-secret-0123456789-abcdefghijklmnop';
const adminSecret = 'admin-secret-0123456789-abcdefghijklmn';
const t0 = new Date('2026-12-14T03:00:00Z'); // 한국 12:00
const image = 'A'.repeat(400);

const words = (s: string) => s.split(/\s+/).filter(Boolean).map((text) => ({ text, lineBreak: false }));

test('인바디 결과지 글자 → 체중·골격근량·체지방률 (표준 범위·체중조절은 건너뜀)', () => {
  const sheet = words(`InBody 체성분분석 체중 (kg) 72.3 (55.0~74.4) 골격근량 (kg) 33.1 ( 27.0~33.0 ) 체지방량 15.2
    체지방률 (%) 21.0 (10.0~20.0) 체중조절 목표체중 68.0 체중조절 -4.3`);
  assert.deepEqual(parseInbody(sheet), { weight: 72.3, muscle: 33.1, fatPct: 21 });
  assert.deepEqual(parseInbody(words('Weight 80.5kg SMM 35.2kg PBF 18.4%')), { weight: 80.5, muscle: 35.2, fatPct: 18.4 });
  // 실제 OCR(2026-12-15): 값과 범위가 붙어 읽힘 → 다음 칸 값을 가져오면 안 됨
  assert.deepEqual(parseInbody(words('체중 (kg) 72.3(55.0~74.4) 골격근량 (kg) 33.1(27.0~33.0) 체지방률 (%) 21.0(10.0~20.0)')), { weight: 72.3, muscle: 33.1, fatPct: 21 });
  assert.deepEqual(parseInbody(words('체중 (kg) 골격근량 33.1')), { weight: null, muscle: 33.1, fatPct: null }); // 체중 칸이 비면 옆 칸 값을 쓰지 않음
  // OCR이 이름표·단위·값을 한 조각으로 읽는 경우
  assert.deepEqual(parseInbody(words('체중(kg)72.3(55.0~74.4) 골격근량(kg)33.1 체지방률(%)21.0')), { weight: 72.3, muscle: 33.1, fatPct: 21 });
  assert.deepEqual(parseInbody(words('체중(kg) 72.3kg(55.0~74.4) 골격근량 (kg) 33.1')), { weight: 72.3, muscle: 33.1, fatPct: null });
  assert.deepEqual(parseInbody(words('체중72.3 골격근량 없음')), { weight: 72.3, muscle: null, fatPct: null });
  assert.deepEqual(parseInbody(words('체중 999 체지방률 1')), { weight: null, muscle: null, fatPct: null }); // 말이 안 되는 값
  assert.deepEqual(parseInbody([]), { weight: null, muscle: null, fatPct: null });

  // 실제 OCR(2026-12-15): 표를 열 순서로 읽음 — 이름표들이 먼저, 값들이 나중. 위치(같은 줄 오른쪽)로 찾는다.
  const at = (text: string, x: number, y: number) => ({ text, lineBreak: false, box: { x1: x, x2: x + 80, y1: y, y2: y + 40 } });
  const table = [
    at('체성분', 30, 30), at('분석', 150, 30),
    at('체중', 30, 120), at('(kg)', 120, 120), at('골격근량', 30, 210), at('(kg)', 190, 210), at('체지방률', 30, 300), at('(%)', 190, 300),
    at('72.3', 400, 122), at('(55.0~74.4)', 560, 121), at('33.1', 400, 212), at('(27.0~33.0)', 560, 211), at('21.0', 400, 302),
  ];
  assert.deepEqual(parseInbody(table), { weight: 72.3, muscle: 33.1, fatPct: 21 });
});

test('기구 답 해석 — 종류 → 그 종류 기구, 보이는 브랜드 먼저 · 기타·이상한 답은 후보 없음', () => {
  const g = (id: string, brand: string, category: string) => ({ id, brand, name_ko: id, category });
  const gear = [g('hs-pl-pulldown', 'Hammer Strength', '랫풀다운'), g('lf-ins-pulldown', 'Life Fitness', '랫풀다운'), g('cybex-pulldown', 'Cybex', '랫풀다운'), g('newtech-pulldown', '뉴텍', '랫풀다운'), g('hs-pl-chest', 'Hammer Strength', '체스트 프레스')];
  assert.deepEqual(parseGear('답: {"category":"랫풀다운","brand":"Life Fitness","confidence":0.8}', gear), {
    category: '랫풀다운', brand: 'Life Fitness',
    candidates: [{ id: 'lf-ins-pulldown', confidence: 0.8 }, { id: 'cybex-pulldown', confidence: 0.48 }, { id: 'hs-pl-pulldown', confidence: 0.48 }],
  });
  assert.equal(parseGear('{"category":"랫풀다운","brand":"해머스트렝스","confidence":0.9}', gear).candidates[0].id, 'hs-pl-pulldown'); // 한글 브랜드
  assert.equal(parseGear('{"category":"랫풀다운","brand":"HAMMER STRENGTH","confidence":0.9}', gear).candidates[0].id, 'hs-pl-pulldown');
  assert.deepEqual(parseGear('{"category":"체스트프레스","brand":"","confidence":2}', gear).candidates, [{ id: 'hs-pl-chest', confidence: 0.6 }]); // 띄어쓰기 달라도, 브랜드 모르면 낮춤
  assert.deepEqual(parseGear('{"category":"기타","brand":"","confidence":0.9}', gear), { category: null, brand: '', candidates: [] });
  const text = (gearMessages({ data: 'x', format: 'jpg' }, [...gear, g('hs-pl-low-row', 'Hammer Strength', '로우')])[0].content as { type: string; text?: string }[])[1].text ?? '';
  assert.match(text, /- 로우: .*기계 팔이 위로 솟아 있어도 손잡이가 가슴 앞이면 로우/);
  // 브랜드는 알려진 것만 — 안내문·지어낸 이름은 버림, 카탈로그 밖의 흔한 브랜드는 이름만 남김
  for (const junk of ['빈칸', '해당 정보가 이미지에 포함되어 있지 않습니다', '보이지 않음', 'ACME Gym', '포커스']) {
    assert.equal(parseGear(`{"category":"랫풀다운","brand":"${junk}","confidence":0.9}`, gear).brand, '', junk);
  }
  assert.equal(parseGear('{"category":"레그 프레스","brand":"TECHNOGYM","confidence":0.9}', gear).brand, 'Technogym');
  assert.equal(parseGear('{"category":"랫풀다운","brand":"Hammer Strength Select","confidence":0.9}', gear).brand, 'Hammer Strength');
  assert.equal(parseGear('{"category":"랫풀다운","brand":"뉴텍","confidence":0.9}', gear).candidates[0].id, 'newtech-pulldown');
  assert.deepEqual(parseGear('모르겠어요', gear).candidates, []);
  assert.deepEqual(parseGear('{"category": 3}', gear).candidates, []);
});

test('AI 설정 — 빠지거나 이상한 값은 처음 값, 한국 날짜', () => {
  assert.deepEqual(parseAiSettings(undefined), defaultAiSettings);
  const s = parseAiSettings({ coach: { on: false, perUser: 2 }, gear: { perUser: -1, dailyCap: 'x' } });
  assert.deepEqual(s.coach, { on: false, perUser: 2, dailyCap: 1000 });
  assert.deepEqual(s.gear, defaultAiSettings.gear);
  assert.equal(kstDay(new Date('2026-12-14T14:59:00Z')), '2026-12-14');
  assert.equal(kstDay(new Date('2026-12-14T15:00:00Z')), '2026-12-15');
  assert.equal(readAiEnv({ DB_HOST: 'x' }), undefined);
  assert.equal(readAiEnv({ CLOVA_API_KEY: ' k ' })?.apiKey, 'k');
});

/** 가짜 CLOVA Studio · OCR — 보낸 요청을 기록 */
function fakeAi(reply: { chat?: unknown; ocr?: unknown; status?: number; throws?: boolean } = {}) {
  const sent: { url: string; headers: Record<string, string>; body: Record<string, unknown> }[] = [];
  const fetcher = (async (url: string, init: RequestInit) => {
    sent.push({ url, headers: init.headers as Record<string, string>, body: JSON.parse(String(init.body)) });
    if (reply.throws) throw new TypeError('fetch failed');
    const body = url.includes('ocr') ? reply.ocr : reply.chat;
    return new Response(JSON.stringify(body), { status: reply.status ?? 200, headers: { 'Content-Type': 'application/json' } });
  }) as unknown as typeof fetch;
  const env: AiEnv = { chatUrl: 'https://gw.example/clova/dev/chat', apiKey: 'nv-test-key', ocrUrl: 'https://gw.example/custom/v1/1/ocr/general', ocrSecret: 'ocr-secret', fetch: fetcher };
  return { env, sent };
}

const chatOk = (content: string) => ({ status: { code: '20000', message: 'OK' }, result: { message: { role: 'assistant', content }, usage: { promptTokens: 120, completionTokens: 30, totalTokens: 150 } } });

async function setup(ai?: AiEnv) {
  const db = await freshDb();
  await migrate(db.sql, migrationFiles);
  await db.sql.exec(`
    INSERT INTO gear_catalog VALUES ('hs-pl-pulldown', 'Hammer Strength', 'Plate-Loaded', '프론트 풀다운', 'Front Pulldown', '랫풀다운', '플레이트 로디드', '광배근');
    INSERT INTO gear_catalog VALUES ('lf-ins-pulldown', 'Life Fitness', 'Insignia', '풀다운', 'Pulldown', '랫풀다운', '셀렉터라이즈드', '광배근');
    INSERT INTO admins (id, email, password_hash, role, password_changed_at) VALUES ('00000000-0000-4000-8000-000000000002', 'view@gymvia.kr', 'x', 'view', '2026-01-01');
  `);
  let clock = t0;
  const deps: Deps = { sql: db.sql, secret, now: () => clock, ai };
  const req = (method: string, path: string, body: object = {}, token?: string): Req => ({
    method, path, query: {}, headers: token ? { authorization: `Bearer ${token}` } : {}, body: body as Record<string, unknown>,
  });
  const call = async (method: string, path: string, body: object = {}, token?: string) => {
    const r = await handle(req(method, path, body, token), deps);
    return { status: r.statusCode, body: JSON.parse(r.body) };
  };
  const anon = async (deviceId: string) => (await call('post', '/auth/anonymous', { deviceId })).body.token as string;
  const admin = async (path: string) => {
    const s = Math.floor(clock.getTime() / 1000);
    const token = signJwt({ kind: 'admin', stage: 'session', sub: '00000000-0000-4000-8000-000000000002', iat: s, exp: s + 3600 }, adminSecret);
    const adeps: AdminDeps = { sql: db.sql, secret: adminSecret, now: () => clock };
    const r = await handleAdmin(req('get', path, {}, token), adeps);
    return { status: r.statusCode, body: JSON.parse(r.body) };
  };
  const setConfig = (v: object) => db.sql.query(`UPDATE app_config SET value = $1::jsonb WHERE key = 'ai'`, [JSON.stringify(v)]);
  const tick = (ms: number) => (clock = new Date(clock.getTime() + ms));
  return { db, call, anon, admin, setConfig, tick };
}

test('AI 코치 — 기록 요약과 함께 보내고, 하루 5회 뒤 막힘, 한국 자정에 다시', async () => {
  const { env, sent } = fakeAi({ chat: chatOk('  가볍게 하체부터 시작해 보세요.  ') });
  const { db, call, anon, admin, tick } = await setup(env);
  try {
    const t = await anon('device-ai-coach-00000');
    assert.equal((await call('post', '/ai/coach', { question: '오늘 뭐 할까요?' })).status, 401);
    assert.equal((await call('post', '/ai/coach', { question: '' }, t)).body.code, 'invalid-argument');
    assert.equal((await call('post', '/ai/coach', { question: 'x'.repeat(501) }, t)).body.code, 'invalid-argument');
    assert.equal((await call('post', '/ai/coach', { question: '질문', context: { a: { nested: 1 } } }, t)).body.code, 'invalid-argument');

    const r = await call('post', '/ai/coach', { question: '오늘 뭐 할까요?', context: { 이번주세트: 12, 연속주: 3, 최근체중: '72.3kg' } }, t);
    assert.equal(r.status, 200, JSON.stringify(r.body));
    assert.deepEqual(r.body, { answer: '가볍게 하체부터 시작해 보세요.', remaining: 4 });
    const s = sent[0];
    assert.equal(s.url, env.chatUrl);
    assert.equal(s.headers.Authorization, 'Bearer nv-test-key');
    assert.equal(s.headers['x-ncp-apigw-api-key'], undefined);
    const msgs = s.body.messages as { role: string; content: string }[];
    assert.equal(msgs[0].role, 'system');
    assert.match(msgs[0].content, /진단/);
    assert.match(msgs[1].content, /- 이번주세트: 12[\s\S]*\[질문\]\n오늘 뭐 할까요\?/);

    for (let i = 3; i >= 0; i--) assert.equal((await call('post', '/ai/coach', { question: 'q' }, t)).body.remaining, i);
    const over = await call('post', '/ai/coach', { question: 'q' }, t);
    assert.equal(over.status, 429);
    assert.equal(over.body.code, 'ai-limit');
    assert.equal(sent.length, 5); // 막힌 요청은 CLOVA로 안 감

    tick(15 * 3600_000); // 한국 다음 날 03:00
    assert.equal((await call('post', '/ai/coach', { question: 'q' }, t)).body.remaining, 4);

    // 관리자: 횟수·토큰만 (질문 내용 없음)
    const u = await admin('/admin/ai-usage');
    assert.equal(u.status, 200);
    assert.deepEqual(u.body.days.map((d: { day: string; feature: string; calls: number; promptTokens: number }) => [d.day, d.feature, d.calls, d.promptTokens]), [
      ['2026-12-15', 'coach', 1, 120],
      ['2026-12-14', 'coach', 5, 600],
    ]);
    assert.equal(JSON.stringify(u.body).includes('뭐 할까요'), false);
    assert.equal((await admin('/admin/dashboard')).body.aiToday, 1);
  } finally {
    await db.close();
  }
});

test('AI 실패 → 횟수 돌려줌·실패 기록 · 전체 상한 · 끄기 · 키 없음', async () => {
  const down = fakeAi({ throws: true });
  const { db, call, anon, admin, setConfig } = await setup(down.env);
  try {
    const t = await anon('device-ai-fail-000000');
    const r = await call('post', '/ai/coach', { question: '질문' }, t);
    assert.equal(r.status, 502);
    assert.equal(r.body.code, 'ai-failed');
    assert.equal(r.body.reason, 'network');
    const { rows } = await db.sql.query<{ count: number }>('SELECT count FROM ai_usage');
    assert.equal(rows[0].count, 0); // 돌려줌
    assert.equal((await admin('/admin/ai-usage')).body.days[0].failures, 1);

    await setConfig({ coach: { on: true, perUser: 5, dailyCap: 1 } }); // 시도 1회가 이미 있음
    assert.equal((await call('post', '/ai/coach', { question: '질문' }, t)).body.code, 'ai-busy');
    assert.equal((await db.sql.query<{ count: number }>('SELECT count FROM ai_usage')).rows[0].count, 0);

    await setConfig({ coach: { on: false } });
    assert.equal((await call('post', '/ai/coach', { question: '질문' }, t)).body.code, 'ai-off');
    assert.equal((await call('post', '/ai/gear', { image, format: 'jpg' }, t)).body.code, 'ai-off'); // 기구는 처음에 꺼짐
  } finally {
    await db.close();
  }

  const none = await setup(undefined);
  try {
    const t = await none.anon('device-ai-none-000000');
    assert.equal((await none.call('post', '/ai/coach', { question: '질문' }, t)).body.code, 'ai-not-ready');
  } finally {
    await none.db.close();
  }

  const badKey = fakeAi({ chat: { status: { code: '40100' } }, status: 401 });
  const k = await setup(badKey.env);
  try {
    const t = await k.anon('device-ai-badkey-0000');
    assert.equal((await k.call('post', '/ai/coach', { question: '질문' }, t)).body.code, 'ai-failed');
  } finally {
    await k.db.close();
  }
});

test('인바디 결과지 — OCR로 보내 숫자만 돌려줌, 사진 검사', async () => {
  const ocrReply = {
    version: 'V2',
    // 실제처럼 열 순서 + 위치(boundingPoly)
    images: [{
      inferResult: 'SUCCESS',
      fields: [['체중', 30, 120], ['골격근량', 30, 210], ['체지방률', 30, 300], ['72.3', 400, 121], ['(55.0~74.4)', 560, 121], ['33.1', 400, 211], ['21.0', 400, 301]].map(([t, x, y]) => ({
        inferText: t, lineBreak: false,
        boundingPoly: { vertices: [{ x, y }, { x: (x as number) + 80, y }, { x: (x as number) + 80, y: (y as number) + 40 }, { x, y: (y as number) + 40 }] },
      })),
    }],
  };
  const { env, sent } = fakeAi({ ocr: ocrReply });
  const { db, call, anon } = await setup(env);
  try {
    const t = await anon('device-ai-inbody-0000');
    assert.equal((await call('post', '/ai/inbody', { image, format: 'gif' }, t)).body.code, 'invalid-argument');
    assert.equal((await call('post', '/ai/inbody', { image: '!!' + image, format: 'jpg' }, t)).body.code, 'invalid-argument');
    assert.equal((await call('post', '/ai/inbody', { image: 'A'.repeat(1_000_004), format: 'jpg' }, t)).body.code, 'invalid-argument');
    const r = await call('post', '/ai/inbody', { image, format: 'jpg' }, t);
    assert.equal(r.status, 200, JSON.stringify(r.body));
    assert.deepEqual(r.body, { values: { weight: 72.3, muscle: 33.1, fatPct: 21 }, found: 3, remaining: 2 });
    assert.equal(sent[0].headers['X-OCR-SECRET'], 'ocr-secret');
    const img = (sent[0].body.images as { format: string; data: string }[])[0];
    assert.deepEqual([img.format, img.data.length], ['jpg', 400]);
  } finally {
    await db.close();
  }
});

test('기구 사진 — 켜면 HCX-005에 사진+목록, 목록에 있는 후보만', async () => {
  const { env, sent } = fakeAi({ chat: chatOk('{"category":"랫풀다운","brand":"Life Fitness","confidence":0.8}') });
  const { db, call, anon, setConfig } = await setup({ ...env, gatewayKey: 'gw-key' });
  try {
    await setConfig({ gear: { on: true, perUser: 10, dailyCap: 500 } });
    const t = await anon('device-ai-gear-000000');
    const r = await call('post', '/ai/gear', { image, format: 'png' }, t);
    assert.equal(r.status, 200, JSON.stringify(r.body));
    assert.deepEqual(r.body, { candidates: [{ id: 'lf-ins-pulldown', confidence: 0.8 }, { id: 'hs-pl-pulldown', confidence: 0.48 }], category: '랫풀다운', brand: 'Life Fitness', remaining: 9 });
    assert.equal(sent[0].headers['x-ncp-apigw-api-key'], 'gw-key');
    const content = (sent[0].body.messages as { content: { type: string; dataUri?: { data: string }; text?: string }[] }[])[0].content;
    assert.equal(content[0].dataUri?.data, `data:image/png;base64,${image}`); // 접두어 없으면 CLOVA가 40001
    assert.match(content[1].text ?? '', /- 랫풀다운: 앉아서 머리 위/);
    assert.match(content[1].text ?? '', /Hammer Strength, Life Fitness/);
    assert.match(content[1].text ?? '', /생김새로 브랜드를 짐작하지 마세요/);
  } finally {
    await db.close();
  }
});

test('기구 사진 — 판단 서버(GEAR_AI_URL)가 있으면 HCX-005 대신, 1·2순위 종류의 기구를 후보로', async () => {
  const sent: { url: string; headers: Record<string, string>; body: Record<string, unknown> }[] = [];
  let reply: { status: number; body: unknown } = { status: 200, body: { classes: [{ label: '랫풀다운', p: 0.7 }, { label: '로우', p: 0.2 }, { label: '기타', p: 0.1 }], ms: 900 } };
  const fetcher = (async (url: string, init: RequestInit) => {
    sent.push({ url, headers: init.headers as Record<string, string>, body: JSON.parse(String(init.body)) });
    return new Response(JSON.stringify(reply.body), { status: reply.status, headers: { 'Content-Type': 'application/json' } });
  }) as unknown as typeof fetch;
  const { db, call, anon, setConfig } = await setup({ gearUrl: 'http://10.0.2.6:8080/', gearKey: 'k'.repeat(40), fetch: fetcher });
  try {
    await db.sql.exec(`INSERT INTO gear_catalog VALUES ('hs-pl-low-row', 'Hammer Strength', 'Plate-Loaded', '로우 로우', 'Low Row', '로우', '플레이트 로디드', '광배근');`);
    const t = await anon('device-ai-gear-server');
    assert.equal((await call('post', '/ai/gear', { image, format: 'jpg' }, t)).body.code, 'ai-off'); // 켜기 전엔 그대로 꺼짐
    await setConfig({ gear: { on: true, perUser: 2, dailyCap: 500 } });
    const r = await call('post', '/ai/gear', { image, format: 'jpg' }, t);
    assert.equal(r.status, 200, JSON.stringify(r.body));
    assert.deepEqual(r.body.candidates, [{ id: 'hs-pl-pulldown', confidence: 0.7 }, { id: 'lf-ins-pulldown', confidence: 0.7 }, { id: 'hs-pl-low-row', confidence: 0.2 }]);
    assert.equal(r.body.category, '랫풀다운');
    assert.equal(r.body.classes.length, 3);
    assert.equal(r.body.remaining, 1);
    assert.equal(sent[0].url, 'http://10.0.2.6:8080/classify');
    assert.equal(sent[0].headers['X-Gear-Key'], 'k'.repeat(40));
    assert.deepEqual(Object.keys(sent[0].body), ['image']); // 사진만 (사용자 정보 없음)

    reply = { status: 401, body: { code: 'unauthenticated' } }; // 키가 틀림 → 502, 횟수 돌려줌
    const bad = await call('post', '/ai/gear', { image, format: 'jpg' }, t);
    assert.equal(bad.status, 502);
    assert.equal(bad.body.code, 'ai-failed');
    reply = { status: 200, body: { classes: [{ label: '기타', p: 0.8 }, { label: '로우', p: 0.1 }] } }; // 목록에 없는 기구
    const other = await call('post', '/ai/gear', { image, format: 'jpg' }, t);
    assert.equal(other.body.category, null);
    assert.deepEqual(other.body.candidates, []);
  } finally {
    await db.close();
  }
});

test('gearFromClasses — 2순위는 15% 이상일 때만, 같은 종류는 한 번, 모르는 이름은 무시', () => {
  const gear = [{ id: 'a-pull', brand: 'A', name_ko: '', category: '랫풀다운' }, { id: 'b-row', brand: 'B', name_ko: '', category: '로우' }, { id: 'c-chest', brand: 'C', name_ko: '', category: '체스트 프레스' }];
  assert.deepEqual(gearFromClasses([{ label: '로우', p: 0.9 }, { label: '랫풀다운', p: 0.1 }], gear).candidates, [{ id: 'b-row', confidence: 0.9 }]);
  assert.deepEqual(gearFromClasses([{ label: '체스트프레스', p: 0.5 }, { label: '로우', p: 0.3 }, { label: '랫풀다운', p: 0.2 }], gear).candidates.map((c) => c.id), ['c-chest', 'b-row']);
  assert.deepEqual(gearFromClasses([{ label: '기타', p: 0.5 }, { label: '로우', p: 0.4 }], gear), { category: null, brand: '', candidates: [{ id: 'b-row', confidence: 0.4 }], classes: [{ label: '기타', p: 0.5 }, { label: '로우', p: 0.4 }] });
});

test('api 액션 — AI 설정값이 없어도 다른 주소는 그대로', async () => {
  const r = await runApi({ __ow_method: 'post', __ow_path: '/', __ow_headers: { 'x-gymvia-path': '/ai/coach' } }, async () => {
    throw new Error('DB까지 가면 안 됨');
  });
  assert.equal(r.statusCode, 500); // DB 설정이 없어서 — AI 설정은 필수가 아님
  assert.equal(JSON.parse(r.body).code, 'not-configured');
});

test('api 액션 — DB·처리 오류는 503 + 원인 코드만 (원문 없음)', async () => {
  const params = { __ow_method: 'get', __ow_path: '/app-config', DB_HOST: 'h', DB_PORT: '5432', DB_NAME: 'd', DB_USER: 'u', DB_PASSWORD: 'p', JWT_SECRET: 'x'.repeat(40) };
  const fail = (e: unknown) => runApi(params, async () => { throw e; });
  const body = async (e: unknown) => JSON.parse((await fail(e)).body);
  assert.deepEqual(await body(Object.assign(new Error('password authentication failed for user "secret-user"'), { code: '28P01' })), {
    code: 'unavailable', message: '잠시 후 다시 시도해 주세요.', reason: 'password',
  });
  assert.equal((await body(Object.assign(new Error('relation "x" does not exist'), { code: '42P01' }))).reason, 'other:42P01');
  assert.equal((await body(new TypeError('Cannot read properties of undefined'))).reason, 'other:TypeError');
  assert.equal(JSON.stringify(await body(new Error('secret-host.example'))).includes('secret'), false);
});

test('코치 답의 마크다운 걷어 내기', () => {
  assert.equal(plainText('## 제목\n1. **위치**: 가까운 곳\n**굵게** 끝  '), '제목\n1. 위치: 가까운 곳\n굵게 끝');
});

test('AI 실패 이유 — CLOVA 오류 코드(숫자)만 응답에 (원문 없음)', async () => {
  const bad = fakeAi({ status: 400, chat: { status: { code: '40063', message: 'Invalid image file <secret detail>' } } });
  const { call, anon, db } = await setup(bad.env);
  try {
    const t = await anon('device-ai-reason-0000');
    const r = await call('post', '/ai/coach', { question: '질문' }, t);
    assert.equal(r.status, 502);
    assert.deepEqual(r.body, { code: 'ai-failed', message: 'AI가 지금 답하지 못했어요. 잠시 후 다시 시도해 주세요.', reason: 'http-400:40063 Invalid image file secret detail' });
  } finally {
    await db.close();
  }
});

