-- 사용자 차단 (App Store 가이드라인 1.2 · 커뮤니티 운영 정책) — 차단한 회원의 글·댓글은 내 화면에서 빠지고, 그 회원의 댓글 알림도 오지 않음
-- 차단은 상대에게 알리지 않음 · 닉네임을 바꿔도 유지(회원 ID로 저장) · 탈퇴하면 양쪽 모두 지워짐
CREATE TABLE user_blocks (
  id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),               -- 차단 풀기에 쓰는 번호 (상대 회원 ID는 앱에 보내지 않음)
  user_id    uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,    -- 차단한 회원
  blocked_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,    -- 차단당한 회원
  created_at timestamptz NOT NULL,
  UNIQUE (user_id, blocked_id),
  CHECK (user_id <> blocked_id)
);
CREATE INDEX user_blocks_blocked ON user_blocks (blocked_id);
