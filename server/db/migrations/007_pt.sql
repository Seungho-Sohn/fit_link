-- N7-3 PT 예약 요청 (구축 계획서 4-20, D-036) — 결제는 현장(D-017)
-- 승인된 헬스장 운영자(N7-2)가 자기 헬스장 트레이너를 올리고, 회원은 희망 시간 1~3개 + 연락처로 요청 → 운영자가 수락(시간 하나 확정)·거절(사유)
-- 알림은 아직 없음 — 운영자는 전용관, 회원은 내 예약 요청에서 확인

-- 트레이너 — 지운 트레이너도 지난 요청 표시용으로 남김(deleted_at), 관리자는 숨길 수 있음(hidden)
CREATE TABLE trainers (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  gym_id      text NOT NULL REFERENCES gyms (id) ON DELETE CASCADE,
  name        text NOT NULL CHECK (length(name) BETWEEN 1 AND 20),
  specialties text[] NOT NULL DEFAULT '{}' CHECK (cardinality(specialties) <= 3),
  price       integer CHECK (price BETWEEN 0 AND 1000000),            -- 회당 가격(원), NULL = 상담 후
  intro       text NOT NULL DEFAULT '' CHECK (length(intro) <= 300),
  hidden      boolean NOT NULL DEFAULT false,                          -- 관리자가 숨김
  created_by  uuid REFERENCES users (id) ON DELETE SET NULL,
  created_at  timestamptz NOT NULL,
  updated_at  timestamptz NOT NULL,
  deleted_at  timestamptz
);
CREATE INDEX trainers_gym ON trainers (gym_id) WHERE deleted_at IS NULL;

-- 예약 요청 — 회원이 탈퇴하면 함께 지워짐
CREATE TABLE pt_requests (
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id      uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  trainer_id   uuid NOT NULL REFERENCES trainers (id) ON DELETE CASCADE,
  gym_id       text NOT NULL REFERENCES gyms (id) ON DELETE CASCADE,
  slots        timestamptz[] NOT NULL CHECK (cardinality(slots) BETWEEN 1 AND 3),
  goal         text NOT NULL DEFAULT '' CHECK (length(goal) <= 40),
  note         text NOT NULL DEFAULT '' CHECK (length(note) <= 300),
  phone        text NOT NULL CHECK (length(phone) BETWEEN 9 AND 20),   -- 그 헬스장 운영자만 봄
  status       text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'accepted', 'rejected', 'canceled')),
  confirmed_at timestamptz,                                            -- 수락한 시간 (slots 중 하나)
  reason       text CHECK (length(reason) <= 200),                     -- 거절 사유 (회원에게 보임)
  created_at   timestamptz NOT NULL,
  decided_at   timestamptz,
  decided_by   uuid REFERENCES users (id) ON DELETE SET NULL
);
CREATE INDEX pt_requests_gym ON pt_requests (gym_id, status, created_at DESC);
CREATE INDEX pt_requests_user ON pt_requests (user_id, created_at DESC);
