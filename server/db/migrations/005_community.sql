-- N7-1 커뮤니티 공유 (구축 계획서 4-18) — 글·댓글·좋아요·신고, 쓰기는 카카오 회원만, 보기는 앱 토큰이 있으면 누구나
-- 사진은 아직 없음 (Object Storage 연결 후 다음 번호 파일로 추가)

-- 닉네임: 앱에서 정함 (카카오에서는 이름을 받지 않음, D-030) · 대소문자 구분 없이 하나만
ALTER TABLE users ADD COLUMN nickname text CHECK (nickname IS NULL OR char_length(nickname) BETWEEN 2 AND 12);
CREATE UNIQUE INDEX users_nickname ON users (lower(nickname));
-- 커뮤니티 이용 제한 (관리자 웹, 사유는 audit_logs) — 이 시각까지 글·댓글·신고 불가
ALTER TABLE users ADD COLUMN banned_until timestamptz;

CREATE TABLE posts (
  id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id    uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,  -- 탈퇴하면 글도 지워짐
  tag        text NOT NULL CHECK (tag IN ('운동 인증', '식단 인증', '꿀팁', '질문')),
  body       text NOT NULL CHECK (char_length(body) BETWEEN 1 AND 1000),
  created_at timestamptz NOT NULL,
  hidden     text CHECK (hidden IN ('reports', 'admin'))                 -- null = 보임 · reports = 신고 3명으로 자동 숨김 · admin = 관리자가 숨김
);
CREATE INDEX posts_feed ON posts (created_at DESC) WHERE hidden IS NULL;
CREATE INDEX posts_user ON posts (user_id, created_at);

CREATE TABLE comments (
  id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  post_id    uuid NOT NULL REFERENCES posts (id) ON DELETE CASCADE,
  user_id    uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  body       text NOT NULL CHECK (char_length(body) BETWEEN 1 AND 300),
  created_at timestamptz NOT NULL,
  hidden     text CHECK (hidden IN ('reports', 'admin'))
);
CREATE INDEX comments_post ON comments (post_id, created_at);
CREATE INDEX comments_user ON comments (user_id, created_at);

CREATE TABLE post_likes (
  post_id uuid NOT NULL REFERENCES posts (id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  PRIMARY KEY (post_id, user_id)
);

-- 신고: 한 사람이 한 번씩 — 서로 다른 회원 3명이면 자동 숨김, 관리자가 되돌리면 그때까지의 신고는 처리됨(resolved)
CREATE TABLE post_reports (
  post_id    uuid NOT NULL REFERENCES posts (id) ON DELETE CASCADE,
  user_id    uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  reason     text NOT NULL CHECK (reason IN ('spam', 'abuse', 'adult', 'privacy', 'other')),
  created_at timestamptz NOT NULL,
  resolved   boolean NOT NULL DEFAULT false,
  PRIMARY KEY (post_id, user_id)
);
CREATE TABLE comment_reports (
  comment_id uuid NOT NULL REFERENCES comments (id) ON DELETE CASCADE,
  user_id    uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  reason     text NOT NULL CHECK (reason IN ('spam', 'abuse', 'adult', 'privacy', 'other')),
  created_at timestamptz NOT NULL,
  resolved   boolean NOT NULL DEFAULT false,
  PRIMARY KEY (comment_id, user_id)
);
