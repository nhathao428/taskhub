import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:task_management_system/providers/auth_provider.dart';
import 'package:task_management_system/services/api_service.dart';

/// Chờ các Future nội bộ của provider (restore session, clear session) xong.
Future<void> settle() => Future<void>.delayed(Duration.zero);

/// `http.Response(String, ...)` mã hoá latin1 nên sẽ ném ArgumentError với
/// tiếng Việt có dấu. Dựng response bằng bytes UTF-8 giống backend thật.
http.Response jsonResponse(Object? body, int statusCode) => http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      statusCode,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ApiService.onUnauthorized = null;
  });

  tearDown(() {
    ApiService.resetClient();
    ApiService.onUnauthorized = null;
  });

  group('khôi phục phiên', () {
    test('đọc lại token đã lưu khi khởi động', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'jwt_token': 'jwt-abc',
        'username': 'hao',
        'email': 'hao@example.com',
      });

      final auth = AuthProvider();
      await settle();

      expect(auth.isAuthenticated, isTrue);
      expect(auth.user?.token, 'jwt-abc');
      expect(auth.user?.username, 'hao');
      expect(auth.sessionExpired, isFalse);
    });

    test('không có token thì ở trạng thái chưa đăng nhập', () async {
      final auth = AuthProvider();
      await settle();

      expect(auth.isAuthenticated, isFalse);
    });

    test('constructor đăng ký handler 401 vào ApiService', () async {
      final auth = AuthProvider();
      await settle();

      expect(ApiService.onUnauthorized, isNotNull);
      auth.dispose();
    });
  });

  group('đăng nhập', () {
    test('lưu token + thông tin tài khoản khi thành công', () async {
      ApiService.client = MockClient(
        (_) async => jsonResponse({
            'data': {
              'token': 'jwt-moi',
              'username': 'hao',
              'email': 'hao@example.com',
            }
          }, 200),
      );
      final auth = AuthProvider();
      await settle();

      final ok = await auth.login('hao@example.com', 'MatKhau@1');

      expect(ok, isTrue);
      expect(auth.isAuthenticated, isTrue);
      expect(await ApiService.getToken(), 'jwt-moi');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('username'), 'hao');
      expect(prefs.getString('email'), 'hao@example.com');
    });

    test('sai mật khẩu: trả false, giữ nguyên trạng thái chưa đăng nhập',
        () async {
      ApiService.client = MockClient(
        (_) async => jsonResponse({'error': 'Sai mật khẩu'}, 401),
      );
      final auth = AuthProvider();
      await settle();

      final ok = await auth.login('hao@example.com', 'sai');

      expect(ok, isFalse);
      expect(auth.isAuthenticated, isFalse);
      expect(auth.error, isNotNull);
      expect(auth.sessionExpired, isFalse,
          reason: 'sai mật khẩu không phải phiên hết hạn');
    });
  });

  group('token hết hạn → tự đăng xuất', () {
    Future<AuthProvider> loggedInProvider() async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'jwt_token': 'jwt-abc',
        'username': 'hao',
        'email': 'hao@example.com',
      });
      final auth = AuthProvider();
      await settle();
      expect(auth.isAuthenticated, isTrue);
      return auth;
    }

    test('xoá phiên, bật cờ sessionExpired và báo cho UI', () async {
      final auth = await loggedInProvider();
      var cleared = 0;
      auth.onSessionCleared = () => cleared++;

      auth.handleUnauthorized();
      await settle();

      expect(auth.isAuthenticated, isFalse);
      expect(auth.user, isNull);
      expect(auth.sessionExpired, isTrue);
      expect(cleared, 1);
    });

    test('xoá sạch token và dữ liệu tài khoản cũ khỏi bộ nhớ máy', () async {
      final auth = await loggedInProvider();

      auth.handleUnauthorized();
      await settle();

      final prefs = await SharedPreferences.getInstance();
      expect(await ApiService.getToken(), isNull);
      expect(prefs.getString('username'), isNull);
      expect(prefs.getString('email'), isNull);
    });

    test('nhiều 401 song song chỉ dọn phiên một lần', () async {
      final auth = await loggedInProvider();
      var cleared = 0;
      auth.onSessionCleared = () => cleared++;

      // Dashboard bắn 4 request cùng lúc → có thể nhận 4 lần 401.
      auth.handleUnauthorized();
      auth.handleUnauthorized();
      auth.handleUnauthorized();
      auth.handleUnauthorized();
      await settle();

      expect(cleared, 1);
      expect(auth.isAuthenticated, isFalse);
    });

    test('401 khi đang không đăng nhập là no-op', () async {
      final auth = AuthProvider();
      await settle();
      var cleared = 0;
      auth.onSessionCleared = () => cleared++;

      auth.handleUnauthorized();
      await settle();

      expect(cleared, 0);
      expect(auth.sessionExpired, isFalse);
    });

    test('401 thật sự từ ApiService kích hoạt tự đăng xuất', () async {
      final auth = await loggedInProvider();
      var cleared = 0;
      auth.onSessionCleared = () => cleared++;
      ApiService.client = MockClient(
        (_) async => jsonResponse({'error': 'expired'}, 401),
      );

      await expectLater(ApiService.getTasks(), throwsA(isA<ApiException>()));
      await settle();

      expect(auth.isAuthenticated, isFalse);
      expect(auth.sessionExpired, isTrue);
      expect(cleared, 1);
    });

    test('acknowledgeSessionExpired tắt cờ sau khi đã báo cho người dùng',
        () async {
      final auth = await loggedInProvider();
      auth.handleUnauthorized();
      await settle();
      expect(auth.sessionExpired, isTrue);

      auth.acknowledgeSessionExpired();

      expect(auth.sessionExpired, isFalse);
    });
  });

  group('đăng xuất thủ công', () {
    test('xoá phiên nhưng KHÔNG bật cờ sessionExpired', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'jwt_token': 'jwt-abc',
        'username': 'hao',
        'email': 'hao@example.com',
      });
      final auth = AuthProvider();
      await settle();
      var cleared = 0;
      auth.onSessionCleared = () => cleared++;

      await auth.logout();

      expect(auth.isAuthenticated, isFalse);
      expect(auth.sessionExpired, isFalse);
      expect(cleared, 1);
      expect(await ApiService.getToken(), isNull);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('username'), isNull);
    });
  });
}
