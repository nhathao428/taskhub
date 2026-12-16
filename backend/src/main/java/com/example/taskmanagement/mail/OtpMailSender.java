package com.example.taskmanagement.mail;

/**
 * Cổng gửi mail OTP. Có hai hiện thực chọn theo profile:
 *
 * <ul>
 *   <li>{@code dev}  → {@link SmtpOtpMailSender} gửi SMTP vào Mailpit (localhost:1025)</li>
 *   <li>khác {@code dev} → {@link ResendOtpMailSender} gửi qua Resend HTTP API</li>
 * </ul>
 */
public interface OtpMailSender {

    /**
     * Gửi mã OTP tới email.
     *
     * @throws com.example.taskmanagement.exception.BusinessException khi không gửi được
     */
    void sendOtp(String toEmail, String otp);
}
