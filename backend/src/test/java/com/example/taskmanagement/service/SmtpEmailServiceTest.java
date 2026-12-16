package com.example.taskmanagement.service;

import jakarta.mail.Session;
import jakarta.mail.internet.MimeMessage;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.mail.MailSendException;
import org.springframework.mail.javamail.JavaMailSender;

import java.util.Properties;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

@ExtendWith(MockitoExtension.class)
class SmtpEmailServiceTest {

    @Mock
    private JavaMailSender mailSender;

    private SmtpEmailService service;

    @BeforeEach
    void setUp() {
        service = new SmtpEmailService(mailSender, "no-reply@taskhub.local");
    }

    @Test
    @DisplayName("gửi HTML qua SMTP đúng người nhận/tiêu đề và trả true")
    void sendEmail_success_returnsTrue() throws Exception {
        stubMimeMessage();
        boolean sent = service.sendEmail("a@taskhub.dev", "Mã OTP", "<p>123456</p>");

        ArgumentCaptor<MimeMessage> captor = ArgumentCaptor.forClass(MimeMessage.class);
        verify(mailSender).send(captor.capture());
        MimeMessage msg = captor.getValue();
        assertThat(sent).isTrue();
        assertThat(msg.getAllRecipients()[0].toString()).isEqualTo("a@taskhub.dev");
        assertThat(msg.getSubject()).isEqualTo("Mã OTP");
        assertThat(msg.getFrom()[0].toString()).isEqualTo("no-reply@taskhub.local");
    }

    @Test
    @DisplayName("Mailpit lỗi → trả false, không throw (giữ hợp đồng EmailService)")
    void sendEmail_failure_returnsFalse() {
        stubMimeMessage();
        doThrow(new MailSendException("connection refused")).when(mailSender).send(any(MimeMessage.class));

        assertThat(service.sendEmail("a@taskhub.dev", "s", "<p>x</p>")).isFalse();
    }

    @Test
    @DisplayName("luôn coi là đã cấu hình (không cần RESEND_API_KEY)")
    void isConfigured_alwaysTrue() {
        assertThat(service.isConfigured()).isTrue();
    }

    private void stubMimeMessage() {
        when(mailSender.createMimeMessage())
                .thenReturn(new MimeMessage(Session.getInstance(new Properties())));
    }
}
