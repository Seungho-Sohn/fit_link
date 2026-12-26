// AI API (구축 계획서 4-17, N6) — AI 코치 질문 · 인바디 결과지 읽기 · 기구 사진 인식
// 순서: 기능 켜짐 확인 → 사람별 하루 횟수 예약 → 서비스 전체 하루 상한 예약 → AI 호출 → (실패하면 내 횟수 돌려줌)
// 실패·한도 초과 때 앱은 지금의 규칙 답·직접 입력으로 돌아간다. 질문·답·사진은 저장하지 않는다.
import { AiError, chat, classifyGear, coachMessages, plainText, contextIn, gearFromClasses, gearMessages, imageIn, kstDay, ocr, parseAiSettings, parseGear, parseInbody, type AiSettings, type Feature } from './ai.ts';
import { auth, type Deps } from './app-auth.ts';
import { HttpError, json, type Handler as H, type Route } from './http.ts';

type Handler = H<Deps>;

const bad = (msg: string) => new HttpError(400, 'invalid-argument', msg);

const names: Record<Feature, string> = { coach: 'AI 코치 질문', inbody: '결과지 사진 읽기', gear: '기구 사진 인식' };

export async function loadAiSettings(deps: Deps): Promise<AiSettings> {
  const { rows } = await deps.sql.query<{ value: unknown }>("SELECT value FROM app_config WHERE key = 'ai'");
  return parseAiSettings(rows[0]?.value);
}

/** 한도 예약 → 일 → 결과 기록. 일이 AiError를 던지면 내 횟수를 돌려주고 502 */
async function metered<T extends object>(
  feature: Feature,
  userId: string,
  deps: Deps,
  work: () => Promise<{ out: T; promptTokens?: number; completionTokens?: number }>,
) {
  const s = (await loadAiSettings(deps))[feature];
  if (!s.on || s.perUser < 1) throw new HttpError(503, 'ai-off', `${names[feature]}은(는) 지금 쉬고 있어요.`);
  const day = kstDay(deps.now());

  const mine = await deps.sql.query<{ count: number }>(
    `INSERT INTO ai_usage (user_id, day, feature, count) VALUES ($1, $2, $3, 1)
     ON CONFLICT (user_id, day, feature) DO UPDATE SET count = ai_usage.count + 1 WHERE ai_usage.count < $4
     RETURNING count`,
    [userId, day, feature, s.perUser],
  );
  if (mine.rows.length === 0) {
    throw new HttpError(429, 'ai-limit', `오늘 ${names[feature]}을(를) 모두 썼어요 (하루 ${s.perUser}회). 내일 다시 쓸 수 있어요.`);
  }
  const refund = () =>
    deps.sql.query('UPDATE ai_usage SET count = count - 1 WHERE user_id = $1 AND day = $2 AND feature = $3 AND count > 0', [userId, day, feature]);

  const all = s.dailyCap < 1 ? { rows: [] } : await deps.sql.query(
    `INSERT INTO ai_daily (day, feature, calls) VALUES ($1, $2, 1)
     ON CONFLICT (day, feature) DO UPDATE SET calls = ai_daily.calls + 1 WHERE ai_daily.calls < $3
     RETURNING calls`,
    [day, feature, s.dailyCap],
  );
  if (all.rows.length === 0) {
    await refund();
    throw new HttpError(503, 'ai-busy', `오늘은 ${names[feature]} 사용량이 많아 쉬어요. 내일 다시 써 주세요.`);
  }

  try {
    const r = await work();
    await deps.sql.query(
      'UPDATE ai_daily SET prompt_tokens = prompt_tokens + $3, completion_tokens = completion_tokens + $4 WHERE day = $1 AND feature = $2',
      [day, feature, r.promptTokens ?? 0, r.completionTokens ?? 0],
    );
    return json(200, { ...r.out, remaining: Math.max(0, s.perUser - mine.rows[0].count) });
  } catch (e) {
    if (!(e instanceof AiError)) throw e;
    await refund();
    await deps.sql.query('UPDATE ai_daily SET failures = failures + 1 WHERE day = $1 AND feature = $2', [day, feature]);
    console.error('ai: failed', feature, e.reason); // 이유 코드만 (키·원문 없음)
    if (e.reason === 'not-configured') throw new HttpError(503, 'ai-not-ready', 'AI 기능을 준비하고 있어요.');
    throw new HttpError(502, 'ai-failed', 'AI가 지금 답하지 못했어요. 잠시 후 다시 시도해 주세요.', e.detail ? `${e.reason} ${e.detail}` : e.reason);
  }
}

const needAi = (deps: Deps) => {
  if (!deps.ai) throw new HttpError(503, 'ai-not-ready', 'AI 기능을 준비하고 있어요.');
  return deps.ai;
};

const coach: Handler = async (req, _v, deps) => {
  const me = await auth(req, deps);
  const ai = needAi(deps);
  const q = req.body.question;
  if (typeof q !== 'string' || q.trim().length < 1) throw bad('질문을 입력해 주세요.');
  if (q.length > 500) throw bad('질문은 500자까지예요.');
  const context = contextIn(req.body.context);
  if (typeof context === 'string') throw bad(context);
  return metered('coach', me.sub, deps, async () => {
    const r = await chat(ai, coachMessages(q.trim(), context), { maxTokens: 400, temperature: 0.5 });
    const answer = plainText(r.text);
    if (answer.length === 0) throw new AiError('empty');
    return { out: { answer }, promptTokens: r.promptTokens, completionTokens: r.completionTokens };
  });
};

const inbody: Handler = async (req, _v, deps) => {
  const me = await auth(req, deps);
  const ai = needAi(deps);
  const image = imageIn(req.body);
  if (typeof image === 'string') throw bad(image);
  return metered('inbody', me.sub, deps, async () => {
    const values = parseInbody(await ocr(ai, image));
    return { out: { values, found: Object.values(values).filter((v) => v !== null).length } };
  });
};

const gear: Handler = async (req, _v, deps) => {
  const me = await auth(req, deps);
  const ai = needAi(deps);
  const image = imageIn(req.body);
  if (typeof image === 'string') throw bad(image);
  const { rows } = await deps.sql.query<{ id: string; brand: string; name_ko: string; category: string }>(
    'SELECT id, brand, name_ko, category FROM gear_catalog ORDER BY id',
  );
  return metered<Record<string, unknown>>('gear', me.sub, deps, async () => {
    if (ai.gearUrl) {
      // 판단 서버 (SigLIP 2, 2026-12-26~) — 토큰이 없어 사용량은 횟수만
      const g = gearFromClasses(await classifyGear(ai, image), rows);
      return { out: { candidates: g.candidates, category: g.category, brand: g.brand, classes: g.classes } };
    }
    const r = await chat(ai, gearMessages(image, rows), { maxTokens: 120, temperature: 0 });
    const g = parseGear(r.text, rows);
    return { out: { candidates: g.candidates, category: g.category, brand: g.brand }, promptTokens: r.promptTokens, completionTokens: r.completionTokens };
  });
};

export const aiRoutes: Route<Deps>[] = [
  { method: 'post', path: '/ai/coach', handler: coach },
  { method: 'post', path: '/ai/inbody', handler: inbody },
  { method: 'post', path: '/ai/gear', handler: gear },
];
