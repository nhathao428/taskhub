package com.example.taskmanagement.config;

import com.example.taskmanagement.repository.UserRepository;
import com.example.taskmanagement.service.EmailService;
import com.example.taskmanagement.service.FixedOtpGenerator;
import com.example.taskmanagement.service.OtpGenerator;
import com.example.taskmanagement.service.SmtpEmailService;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.TestPropertySource;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Smoke test cho profile `dev`: application-dev.properties parse được, toàn bộ
 * bean của dev wire thành công, và DevTestAccountSeeder seed đúng tài khoản test.
 *
 * Datasource được override sang H2 để không cần Postgres — phần Postgres/Mailpit
 * thật do docker-compose lo.
 */
@SpringBootTest
@ActiveProfiles("dev")
@TestPropertySource(properties = {
        "spring.datasource.url=jdbc:h2:mem:devprofiletest;DB_CLOSE_DELAY=-1;DB_CLOSE_ON_EXIT=FALSE",
        "spring.datasource.driver-class-name=org.h2.Driver",
        "spring.datasource.username=sa",
        "spring.datasource.password=",
        "spring.jpa.hibernate.ddl-auto=create-drop",
        "spring.jpa.properties.hibernate.dialect=org.hibernate.dialect.H2Dialect",
        "spring.flyway.enabled=false",
        "server.port=0"
})
class DevProfileContextTest {

    @Autowired
    private OtpGenerator otpGenerator;

    @Autowired
    private EmailService emailService;

    @Autowired
    private UserRepository userRepository;

    @Test
    @DisplayName("dev: nạp FixedOtpGenerator và trả đúng 123456")
    void devProfile_wiresFixedOtp() {
        assertThat(otpGenerator).isInstanceOf(FixedOtpGenerator.class);
        assertThat(otpGenerator.generate()).isEqualTo("123456");
    }

    @Test
    @DisplayName("dev: EmailService là SmtpEmailService (Mailpit) thay vì Resend")
    void devProfile_wiresSmtpMailSender() {
        assertThat(emailService).isInstanceOf(SmtpEmailService.class);
    }

    @Test
    @DisplayName("dev: seed sẵn 4 tài khoản test đúng vai trò")
    void devProfile_seedsTestAccounts() {
        assertThat(userRepository.findByEmail("admin@taskhub.dev"))
                .hasValueSatisfying(u -> assertThat(u.getRole()).isEqualTo("ADMIN"));
        assertThat(userRepository.findByEmail("manager@taskhub.dev"))
                .hasValueSatisfying(u -> assertThat(u.getRole()).isEqualTo("MANAGER"));
        assertThat(userRepository.findByEmail("employee@taskhub.dev"))
                .hasValueSatisfying(u -> assertThat(u.getRole()).isEqualTo("EMPLOYEE"));
        assertThat(userRepository.findByEmail("employee2@taskhub.dev"))
                .hasValueSatisfying(u -> assertThat(u.getRole()).isEqualTo("EMPLOYEE"));
    }
}
