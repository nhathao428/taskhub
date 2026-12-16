import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:task_management_system/services/api_service.dart';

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

  group('lưu trữ token', () {
    test('saveToken rồi getToken trả đúng token vừa lưu', () async {
      await ApiService.saveToken('jwt-abc');

      expect(await ApiService.getToken(), 'jwt-abc');
    });

    test('getToken trả null khi chưa đăng nhập', () async {
      expect(await ApiService.getToken(), isNull);
    });

    test('clearToken xoá token', () async {
      await ApiService.saveToken('jwt-abc');

      await ApiService.clearToken();

      expect(await ApiService.getToken(), isNull);
    });

    test('clearSession xoá token và toàn bộ thông tin tài khoản cũ', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'jwt_token': 'jwt-abc',
        'username': 'hao',
        'email': 'hao@example.com',
      });

      await ApiService.clearSession();

      final prefs = await SharedPreferences.getInstance();
      expect(await ApiService.getToken(), isNull);
      expect(prefs.getString('username'), isNull);
      expect(prefs.getString('email'), isNull);
    });

    test('sessionKeys bao phủ mọi khoá mà login ghi xuống', () {
      expect(
        ApiService.sessionKeys,
        containsAll(<String>['jwt_token', 'username', 'email']),
      );
    });
  });

  group('gắn token vào request', () {
    test('gửi header Authorization: Bearer khi đã có token', () async {
      await ApiService.saveToken('jwt-abc');
      String? sentAuthHeader;
      ApiService.client = MockClient((request) async {
        sentAuthHeader = request.headers['Authorization'];
        return jsonResponse({'data': <dynamic>[]}, 200);
      });

      await ApiService.getEmployees();

      expect(sentAuthHeader, 'Bearer jwt-abc');
    });

    test('không gửi header Authorization khi chưa có token', () async {
      String? sentAuthHeader = 'sentinel';
      ApiService.client = MockClient((request) async {
        sentAuthHeader = request.headers['Authorization'];
        return jsonResponse({'data': <dynamic>[]}, 200);
      });

      await ApiService.getEmployees();

      expect(sentAuthHeader, isNull);
    });
  });

  group('token hết hạn (401)', () {
    test('request cần xác thực trả 401 → gọi onUnauthorized và ném 401',
        () async {
      await ApiService.saveToken('jwt-het-han');
      var unauthorizedCalls = 0;
      ApiService.onUnauthorized = () => unauthorizedCalls++;
      ApiService.client = MockClient(
        (_) async => jsonResponse({'error': 'expired'}, 401),
      );

      await expectLater(
        ApiService.getEmployees(),
        throwsA(
          isA<ApiException>().having((e) => e.statusCode, 'statusCode', 401),
        ),
      );
      expect(unauthorizedCalls, 1);
    });

    test('401 với body rỗng vẫn báo hết phiên chứ không vỡ vì parse JSON',
        () async {
      await ApiService.saveToken('jwt-het-han');
      var unauthorizedCalls = 0;
      ApiService.onUnauthorized = () => unauthorizedCalls++;
      ApiService.client = MockClient((_) async => http.Response('', 401));

      await expectLater(
        ApiService.getTasks(),
        throwsA(
          isA<ApiException>().having((e) => e.statusCode, 'statusCode', 401),
        ),
      );
      expect(unauthorizedCalls, 1);
    });

    test('login trả 401 (sai mật khẩu) KHÔNG kích hoạt onUnauthorized',
        () async {
      var unauthorizedCalls = 0;
      ApiService.onUnauthorized = () => unauthorizedCalls++;
      ApiService.client = MockClient(
        (_) async => jsonResponse({'error': 'Email hoặc mật khẩu không đúng'}, 401),
      );

      await expectLater(
        ApiService.login('a@b.com', 'sai'),
        throwsA(isA<ApiException>()),
      );
      expect(
        unauthorizedCalls,
        0,
        reason: 'sai mật khẩu không phải là phiên hết hạn',
      );
    });

    test('register trả 401 KHÔNG kích hoạt onUnauthorized', () async {
      var unauthorizedCalls = 0;
      ApiService.onUnauthorized = () => unauthorizedCalls++;
      ApiService.client = MockClient(
        (_) async => jsonResponse({'error': 'nope'}, 401),
      );

      await expectLater(
        ApiService.register('hao', 'a@b.com', 'x'),
        throwsA(isA<ApiException>()),
      );
      expect(unauthorizedCalls, 0);
    });

    test('lỗi 403 không bị nhầm thành phiên hết hạn', () async {
      await ApiService.saveToken('jwt-abc');
      var unauthorizedCalls = 0;
      ApiService.onUnauthorized = () => unauthorizedCalls++;
      ApiService.client = MockClient(
        (_) async => jsonResponse({'error': 'Không có quyền'}, 403),
      );

      await expectLater(
        ApiService.getEmployees(),
        throwsA(
          isA<ApiException>().having((e) => e.statusCode, 'statusCode', 403),
        ),
      );
      expect(unauthorizedCalls, 0);
    });

    test('request thành công không kích hoạt onUnauthorized', () async {
      await ApiService.saveToken('jwt-abc');
      var unauthorizedCalls = 0;
      ApiService.onUnauthorized = () => unauthorizedCalls++;
      ApiService.client = MockClient(
        (_) async => jsonResponse({'data': <dynamic>[]}, 200),
      );

      await ApiService.getEmployees();

      expect(unauthorizedCalls, 0);
    });
  });
}
