import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:task_management_system/i18n/language_provider.dart';
import 'package:task_management_system/models/attendance.dart';
import 'package:task_management_system/models/employee.dart';
import 'package:task_management_system/models/task.dart';
import 'package:task_management_system/providers/data_provider.dart';
import 'package:task_management_system/services/api_service.dart';
import 'package:task_management_system/services/data_source.dart';
import 'package:task_management_system/services/rest_data_source.dart';
import 'package:task_management_system/widgets/assignee_chip.dart';
import 'package:task_management_system/widgets/pending_reviews.dart';

class _FakeSource implements DataSource {
  final updates = <Map<String, dynamic>>[];
  final reviews = <(int, bool)>[];
  Object? reviewError;

  @override
  bool get isRealtime => true;
  @override
  bool get canManageTeam => true;
  @override
  int? get myEmployeeId => 9;

  @override
  Stream<List<Employee>> watchEmployees() => Stream.value([
        Employee(employeeId: 1, firstName: 'An', lastName: 'Nguyễn'),
        Employee(
            employeeId: 2,
            firstName: 'Bình',
            lastName: 'Trần',
            department: 'Kế toán'),
        Employee(
            employeeId: 3, firstName: 'Chi', lastName: 'Lê', hasAccount: false),
      ]);

  @override
  Stream<List<Attendance>> watchAttendance() => Stream.value([
        _record(10, 1, 'An', 'PENDING_REVIEW'),
        _record(11, 9, 'Sếp', 'PENDING_REVIEW'),
        _record(12, 2, 'Bình', 'APPROVED'),
      ]);

  @override
  Future<Task> updateTask(int taskId, Map<String, dynamic> body) async {
    updates.add(body);
    return _task();
  }

  @override
  Future<void> reviewAttendance(int id, {required bool approve}) async {
    if (reviewError != null) throw reviewError!;
    reviews.add((id, approve));
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Attendance _record(int id, int employeeId, String name, String status) =>
    Attendance(
      attendanceId: id,
      employeeId: employeeId,
      employeeName: name,
      date: '2026-12-24',
      checkIn: '08:00:00',
      reviewStatus: status,
    );

Task _task({int? id, String? name}) => Task(
    taskId: 5,
    title: 'Việc',
    status: 'pending',
    assignedToId: id,
    assignedToName: name);

void main() {
  late _FakeSource source;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dataSource = source = _FakeSource();
  });
  tearDown(() => dataSource = RestDataSource());

  Future<void> show(WidgetTester tester, Widget child,
      {Size size = const Size(390, 844)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final data = DataProvider();
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => LanguageProvider()),
        ChangeNotifierProvider.value(value: data),
      ],
      child: MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: child))),
    ));
    await tester.runAsync(
        () => Future.wait([data.fetchEmployees(), data.fetchAttendance()]));
    await tester.pumpAndSettle();
  }

  for (final (name, size) in [
    ('dọc', const Size(360, 640)),
    ('ngang', const Size(740, 340)),
  ]) {
    testWidgets('màn $name: tìm rồi giao việc cho nhân viên', (tester) async {
      await show(tester, AssigneeChip(task: _task()), size: size);
      await tester.tap(find.text('Giao việc'));
      await tester.pumpAndSettle();
      expect(find.text('Bỏ giao'), findsNothing);

      await tester.enterText(find.byType(TextField), 'kế toán');
      await tester.pumpAndSettle();
      expect(find.text('An Nguyễn'), findsNothing);
      await tester.tap(find.text('Bình Trần'));
      await tester.pumpAndSettle();
      expect(source.updates, [
        {'assignedToId': 2}
      ]);
      expect(find.text('Đã giao cho Bình Trần'), findsOneWidget);
    });

    testWidgets('màn $name: danh sách chờ duyệt không tràn', (tester) async {
      await show(tester, const PendingReviews(), size: size);
      expect(find.text('Chờ duyệt (2)'), findsOneWidget);
    });
  }

  testWidgets('bỏ giao gửi null, chọn lại người cũ thì không ghi gì',
      (tester) async {
    await show(tester, AssigneeChip(task: _task(id: 1, name: 'An Nguyễn')));
    await tester.tap(find.text('An Nguyễn'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('An Nguyễn').last);
    await tester.pumpAndSettle();
    expect(source.updates, isEmpty);

    await tester.tap(find.text('An Nguyễn'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bỏ giao'));
    await tester.pumpAndSettle();
    expect(source.updates, [
      {'assignedToId': null}
    ]);
  });

  testWidgets('báo trước nhân viên chưa có tài khoản', (tester) async {
    await show(tester, AssigneeChip(task: _task()));
    await tester.tap(find.text('Giao việc'));
    await tester.pumpAndSettle();
    expect(find.text('Chưa có tài khoản, sẽ không thấy việc'), findsOneWidget);
  });

  testWidgets('duyệt được lượt của nhân viên, không có nút ở lượt của mình',
      (tester) async {
    await show(tester, const PendingReviews());
    expect(find.text('Duyệt'), findsOneWidget);
    expect(find.text('Lượt của bạn, cần quản lý khác duyệt'), findsOneWidget);

    await tester.tap(find.text('Duyệt'));
    await tester.pumpAndSettle();
    expect(source.reviews, [(10, true)]);
  });

  testWidgets('quản lý khác đã xử lý trước thì báo rõ', (tester) async {
    source.reviewError =
        ApiException('Lượt này đã được quản lý khác xử lý.', 409);
    await show(tester, const PendingReviews());
    await tester.tap(find.text('Từ chối'));
    await tester.pumpAndSettle();
    expect(find.text('Lượt này đã được quản lý khác xử lý.'), findsOneWidget);
  });
}
