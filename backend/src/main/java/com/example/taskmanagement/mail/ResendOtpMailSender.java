package com.example.taskmanagement.mail;

import com.example.taskmanagement.exception.BusinessException;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Profile;
import org.springframework.http.MediaType;
import org.springframework.stereotype.Component;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientException;

import java.util.Map;

/**
 * Gửi OTP qua Resend HTTP API — hành vi mặc định cho mọi profile KHÁC {@code dev}.
 *
 * Dùng RestClient của spring-web nên không cần thêm SDK. API key đọc từ biến môi
 * trường {@code RESEND_API_KEY}, không bao giờ hardcode và không bao giờ log.
 */
@Component
@Profile("!dev")
public class ResendOtpMailSender implements OtpMailSender {

    private static final Logger log = LoggerFactory.getLogger(ResendOtpMailSender.class);

    private final RestClient restClient;
    private final String apiKey;
    private final String from;

    public ResendOtpMailSender(
            @Value("${app.mail.resend.api-key:}") String apiKey,
            @Value("${app.mail.resend.base-url:https://api.resend.com}") String baseUrl,
            @Value("${app.mail.from:no-reply@taskhub.local}") String from) {
        this.apiKey = apiKey;
        this.from = from;
        this.restClient = RestClient.builder().baseUrl(baseUrl).build();
    }

    @Override
    public void sendOtp(String toEmail, String otp) {
        if (apiKey == null || apiKey.isBlank()) {
            log.error("RESEND_API_KEY chưa được cấu hình — không thể gửi email đặt lại mật khẩu.");
            throw new BusinessException("Dịch vụ email chưa được cấu hình. Vui lòng liên hệ quản trị viên.");
        }
        Map<String, Object> payload = Map.of(
                "from", from,
                "to", new String[]{toEmail},
                "subject", "TaskHub - Mã OTP đặt lại mật khẩu",
                "text", "Mã OTP đặt lại mật khẩu của bạn là: " + otp
                        + "\n\nMã có hiệu lực trong 10 phút và chỉ dùng được một lần."
                        + "\nNếu bạn không yêu cầu đổi mật khẩu, hãy bỏ qua email này.");
        try {
            restClient.post()
                    .uri("/emails")
                    .header("Authorization", "Bearer " + apiKey)
                    .contentType(MediaType.APPLICATION_JSON)
                    .body(payload)
                    .retrieve()
                    .toBodilessEntity();
            log.info("Đã gửi OTP qua Resend tới {}", toEmail);
        } catch (RestClientException ex) {
            // Không log payload (chứa OTP) và không log apiKey.
            log.error("Gửi mail qua Resend thất bại cho {}", toEmail, ex);
            throw new BusinessException("Không gửi được email đặt lại mật khẩu. Vui lòng thử lại sau.");
        }
    }
}
