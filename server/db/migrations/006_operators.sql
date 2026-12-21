-- N7-2 헬스장 운영자 (구축 계획서 4-19, D-035) — 앱 운영자 전용관에서 신청 → 관리자가 서류·전화로 확인해 승인
-- 승인된 운영자가 등록한 보유 기구는 기본 목록(gym_gear)을 대신해 바로 모든 회원의 매칭에 쓰인다 (변경 기록 → 관리자 되돌리기).

-- 운영자 신청 — 회원 한 명이 헬스장마다 한 줄, 한 헬스장에 운영자 여러 명
CREATE TABLE operators (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id     uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,   -- 탈퇴하면 신청도 지워짐
  gym_id      text NOT NULL REFERENCES gyms (id) ON DELETE CASCADE,
  status      text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'rejected', 'revoked')),
  business_no text NOT NULL CHECK (business_no ~ '^[0-9]{10}$'),       -- 사업자등록번호 (확인용)
  contact     text NOT NULL CHECK (length(contact) BETWEEN 1 AND 60),  -- 이름·직함·전화 (확인 전화용)
  note        text NOT NULL DEFAULT '' CHECK (length(note) <= 300),
  reason      text,                                                     -- 거절·해제 사유 (신청자에게 보임)
  created_at  timestamptz NOT NULL,
  decided_at  timestamptz,
  decided_by  uuid REFERENCES admins (id) ON DELETE SET NULL,
  UNIQUE (user_id, gym_id)
);
CREATE INDEX operators_status ON operators (status, created_at);

-- 운영자가 등록한 보유 기구 — 있으면 이 헬스장의 기본 목록(gym_gear)을 통째로 대신한다
CREATE TABLE operator_gyms (
  gym_id     text PRIMARY KEY REFERENCES gyms (id) ON DELETE CASCADE,
  gear       text[] NOT NULL,
  updated_at timestamptz NOT NULL,
  updated_by uuid REFERENCES users (id) ON DELETE SET NULL
);

-- 바뀐 기록 (되돌리기용) — prev가 NULL이면 그 전에는 기본 목록을 썼다는 뜻
CREATE TABLE operator_gear_log (
  id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  gym_id     text NOT NULL REFERENCES gyms (id) ON DELETE CASCADE,
  user_id    uuid REFERENCES users (id) ON DELETE SET NULL,    -- 운영자 (관리자가 되돌린 줄은 NULL)
  admin_id   uuid REFERENCES admins (id) ON DELETE SET NULL,   -- 관리자가 되돌린 줄
  prev       text[],
  gear       text[],                                            -- NULL = 기본 목록으로 되돌림
  at         timestamptz NOT NULL
);
CREATE INDEX operator_gear_log_gym ON operator_gear_log (gym_id, at DESC);
