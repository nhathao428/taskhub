package com.example.taskmanagement.mail;

import com.example.taskmanagement.exception.BusinessException;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Profile;
import org.springframework.mail.MailException;
import org.springframework.mail.SimpleMailMessage;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.stereotype.Component;

/**
 * Gửi OTP qua SMTP — ở dev trỏ vào Mailpit (localhost:1025, xem mail tại :8025).
 *
 * Chỉ hoạt động ở profile {@code dev}; profile khác dùng {@link ResendOtpMailSender}.
 */
@Component
@Profile("dev")
public class SmtpOtpMailSender implements OtpMailSender {

    private static final Logger log = LoggerFactory.getLogger(SmtpOtpMailSender.class);

    private final JavaMailSender mailSender;

    @Value("${app.mail.from:no-reply@taskhub.local}")
    private String from;

    public SmtpOtpMailSender(JavaMailSender mailSender) {
        this.mailSender = mailSender;
    }

    @Override
    public void sendOtp(String toEmail, String otp) {
        SimpleMailMessage message = new SimpleMailMessage();
        message.setFrom(from);
        message.setTo(toEmail);
        message.setSubject("TaskHub - Ma OTP dat lai mat khau");
        message.setText("""
                Ma OTP dat lai mat khau cua ban la: %s

                Ma co hieu luc trong 10 phut va chi dung duoc mot lan.
                Neu ban khong yeu cau doi mat khau, hay bo qua email nay.
                """.formatted(otp));
        try {
            mailSender.send(message);
            log.info("[DEV] Da gui OTP qua SMTP (Mailpit) toi {} — xem tai http://localhost:8025", toEmail);
        } catch (MailException ex) {
            log.error("[DEV] Khong gui duoc mail toi {} qua SMTP", toEmail, ex);
            throw new BusinessException("Không gửi được email đặt lại mật khẩu. Vui lòng thử lại sau.");
        }
    }
}
