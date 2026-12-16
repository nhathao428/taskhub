package com.example.taskmanagement.config;

import com.example.taskmanagement.mail.OtpMailSender;
import com.example.taskmanagement.mail.ResendOtpMailSender;
import com.example.taskmanagement.mail.SmtpOtpMailSender;
import com.example.taskmanagement.service.FixedOtpGenerator;
import com.example.taskmanagement.service.OtpGenerator;
import com.example.taskmanagement.service.RandomOtpGenerator;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.boot.autoconfigure.AutoConfigurations;
import org.springframework.boot.autoconfigure.mail.MailSenderAutoConfiguration;
import org.springframework.boot.test.context.runner.ApplicationContextRunner;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Chốt hợp đồng quan trọng nhất của branch này: hành vi OTP/mail CHỈ đổi ở
 * profile `dev`, mọi profile khác giữ nguyên cách cũ.
 *
 * Dùng ApplicationContextRunner nên không cần DB hay app context đầy đủ.
 */
class OtpProfileWiringTest {

    private final ApplicationContextRunner runner = new ApplicationContextRunner()
            .withUserConfiguration(
                    FixedOtpGenerator.class, RandomOtpGenerator.class,
                    SmtpOtpMailSender.class, ResendOtpMailSender.class)
            .withConfiguration(AutoConfigurations.of(MailSenderAutoConfiguration.class));

    @Test
    @DisplayName("profile dev: OTP cố định 123456 + gửi SMTP vào Mailpit")
    void devProfile_usesFixedOtpAndSmtp() {
        runner.withPropertyValues(
                        "spring.profiles.active=dev",
                        "app.auth.dev-otp=123456",
                        "spring.mail.host=localhost",
                        "spring.mail.port=1025")
                .run(context -> {
                    assertThat(context).hasSingleBean(OtpGenerator.class);
                    assertThat(context.getBean(OtpGenerator.class))
                            .isInstanceOf(FixedOtpGenerator.class);
                    assertThat(context.getBean(OtpGenerator.class).generate()).isEqualTo("123456");

                    assertThat(context).hasSingleBean(OtpMailSender.class);
                    assertThat(context.getBean(OtpMailSender.class))
                            .isInstanceOf(SmtpOtpMailSender.class);
                });
    }

    @Test
    @DisplayName("profile mặc định: OTP ngẫu nhiên + gửi qua Resend (hành vi cũ)")
    void defaultProfile_usesRandomOtpAndResend() {
        runner.run(context -> {
            assertThat(context).hasSingleBean(OtpGenerator.class);
            assertThat(context.getBean(OtpGenerator.class))
                    .isInstanceOf(RandomOtpGenerator.class);
            assertThat(context.getBean(OtpGenerator.class).generate()).isNotEqualTo("123456");

            assertThat(context).hasSingleBean(OtpMailSender.class);
            assertThat(context.getBean(OtpMailSender.class))
                    .isInstanceOf(ResendOtpMailSender.class);
        });
    }

    @Test
    @DisplayName("profile postgres (giống prod): vẫn là OTP ngẫu nhiên + Resend")
    void postgresProfile_keepsOldBehaviour() {
        runner.withPropertyValues("spring.profiles.active=postgres").run(context -> {
            assertThat(context.getBean(OtpGenerator.class))
                    .isInstanceOf(RandomOtpGenerator.class);
            assertThat(context.getBean(OtpMailSender.class))
                    .isInstanceOf(ResendOtpMailSender.class);
        });
    }

    @Test
    @DisplayName("profile test: không dính cấu hình dev")
    void testProfile_keepsOldBehaviour() {
        runner.withPropertyValues("spring.profiles.active=test").run(context -> {
            assertThat(context.getBean(OtpGenerator.class))
                    .isInstanceOf(RandomOtpGenerator.class);
            assertThat(context.getBean(OtpMailSender.class))
                    .isInstanceOf(ResendOtpMailSender.class);
        });
    }
}
