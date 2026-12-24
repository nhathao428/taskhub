/// Cấu hình lúc build, truyền bằng `--dart-define`.
class AppConfig {
  const AppConfig._();

  /// `rest` (mặc định): gọi backend Spring Boot, dùng chung dữ liệu với bản web.
  /// `firebase`: Firebase Auth + Cloud Firestore, dữ liệu riêng, không cần backend.
  static const String dataSource =
      String.fromEnvironment('DATA_SOURCE', defaultValue: 'rest');

  static bool get useFirebase => dataSource == 'firebase';

  /// Hai mục của `google-services.json`, có sẵn khi chạy với
  /// `--dart-define-from-file=google-services.json`.
  static const String googleServices =
      '${String.fromEnvironment('project_info')} ${String.fromEnvironment('client')}';

  /// Có giá trị (vd `10.0.2.2`) = dùng Firebase Emulator trên máy, không đụng
  /// tới project thật.
  static const String firebaseEmulatorHost =
      String.fromEnvironment('FIREBASE_EMULATOR_HOST');

  /// Debug token của App Check. Bỏ trống = tắt AI gợi ý ở chế độ Firebase,
  /// mọi tính năng khác vẫn chạy.
  static const String appCheckDebugToken =
      String.fromEnvironment('APP_CHECK_DEBUG_TOKEN');

  static const String geminiModel = String.fromEnvironment('GEMINI_MODEL',
      defaultValue: 'gemini-3.5-flash-lite');
}
