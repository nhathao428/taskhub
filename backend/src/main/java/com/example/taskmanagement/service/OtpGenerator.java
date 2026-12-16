package com.example.taskmanagement.service;

/** Sinh mã OTP 6 chữ số. Hiện thực được chọn theo profile đang chạy. */
public interface OtpGenerator {
    String generate();
}
