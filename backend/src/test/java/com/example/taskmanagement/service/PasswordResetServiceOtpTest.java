package com.example.taskmanagement.service;

import com.example.taskmanagement.entity.PasswordResetToken;
import com.example.taskmanagement.entity.User;
import com.example.taskmanagement.repository.PasswordResetTokenRepository;
import com.example.taskmanagement.repository.UserRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.util.ReflectionTestUtils;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.HexFormat;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.contains;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/** PasswordResetService lấy OTP từ OtpGenerator được inject (dev: cố định, khác: ngẫu nhiên). */
@ExtendWith(MockitoExtension.class)
class PasswordResetServiceOtpTest {

    @Mock private UserRepository userRepository;
    @Mock private PasswordResetTokenRepository tokenRepository;
    @Mock private PasswordEncoder passwordEncoder;
    @Mock private EmailService emailService;

    private PasswordResetService service;

    @BeforeEach
    void setUp() {
        service = new PasswordResetService(userRepository, tokenRepository, passwordEncoder,
                emailService, new FixedOtpGenerator("123456"));
        ReflectionTestUtils.setField(service, "ttlMinutes", 10L);
        ReflectionTestUtils.setField(service, "maxAttempts", 5);
    }

    @Test
    @DisplayName("dùng OTP của generator: email chứa 123456, DB chỉ lưu SHA-256 hash")
    void requestReset_usesInjectedGenerator() throws Exception {
        User user = new User();
        user.setEmail("employee@taskhub.dev");
        when(userRepository.findByEmail("employee@taskhub.dev")).thenReturn(Optional.of(user));

        service.requestReset("employee@taskhub.dev");

        ArgumentCaptor<PasswordResetToken> saved = ArgumentCaptor.forClass(PasswordResetToken.class);
        verify(tokenRepository).save(saved.capture());
        String expectedHash = HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256")
                .digest("123456".getBytes(StandardCharsets.UTF_8)));
        assertThat(saved.getValue().getTokenHash()).isEqualTo(expectedHash).isNotEqualTo("123456");
        verify(emailService).sendEmail(eq("employee@taskhub.dev"), anyString(), contains("123456"));
    }

    @Test
    @DisplayName("email không tồn tại: không sinh OTP, không gửi mail")
    void requestReset_unknownEmail_sendsNothing() {
        when(userRepository.findByEmail("nobody@taskhub.dev")).thenReturn(Optional.empty());

        service.requestReset("nobody@taskhub.dev");

        verify(tokenRepository, never()).save(any());
        verify(emailService, never()).sendEmail(anyString(), anyString(), anyString());
    }
}
