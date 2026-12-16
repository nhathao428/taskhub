package com.example.taskmanagement.controller;

import com.example.taskmanagement.dto.ForgotPasswordRequest;
import com.example.taskmanagement.dto.ResetPasswordRequest;
import com.example.taskmanagement.exception.BusinessException;
import com.example.taskmanagement.service.PasswordResetService;
import com.example.taskmanagement.service.UserService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.*;
import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest
@ActiveProfiles("test")
class PasswordResetControllerTest {

    @Autowired
    private WebApplicationContext context;

    @MockitoBean
    private PasswordResetService passwordResetService;

    @MockitoBean
    private UserService userService;

    private MockMvc mockMvc;

    @BeforeEach
    void setUp() {
        mockMvc = MockMvcBuilders
                .webAppContextSetup(context)
                .apply(springSecurity())
                .build();
    }

    // ─── forgot-password ─────────────────────────────────────────────────────

    @Test
    @DisplayName("forgot-password: public endpoint, không cần token")
    void forgotPassword_isPublic() throws Exception {
        mockMvc.perform(post("/api/auth/forgot-password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {"email": "hao@example.com"}
                                """))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.success").value(true));

        verify(passwordResetService).requestOtp(any(ForgotPasswordRequest.class));
    }

    @Test
    @DisplayName("forgot-password: email lạ vẫn trả 200 với cùng thông điệp (anti-enumeration)")
    void forgotPassword_unknownEmail_sameGenericResponse() throws Exception {
        String expected = "Nếu email tồn tại trong hệ thống, mã OTP đã được gửi tới hộp thư của bạn.";

        mockMvc.perform(post("/api/auth/forgot-password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {"email": "khongcoai@example.com"}
                                """))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data").value(expected));

        mockMvc.perform(post("/api/auth/forgot-password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {"email": "hao@example.com"}
                                """))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data").value(expected));
    }

    @Test
    @DisplayName("forgot-password: email sai định dạng thì 400")
    void forgotPassword_invalidEmail_returns400() throws Exception {
        mockMvc.perform(post("/api/auth/forgot-password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {"email": "khong-phai-email"}
                                """))
                .andExpect(status().isBadRequest());

        verify(passwordResetService, never()).requestOtp(any());
    }

    // ─── reset-password ──────────────────────────────────────────────────────

    @Test
    @DisplayName("reset-password: OTP đúng + mật khẩu hợp lệ thì 200")
    void resetPassword_valid_returns200() throws Exception {
        mockMvc.perform(post("/api/auth/reset-password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {"email": "hao@example.com", "otp": "123456", "newPassword": "MatKhauMoi@1"}
                                """))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.success").value(true));

        verify(passwordResetService).resetPassword(any(ResetPasswordRequest.class));
    }

    @Test
    @DisplayName("reset-password: OTP không đúng 6 chữ số thì 400")
    void resetPassword_malformedOtp_returns400() throws Exception {
        mockMvc.perform(post("/api/auth/reset-password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {"email": "hao@example.com", "otp": "12ab", "newPassword": "MatKhauMoi@1"}
                                """))
                .andExpect(status().isBadRequest());

        verify(passwordResetService, never()).resetPassword(any());
    }

    @Test
    @DisplayName("reset-password: mật khẩu mới yếu thì 400 (không có đường vòng đặt mật khẩu yếu)")
    void resetPassword_weakPassword_returns400() throws Exception {
        mockMvc.perform(post("/api/auth/reset-password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {"email": "hao@example.com", "otp": "123456", "newPassword": "123456"}
                                """))
                .andExpect(status().isBadRequest());

        verify(passwordResetService, never()).resetPassword(any());
    }

    @Test
    @DisplayName("reset-password: service báo lỗi nghiệp vụ thì trả lỗi, không phải 200")
    void resetPassword_businessError_isPropagated() throws Exception {
        doThrow(new BusinessException("Mã OTP không đúng."))
                .when(passwordResetService).resetPassword(any(ResetPasswordRequest.class));

        mockMvc.perform(post("/api/auth/reset-password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {"email": "hao@example.com", "otp": "999999", "newPassword": "MatKhauMoi@1"}
                                """))
                .andExpect(status().is4xxClientError());
    }
}
