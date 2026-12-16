import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:task_management_system/main.dart';
import 'package:task_management_system/providers/auth_provider.dart';
import 'package:task_management_system/providers/data_provider.dart';
import 'package:task_management_system/screens/dashboard_screen.dart';
import 'package:task_management_system/screens/login_screen.dart';
import 'package:task_management_system/services/api_service.dart';

http.Response jsonResponse(Object? body, int statusCode) => http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      statusCode,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AuthProvider auth;
  late DataProvider data;

  /// Bơm nhiều frame để hoàn tất transition mà không dùng pumpAndSettle —
  /// AttendanceScreen chứa flutter_map nên tile request khiến cây không bao giờ
  /// "settle" trong môi trường test.
  Future<void> pumpFrames(WidgetTester tester, {int frames = 8}) async {
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
  }

  /// Dựng App y như `main()`, gồm cả việc nối onSessionCleared.
  Future<void> pumpApp(WidgetTester tester) async {
    auth = AuthProvider();
    data = DataProvider();
    auth.onSessionCleared = () {
      data.clearAll();
      navigatorKey.currentState?.popUntil((route) => route.isFirst);
    };
    await tester.pumpWidget(App(auth: auth, data: data));
    await tester.pump();
  }

  /// Mock mặc định: `/api/auth/login` trả về user, các endpoint danh sách trả
  /// về mảng rỗng. Test nào cần 401 thì gán lại `ApiService.client`.
  MockClient defaultClient() => MockClient((request) async {
        if (request.url.path.endsWith('/auth/login')) {
          return jsonResponse({
            'data': {
              'token': 'jwt-moi',
              'username': 'hao',
              'email': 'hao@example.com',
            }
          }, 200);
        }
        return jsonResponse({'data': <dynamic>[]}, 200);
      });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ApiService.onUnauthorized = null;
    ApiService.client = defaultClient();
  });

  tearDown(() {
    ApiService.resetClient();
    ApiService.onUnauthorized = null;
  });

  testWidgets('chưa đăng nhập thì hiện màn đăng nhập', (tester) async {
    await pumpApp(tester);

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(DashboardScreen), findsNothing);
  });

  testWidgets('đăng nhập xong chỉ mở Dashboard MỘT lần', (tester) async {
    await pumpApp(tester);
    expect(find.byType(LoginScreen), findsOneWidget);

    await auth.login('hao@example.com', 'MatKhau@1');
    await tester.pump();

    // Lỗi cũ: cả LoginScreen._submit lẫn _AuthGate cùng push '/dashboard'
    // nên Dashboard xuất hiện 2 lần trong stack.
    expect(find.byType(DashboardScreen), findsOneWidget);
    expect(find.byType(LoginScreen), findsNothing);
  });

  testWidgets('đăng nhập không để lại route rác trong Navigator stack',
      (tester) async {
    await pumpApp(tester);

    await auth.login('hao@example.com', 'MatKhau@1');
    await tester.pump();

    // Dashboard là route gốc, không có gì chồng lên -> pop không được.
    expect(navigatorKey.currentState?.canPop(), isFalse);
  });

  testWidgets('token hết hạn (401) đưa người dùng về màn đăng nhập',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'jwt_token': 'jwt-het-han',
      'username': 'hao',
      'email': 'hao@example.com',
    });
    await pumpApp(tester);
    await tester.pump();
    expect(find.byType(DashboardScreen), findsOneWidget);

    // Backend bắt đầu từ chối token.
    ApiService.client =
        MockClient((_) async => jsonResponse({'error': 'expired'}, 401));
    try {
      await ApiService.getTasks();
    } on ApiException {
      // mong đợi
    }
    await tester.pump();
    await tester.pump();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(DashboardScreen), findsNothing);
    expect(auth.isAuthenticated, isFalse);
  });

  testWidgets('401 khi đang ở màn push chồng lên vẫn quay về đăng nhập',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'jwt_token': 'jwt-het-han',
      'username': 'hao',
      'email': 'hao@example.com',
    });
    await pumpApp(tester);
    await tester.pump();

    // Giả lập người dùng đang ở một màn được push (vd AI Gợi ý).
    navigatorKey.currentState?.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('man-push-chong-len')),
      ),
    );
    await pumpFrames(tester);
    expect(find.text('man-push-chong-len'), findsOneWidget);

    ApiService.client =
        MockClient((_) async => jsonResponse({'error': 'expired'}, 401));
    try {
      await ApiService.getTasks();
    } on ApiException {
      // mong đợi
    }
    // popUntil chạy sau khi _clearSession hoàn tất (async) nên cần đủ frame.
    await pumpFrames(tester, frames: 20);

    expect(find.text('man-push-chong-len'), findsNothing);
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('đăng xuất xoá dữ liệu đã cache của tài khoản cũ',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'jwt_token': 'jwt-abc',
      'username': 'hao',
      'email': 'hao@example.com',
    });
    await pumpApp(tester);
    await tester.pump();

    await data.fetchEmployees();
    await auth.logout();
    await tester.pump();

    expect(data.employees, isEmpty);
    expect(find.byType(LoginScreen), findsOneWidget);
  });
}
