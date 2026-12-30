# 📱 TaskHub — Ứng dụng Di động

Ứng dụng di động cho TaskHub (Hệ thống Quản lý Công việc), xây dựng bằng **Flutter** và kết nối với backend Spring Boot qua REST API.

---

## 🛠️ Công nghệ sử dụng

| Thành phần | Công nghệ |
|---|---|
| Framework | Flutter 3.x |
| Ngôn ngữ | Dart ≥ 3.0 |
| HTTP Client | `http` ^1.2.2 |
| State Management | `provider` ^6.1.2 |
| Local Storage | `shared_preferences` ^2.3.2 |

---

## 📋 Yêu cầu

- **Flutter SDK** 3.x trở lên — [Hướng dẫn cài đặt Flutter](https://docs.flutter.dev/get-started/install)
- **Android Studio** (để chạy Android Emulator) hoặc **Xcode** (để chạy iOS Simulator, cần macOS)
- Backend Spring Boot đang chạy tại `http://localhost:5000`

---

## 🚀 Cài đặt & Chạy

```bash
# 1. Di chuyển vào thư mục mobile
cd mobile

# 2. Tải các gói phụ thuộc
flutter pub get

# 3. Kiểm tra môi trường Flutter
flutter doctor

# 4. Chạy ứng dụng trên emulator hoặc thiết bị thật
flutter run
```

> **Lưu ý:** Đảm bảo backend đang chạy và có thể truy cập từ thiết bị / emulator trước khi khởi động ứng dụng.

---

## ✨ Tính năng

| Tính năng | Mô tả |
|---|---|
| 🔐 Đăng nhập / Đăng ký | Xác thực bằng JWT, lưu token cục bộ với SharedPreferences |
| 📊 Dashboard thống kê | Tổng quan nhân viên, dự án, công việc, chấm công hôm nay |
| 👥 Quản lý nhân viên | Xem danh sách, thêm nhân viên mới |
| 📂 Quản lý dự án | Xem danh sách, tạo dự án mới |
| 📋 Quản lý công việc | Xem danh sách, tạo và cập nhật trạng thái công việc |
| 🕐 Chấm công | Check-in / Check-out, xem lịch sử chấm công. Chế độ Firebase: chụp mặt khi check-in, quản lý xem ảnh rồi duyệt, ảnh khoá xem sau 7 ngày |
| 🤖 AI Gợi ý | Nhập tiêu đề + kỹ năng, nhận top 5 nhân viên phù hợp |
| 💬 Chat nội bộ | Chat nhóm theo dự án và chat riêng, tin hiện ngay (chỉ ở chế độ Firebase) |

---

## 📁 Cấu trúc thư mục

```
mobile/
├── pubspec.yaml              # Cấu hình dự án và phụ thuộc
├── lib/
│   ├── main.dart             # Điểm vào ứng dụng, khai báo routes
│   ├── models/               # Data models
│   │   ├── user.dart
│   │   ├── employee.dart
│   │   ├── project.dart
│   │   ├── task.dart
│   │   ├── attendance.dart
│   │   └── employee_suggestion.dart
│   ├── services/             # API service
│   │   └── api_service.dart  # Tất cả HTTP requests + JWT interceptor
│   ├── providers/            # State management (Provider)
│   │   ├── auth_provider.dart
│   │   └── data_provider.dart
│   ├── screens/              # Các màn hình
│   │   ├── login_screen.dart
│   │   ├── register_screen.dart
│   │   ├── dashboard_screen.dart
│   │   ├── employees_screen.dart
│   │   ├── projects_screen.dart
│   │   ├── tasks_screen.dart
│   │   ├── attendance_screen.dart
│   │   └── ai_suggestions_screen.dart
│   └── widgets/              # Widget dùng chung
│       ├── loading_widget.dart
│       └── status_badge.dart
└── README.md
```

---

## 📦 Build & Phát hành

### Android

```bash
# Build APK (debug)
flutter build apk --debug

# Build APK (release)
flutter build apk --release
```

File APK sẽ nằm tại: `build/app/outputs/flutter-apk/app-release.apk`

### iOS (cần macOS + Xcode)

```bash
# Build cho iOS Simulator
flutter build ios --simulator
```

---

## 🔗 Kết nối Backend

Backend URL mặc định là `http://10.0.2.2:5000` (cho Android Emulator trỏ về localhost của máy host).

Để thay đổi URL khi build, truyền biến môi trường:

```bash
flutter run --dart-define=API_BASE_URL=http://192.168.1.x:5000
```

> **Khi dùng thiết bị thật:** Thay bằng địa chỉ IP thực của máy chạy backend trong cùng mạng LAN.

### Gọi backend qua HTTP thường (không HTTPS)

Backend local chạy HTTP thường, trong khi Android/iOS mặc định chặn cleartext.
Dự án đã cấu hình sẵn:

| Nền tảng | Cấu hình | Phạm vi cho phép HTTP |
|---|---|---|
| Android (debug) | `android/app/src/debug/` — `usesCleartextTraffic=true` + network security config permit-all | Mọi host, kể cả IP LAN `192.168.x.x` |
| Android (release) | `android/app/src/main/res/xml/network_security_config.xml` | Chỉ `10.0.2.2`, `10.0.3.2`, `localhost`, `127.0.0.1` — còn lại bắt buộc HTTPS |
| iOS | `ios/Runner/Info.plist` → `NSAppTransportSecurity` với `NSAllowsLocalNetworking` | Mạng nội bộ + `localhost`, `127.0.0.1` |

Cố ý **không** dùng `NSAllowsArbitraryLoads` / `usesCleartextTraffic` toàn cục ở
release để bản phát hành vẫn bắt buộc HTTPS.

### Quyền đã khai báo

| Quyền | Android | iOS | Dùng cho |
|---|---|---|---|
| Internet | `INTERNET` | (mặc định) | Gọi REST API |
| Vị trí | `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION` | `NSLocationWhenInUseUsageDescription` | Chấm công GPS / geofence quanh văn phòng |
| Camera | `CAMERA` | `NSCameraUsageDescription` | Chụp mặt khi check-in (chỉ ở chế độ Firebase) |

### Phiên đăng nhập hết hạn

Khi backend trả **401** trên request có kèm JWT, app tự động: xoá token và mọi
dữ liệu tài khoản cũ trong `SharedPreferences`, xoá cache dữ liệu đã tải, đóng
mọi màn đang mở và quay về màn đăng nhập kèm thông báo lý do.
Riêng 401 ở `login`/`register` chỉ là sai mật khẩu nên không kích hoạt luồng này.

---

## 🔧 Nếu terminal không nhận lệnh Flutter (Windows)

1. Tải Flutter SDK tại [Flutter docs](https://docs.flutter.dev/get-started/install/windows).
2. Giải nén vào thư mục ổn định, ví dụ: `C:\src\flutter`.
3. Thêm `C:\src\flutter\bin` vào biến môi trường `PATH`.
4. Mở terminal mới và chạy:
   - `flutter --version`
   - `flutter doctor`
5. Trong thư mục `mobile`, chạy:
   - `flutter pub get`
   - `flutter analyze`
   - `flutter test`
