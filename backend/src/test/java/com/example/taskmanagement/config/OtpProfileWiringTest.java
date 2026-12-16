package com.example.taskmanagement.config;

import com.example.taskmanagement.service.EmailService;
import com.example.taskmanagement.service.FixedOtpGenerator;
import com.example.taskmanagement.service.OtpGenerator;
import com.example.taskmanagement.service.RandomOtpGenerator;
import com.example.taskmanagement.service.SmtpEmailService;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.junit.jupiter.api.Test;
import org.springframework.boot.autoconfigure.AutoConfigurations;
import org.springframework.boot.autoconfigure.mail.MailSenderAutoConfiguration;
import org.springframework.boot.test.context.runner.ApplicationContextRunner;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Chốt hợp đồng: OTP/mail CHỈ đổi ở profile {@code dev}; mọi profile khác giữ
 * OTP ngẫu nhiên + Resend. Dùng ApplicationContextRunner nên không cần DB.
 */
class OtpProfileWiringTest {

    private final ApplicationContextRunner runner = new ApplicationContextRunner()
            .withUserConfiguration(FixedOtpGenerator.class, RandomOtpGenerator.class,
                    EmailService.class, SmtpEmailService.class)
            .withConfiguration(AutoConfigurations.of(MailSenderAutoConfiguration.class));

    @Test
    @DisplayName("dev: OTP cố định 123456 + email qua SMTP (Mailpit)")
    void devProfile_usesFixedOtpAndSmtp() {
        runner.withPropertyValues("spring.profiles.active=dev",
                        "spring.mail.host=localhost", "spring.mail.port=1025")
                .run(ctx -> {
                    assertThat(ctx).hasSingleBean(OtpGenerator.class);
                    assertThat(ctx.getBean(OtpGenerator.class).generate()).isEqualTo("123456");
                    assertThat(ctx).hasSingleBean(EmailService.class);
                    assertThat(ctx.getBean(EmailService.class)).isInstanceOf(SmtpEmailService.class);
                });
    }

    @ParameterizedTest(name = "profile ''{0}'' giữ hành vi cũ")
    @ValueSource(strings = {"default", "postgres", "test"})
    @DisplayName("profile khác dev: OTP ngẫu nhiên + Resend")
    void otherProfiles_keepRandomOtpAndResend(String profile) {
        runner.withPropertyValues("spring.profiles.active=" + profile).run(ctx -> {
            assertThat(ctx.getBean(OtpGenerator.class)).isInstanceOf(RandomOtpGenerator.class);
            assertThat(ctx).hasSingleBean(EmailService.class);
            assertThat(ctx.getBean(EmailService.class)).isNotInstanceOf(SmtpEmailService.class);
            assertThat(ctx).doesNotHaveBean(SmtpEmailService.class);
        });
    }
}
