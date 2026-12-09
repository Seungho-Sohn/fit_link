-- N3 첫 표 (구축 계획서 4-14 다, 시스템 설계서 4-4)
-- 한 번 적용한 파일은 고치지 않는다 — 바꿀 것이 생기면 다음 번호 파일을 새로 만든다.
-- Cloud DB는 Superuser·확장 설치가 안 되므로 PostgreSQL 기본 기능만 쓴다 (gen_random_uuid는 13부터 기본).

-- 익명 사용자 (앱 첫 실행) — N5에서 회원(member) 연결
CREATE TABLE users (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  kind        text NOT NULL DEFAULT 'anonymous' CHECK (kind IN ('anonymous', 'member')),
  device_hash text UNIQUE,                 -- 기기 ID의 해시 (원래 값은 저장하지 않음)
  legacy_uid  text UNIQUE,                 -- N4 이전: Firebase 익명 uid
  created_at  timestamptz NOT NULL DEFAULT now(),
  last_seen   timestamptz NOT NULL DEFAULT now()
);

-- 기준 데이터 — 지금의 data/*.csv 4종과 같은 내용 (관리자 웹에서 관리)
CREATE TABLE gear_catalog (
  id         text PRIMARY KEY CHECK (id ~ '^[a-z0-9][a-z0-9-]*$'),
  brand      text NOT NULL,
  line       text NOT NULL,
  name_ko    text NOT NULL,
  name_en    text NOT NULL,
  category   text NOT NULL,
  drive      text NOT NULL,
  target     text NOT NULL,
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE gyms (
  id         text PRIMARY KEY CHECK (id ~ '^[a-z0-9][a-z0-9-]*$'),  -- 고정 ID (지금 앱은 이름으로 찾음)
  name       text NOT NULL UNIQUE,
  lat        double precision NOT NULL CHECK (lat BETWEEN -90 AND 90),
  lng        double precision NOT NULL CHECK (lng BETWEEN -180 AND 180),
  area       integer CHECK (area > 0),     -- 평
  rating     numeric(2, 1) CHECK (rating BETWEEN 0 AND 5),
  hours      text NOT NULL DEFAULT '',
  perk       text NOT NULL DEFAULT '',
  chain      text NOT NULL DEFAULT '',     -- 빈 값 = 개인 헬스장
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE gym_gear (
  gym_id  text NOT NULL REFERENCES gyms (id) ON DELETE CASCADE,
  gear_id text NOT NULL REFERENCES gear_catalog (id) ON DELETE CASCADE,
  source  text NOT NULL DEFAULT 'base' CHECK (source IN ('base', 'operator')),
  PRIMARY KEY (gym_id, gear_id)
);

CREATE TABLE exercises (
  id    text PRIMARY KEY CHECK (id ~ '^[a-z0-9][a-z0-9-]*$'),
  name  text NOT NULL,
  part  text NOT NULL,
  needs text[] NOT NULL CHECK (cardinality(needs) > 0)  -- 필요한 기구 종류 (하나만 있어도 됨)
);

-- 기준 데이터 버전 — 바뀔 때마다 1 올림, 앱은 자기 버전보다 새로울 때만 내려받음 (한 줄짜리 표)
CREATE TABLE catalog_meta (
  id         boolean PRIMARY KEY DEFAULT true CHECK (id),
  version    integer NOT NULL DEFAULT 0,
  updated_at timestamptz NOT NULL DEFAULT now()
);
INSERT INTO catalog_meta DEFAULT VALUES;

-- 기구 제보 "이 기구가 실제로 있나요?" — (사용자·헬스장·기구) 한 줄, 다시 보내면 바뀜
CREATE TABLE gear_reports (
  user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  gym_id  text NOT NULL REFERENCES gyms (id) ON DELETE CASCADE,
  gear_id text NOT NULL REFERENCES gear_catalog (id) ON DELETE CASCADE,
  present boolean NOT NULL,
  at      timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, gym_id, gear_id)
);
CREATE INDEX gear_reports_at ON gear_reports (at);
CREATE INDEX gear_reports_gym ON gear_reports (gym_id, gear_id);

-- 앱 설정 (최소 지원 버전, 기능 켜기·끄기) · 공지
CREATE TABLE app_config (
  key        text PRIMARY KEY,
  value      jsonb NOT NULL,
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE notices (
  id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  title      text NOT NULL CHECK (length(title) BETWEEN 1 AND 100),
  body       text NOT NULL CHECK (length(body) BETWEEN 1 AND 5000),
  starts_at  timestamptz NOT NULL DEFAULT now(),
  ends_at    timestamptz CHECK (ends_at IS NULL OR ends_at > starts_at),
  created_at timestamptz NOT NULL DEFAULT now()
);

-- 관리자 웹 계정 (2차 인증 필수) · 감사 기록 (누가·언제·무엇을·대상·사유)
CREATE TABLE admins (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  email           text NOT NULL UNIQUE CHECK (email = lower(email) AND position('@' in email) > 1),
  password_hash   text NOT NULL,
  totp_secret_enc text,                    -- OTP 비밀 (암호화해서 저장, 등록 전에는 비어 있음)
  role            text NOT NULL CHECK (role IN ('full', 'ops', 'view')),
  failed_logins   integer NOT NULL DEFAULT 0,
  locked_until    timestamptz,
  disabled_at     timestamptz,
  created_at      timestamptz NOT NULL DEFAULT now(),
  last_login_at   timestamptz
);

CREATE TABLE audit_logs (
  id       bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  admin_id uuid REFERENCES admins (id) ON DELETE SET NULL,
  action   text NOT NULL,
  target   text,
  reason   text,
  detail   jsonb,
  at       timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX audit_logs_at ON audit_logs (at DESC);
