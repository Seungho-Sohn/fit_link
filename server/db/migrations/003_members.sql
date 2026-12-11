-- N5 회원 · 기록 서버 보관 (구축 계획서 4-16, D-030 · D-031)
-- 로그인 수단: 지금은 카카오만 (이메일은 도메인 마련 후 — 메일 발송에 도메인 인증 필요). 같은 표에 provider만 늘린다.
CREATE TABLE user_logins (
  provider   text NOT NULL CHECK (provider IN ('kakao')),
  subject    text NOT NULL CHECK (length(subject) BETWEEN 1 AND 128),  -- 카카오 회원번호 (이름·이메일 등은 받지 않음)
  user_id    uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (provider, subject),
  UNIQUE (user_id, provider)
);

-- 건강 기록 서버 보관 동의 (D-031) — 동의한 시각과 동의문 판, 철회하면 비우고 기록 삭제
ALTER TABLE users ADD COLUMN records_consent_at timestamptz;
ALTER TABLE users ADD COLUMN records_consent_version text;

-- 동의한 회원의 기록 — 종류(workout·water·body·meal …)와 키(보통 날짜)별 한 줄, data가 null이면 지운 것
CREATE TABLE user_records (
  user_id    uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  kind       text NOT NULL CHECK (kind ~ '^[a-z][a-z0-9-]{0,31}$'),
  key        text NOT NULL CHECK (length(key) BETWEEN 1 AND 64),
  data       jsonb,
  updated_at timestamptz NOT NULL,
  PRIMARY KEY (user_id, kind, key)
);
CREATE INDEX user_records_sync ON user_records (user_id, updated_at);

-- 로그인 설정 (관리자 웹, full만) — kakao: 허용 앱 키 + 카카오 공개키(JWKS), kakaoKeyMiss: 모르는 공개키로 온 로그인 (키 교체 알림)
-- 함수가 인터넷에 못 나가서(N5-0, 2026-12-11) 공개키를 서버가 직접 받지 못한다 → 관리자가 넣는다.
CREATE TABLE login_settings (
  key        text PRIMARY KEY,
  value      jsonb NOT NULL,
  updated_at timestamptz NOT NULL DEFAULT now()
);
