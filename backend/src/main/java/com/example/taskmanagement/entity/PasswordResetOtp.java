package com.example.taskmanagement.entity;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

import java.time.LocalDateTime;

/**
 * Mã OTP dùng một lần cho luồng "quên mật khẩu".
 *
 * OTP được lưu dưới dạng hash (cùng PasswordEncoder với mật khẩu) để người đọc
 * được DB cũng không đoạt được tài khoản. Mỗi email chỉ giữ OTP mới nhất —
 * khi xin mã mới, các mã cũ bị vô hiệu.
 */
@Entity
@Table(name = "password_reset_otp", indexes = {
        @Index(name = "idx_password_reset_otp_email", columnList = "email")
})
@Getter
@Setter
@NoArgsConstructor
public class PasswordResetOtp {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    @Column(name = "id")
    private Long id;

    @Column(name = "email", nullable = false, length = 100)
    private String email;

    /** Hash của OTP — KHÔNG bao giờ lưu mã gốc. */
    @Column(name = "otp_hash", nullable = false, length = 255)
    private String otpHash;

    @Column(name = "expires_at", nullable = false)
    private LocalDateTime expiresAt;

    /** Đã dùng để đổi mật khẩu thành công → không dùng lại được. */
    @Column(name = "used", nullable = false)
    private boolean used = false;

    /** Số lần nhập sai, dùng để chặn brute-force 6 chữ số. */
    @Column(name = "attempts", nullable = false)
    private int attempts = 0;

    @Column(name = "created_at", nullable = false)
    private LocalDateTime createdAt;

    @PrePersist
    protected void onCreate() {
        if (createdAt == null) {
            createdAt = LocalDateTime.now();
        }
    }

    public boolean isExpired(LocalDateTime now) {
        return expiresAt.isBefore(now);
    }
}
