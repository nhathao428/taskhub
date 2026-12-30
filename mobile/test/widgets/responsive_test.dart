import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:task_management_system/main.dart';
import 'package:task_management_system/providers/auth_provider.dart';
import 'package:task_management_system/providers/data_provider.dart';
import 'package:task_management_system/services/api_service.dart';
import 'package:task_management_system/widgets/responsive.dart';

const _portrait = Size(390, 844);
const _landscape = Size(844, 390);

void _setSize(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
}

void main() {
  tearDown(ApiService.resetClient);

  Future<void> pumpRows(WidgetTester tester, Size size) async {
    _setSize(tester, size);
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: CardRows(children: [
          SizedBox(key: Key('a'), height: 40),
          SizedBox(key: Key('b'), height: 40),
        ]),
      ),
    ));
  }

  testWidgets('màn dọc xếp thẻ một cột', (tester) async {
    await pumpRows(tester, _portrait);
    final a = tester.getRect(find.byKey(const Key('a')));
    final b = tester.getRect(find.byKey(const Key('b')));
    expect(b.left, a.left);
    expect(b.top, greaterThan(a.bottom));
  });

  testWidgets('màn ngang xếp hai cột rộng bằng nhau', (tester) async {
    await pumpRows(tester, _landscape);
    final a = tester.getRect(find.byKey(const Key('a')));
    final b = tester.getRect(find.byKey(const Key('b')));
    expect(b.top, a.top);
    expect(b.width, a.width);
  });

  testWidgets('bảng trượt không tràn khi xoay ngang', (tester) async {
    _setSize(tester, _landscape);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                showAppSheet<void>(context, (_) => const SizedBox(height: 600)),
            child: const Text('mở'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('mở'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('xoay máy đổi menu dưới sang cạnh trái và giữ tab đang mở',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'jwt_token': 'jwt',
      'username': 'hao',
      'email': 'hao@example.com',
      'role': 'MANAGER',
    });
    ApiService.client =
        MockClient((_) async => http.Response('{"data":[]}', 200));
    _setSize(tester, _portrait);
    await tester.pumpWidget(App(auth: AuthProvider(), data: DataProvider()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(BottomNavigationBar), findsOneWidget);
    await tester.tap(find.byIcon(Icons.folder_outlined));
    await tester.pump(const Duration(milliseconds: 100));

    tester.view.physicalSize = _landscape;
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(BottomNavigationBar), findsNothing);
    expect(find.byIcon(Icons.folder_rounded), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
