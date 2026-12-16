package com.example.taskmanagement.service;

import jakarta.mail.MessagingException;
import jakarta.mail.internet.MimeMessage;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Profile;
import org.springframework.mail.MailException;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.mail.javamail.MimeMessageHelper;
import org.springframework.stereotype.Service;

import java.nio.charset.StandardCharsets;

/**
 * Bản {@link EmailService} cho profile {@code dev}: gửi qua SMTP vào Mailpit
 * (localhost:1025, đọc thư tại http://localhost:8025) thay vì gọi Resend.
 *
 * Giữ nguyên hợp đồng của lớp cha — không throw, chỉ trả true/false — để
 * {@link PasswordResetService} không cần biết đang chạy profile nào.
 * Profile khác dùng {@link EmailService} gốc (Resend), xem {@code @Profile("!dev")}.
 */
@Service
@Profile("dev")
public class SmtpEmailService extends EmailService {

    private static final Logger log = LoggerFactory.getLogger(SmtpEmailService.class);

    private final JavaMailSender mailSender;
    private final String from;

    public SmtpEmailService(JavaMailSender mailSender,
                            @Value("${app.mail.from:no-reply@taskhub.local}") String from) {
        this.mailSender = mailSender;
        this.from = from;
    }

    @Override
    public boolean isConfigured() {
        return true;
    }

    @Override
    public boolean sendEmail(String to, String subject, String html) {
        try {
            MimeMessage message = mailSender.createMimeMessage();
            MimeMessageHelper helper = new MimeMessageHelper(message, StandardCharsets.UTF_8.name());
            helper.setFrom(from);
            helper.setTo(to);
            helper.setSubject(subject);
            helper.setText(html, true);
            mailSender.send(message);
            log.info("[DEV] Da gui email qua SMTP (Mailpit) — xem tai http://localhost:8025");
            return true;
        } catch (MailException | MessagingException e) {
            log.error("[DEV] Khong gui duoc email qua SMTP: {}", e.getMessage());
            return false;
        }
    }
}
