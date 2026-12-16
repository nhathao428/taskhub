-- Bảng OTP cho luồng "quên mật khẩu".
-- OTP được lưu dưới dạng hash (bcrypt) — không bao giờ lưu mã gốc.

CREATE TABLE IF NOT EXISTS password_reset_otp (
    id          BIGSERIAL PRIMARY KEY,
    email       VARCHAR(100) NOT NULL,
    otp_hash    VARCHAR(255) NOT NULL,
    expires_at  TIMESTAMP    NOT NULL,
    used        BOOLEAN      NOT NULL DEFAULT FALSE,
    attempts    INTEGER      NOT NULL DEFAULT 0,
    created_at  TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- Tra cứu OTP còn hiệu lực mới nhất theo email.
CREATE INDEX IF NOT EXISTS idx_password_reset_otp_email ON password_reset_otp (email);
