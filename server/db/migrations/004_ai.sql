-- N6 AI 1차 (구축 계획서 4-17) — 사람별 하루 사용 횟수 · 서비스 전체 하루 사용량
-- 질문·답·사진은 저장하지 않는다 (횟수와 토큰 수만).
CREATE TABLE ai_usage (
  user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  day     date NOT NULL,                                   -- 한국 날짜
  feature text NOT NULL CHECK (feature IN ('coach', 'inbody', 'gear')),
  count   integer NOT NULL CHECK (count >= 0),
  PRIMARY KEY (user_id, day, feature)
);
CREATE INDEX ai_usage_day ON ai_usage (day);

CREATE TABLE ai_daily (
  day               date NOT NULL,
  feature           text NOT NULL CHECK (feature IN ('coach', 'inbody', 'gear')),
  calls             integer NOT NULL DEFAULT 0,             -- 시도 (상한 계산에 씀)
  failures          integer NOT NULL DEFAULT 0,
  prompt_tokens     bigint NOT NULL DEFAULT 0,
  completion_tokens bigint NOT NULL DEFAULT 0,
  PRIMARY KEY (day, feature)
);

-- 처음 값 (Q-06 권장안, 2026-12-14) — 관리자 웹 '앱 설정'의 ai에서 바꾼다. 기구 사진은 정확도 시험 통과 전까지 끔.
INSERT INTO app_config (key, value) VALUES ('ai', '{
  "coach":  {"on": true,  "perUser": 5,  "dailyCap": 1000},
  "inbody": {"on": true,  "perUser": 3,  "dailyCap": 300},
  "gear":   {"on": false, "perUser": 10, "dailyCap": 500}
}'::jsonb) ON CONFLICT (key) DO NOTHING;
