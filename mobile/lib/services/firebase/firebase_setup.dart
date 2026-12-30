import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../../config/app_config.dart';

Future<void> initFirebase() async {
  const host = AppConfig.firebaseEmulatorHost;
  const useEmulator = host != '';

  await Firebase.initializeApp(
    // Emulator không kiểm tra các giá trị này, chỉ cần đúng định dạng. Tiền tố
    // "demo-" bảo đảm không bao giờ chạm tới project thật.
    options: useEmulator
        ? const FirebaseOptions(
            apiKey: 'demo-key',
            appId: '1:1234567890:android:0123456789abcdef',
            messagingSenderId: '1234567890',
            projectId: 'demo-taskhub',
          )
        : parseGoogleServices(AppConfig.googleServices),
  );

  // Không giữ bản sao dữ liệu trên máy: Firestore dùng chung cache cho mọi tài
  // khoản, nên người đăng nhập sau có thể thấy dữ liệu của người trước. Đổi lại,
  // app cần mạng mới xem được dữ liệu, giống chế độ REST.
  FirebaseFirestore.instance.settings =
      const Settings(persistenceEnabled: false);

  if (useEmulator) {
    FirebaseFirestore.instance.useFirestoreEmulator(host, 8080);
    await FirebaseAuth.instance.useAuthEmulator(host, 9099);
    return;
  }

  if (AppConfig.appCheckDebugToken.isNotEmpty) {
    await FirebaseAppCheck.instance.activate(
      providerAndroid:
          const AndroidDebugProvider(debugToken: AppConfig.appCheckDebugToken),
      providerApple:
          const AppleDebugProvider(debugToken: AppConfig.appCheckDebugToken),
    );
  }
}

/// Flutter truyền các mục lồng nhau của file JSON vào app dưới dạng
/// `{khoá: giá trị}` không có dấu ngoặc kép, nên không dùng `jsonDecode` được.
FirebaseOptions parseGoogleServices(String text) {
  String read(String key) =>
      RegExp('\\b$key: ([^,}\\]\\s]+)').firstMatch(text)?.group(1) ??
      (throw StateError('Thiếu cấu hình Firebase ($key). Chạy lại với '
          '--dart-define-from-file=google-services.json'));

  return FirebaseOptions(
    apiKey: read('current_key'),
    appId: read('mobilesdk_app_id'),
    messagingSenderId: read('project_number'),
    projectId: read('project_id'),
  );
}
