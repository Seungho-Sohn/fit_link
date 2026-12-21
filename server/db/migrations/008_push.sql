-- 알림 (D-037) — 앱 안 알림함 + 푸시(FCM, 전달에만 씀)
-- api·admin은 알림을 여기에 쌓기만 하고, push 액션(Cron 트리거)이 1분마다 대기 중인 알림을 FCM으로 보낸다.

-- 회원 기기의 푸시 토큰 — 토큰 하나는 한 회원에게만 (다른 회원이 같은 기기로 로그인하면 옮겨 감), 탈퇴하면 지워짐
CREATE TABLE push_tokens (
  token      text PRIMARY KEY CHECK (length(token) BETWEEN 20 AND 4096),
  user_id    uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  platform   text NOT NULL DEFAULT 'android' CHECK (platform IN ('android', 'ios', 'web')),
  created_at timestamptz NOT NULL,
  updated_at timestamptz NOT NULL
);
CREATE INDEX push_tokens_user ON push_tokens (user_id);

-- 알림 — 알림함에 보이고, push_state가 pending이면 push 액션이 보냄
CREATE TABLE notifications (
  id         bigserial PRIMARY KEY,
  user_id    uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  kind       text NOT NULL CHECK (length(kind) BETWEEN 1 AND 40),       -- pt.request · pt.accepted · operator.approved · community.comment …
  title      text NOT NULL CHECK (length(title) BETWEEN 1 AND 60),
  body       text NOT NULL DEFAULT '' CHECK (length(body) <= 200),
  target     text NOT NULL DEFAULT '' CHECK (length(target) <= 80),     -- 누르면 열 화면 (앱이 해석: pt.mine · pt.gym · operator · comm)
  created_at timestamptz NOT NULL,
  read_at    timestamptz,
  push_state text NOT NULL DEFAULT 'pending' CHECK (push_state IN ('pending', 'sent', 'none', 'failed', 'expired')),
  attempts   integer NOT NULL DEFAULT 0,
  pushed_at  timestamptz
);
CREATE INDEX notifications_user ON notifications (user_id, id DESC);
CREATE INDEX notifications_pending ON notifications (id) WHERE push_state = 'pending';
