-- 관리자 로그인 (구축 계획서 4-14 마) — OTP 등록 확인·재사용 방지, 비밀번호를 바꾸면 이전 로그인 무효
ALTER TABLE admins ADD COLUMN totp_confirmed_at timestamptz;
ALTER TABLE admins ADD COLUMN totp_last_step bigint;
ALTER TABLE admins ADD COLUMN password_changed_at timestamptz NOT NULL DEFAULT now();
CREATE INDEX audit_logs_admin ON audit_logs (admin_id, at DESC);
