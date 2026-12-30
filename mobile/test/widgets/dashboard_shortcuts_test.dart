import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:task_management_system/main.dart';
import 'package:task_management_system/models/attendance.dart';
import 'package:task_management_system/models/employee.dart';
import 'package:task_management_system/models/office_location.dart';
import 'package:task_management_system/models/project.dart';
import 'package:task_management_system/models/task.dart';
import 'package:task_management_system/models/user.dart';
import 'package:task_management_system/providers/auth_provider.dart';
import 'package:task_management_system/providers/data_provider.dart';
import 'package:task_management_system/services/data_source.dart';
import 'package:task_management_system/services/rest_data_source.dart';

/// [realtime] bật cho giống chế độ Firebase, tắt cho giống chế độ Spring Boot.
class _FakeSource implements DataSource {
  _FakeSource({required this.role, required this.realtime});
  final String role;
  final bool realtime;

  @override
  bool get isRealtime => realtime;
  @override
  bool get canManageTeam => realtime && role == 'MANAGER';
  @override
  int? get myEmployeeId => 1;
  @override
  set onSessionExpired(void Function()? handler) {}
  @override
  Future<User?> restoreSession() async =>
      User(token: 't', username: 'hao', email: 'hao@example.com', role: role);

  @override
  Stream<List<Employee>> watchEmployees() => Stream.value(const []);
  @override
  Stream<List<Project>> watchProjects() => Stream.value(const []);
  @override
  Stream<List<Attendance>> watchAttendance() => Stream.value(const []);
  @override
  Stream<List<Attendance>> watchMyAttendance() => Stream.value(const []);
  @override
  Stream<List<Task>> watchTasks() => Stream.value(_tasks);
  @override
  Stream<List<Task>> watchMyTasks() => Stream.value(_tasks);
  @override
  Future<List<OfficeLocation>> getOfficeLocations() async => const [];

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

final _tasks = [
  Task(taskId: 1, title: 'Việc chờ', status: 'pending'),
  Task(taskId: 2, title: 'Việc đang làm', status: 'in_progress'),
  Task(taskId: 3, title: 'Việc xong', status: 'completed'),
];
const _allTasks = ['Việc chờ', 'Việc đang làm', 'Việc xong'];

const _portrait = Size(390, 844);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => dataSource = RestDataSource());

  // Không dùng pumpAndSettle: bản đồ ở tab Chấm công không bao giờ đứng yên.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
  }

  Future<void> open(WidgetTester tester, String role,
      {bool realtime = false, Size size = _portrait}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    dataSource = _FakeSource(role: role, realtime: realtime);
    await tester.pumpWidget(App(auth: AuthProvider(), data: DataProvider()));
    await settle(tester);
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await settle(tester);
  }

  /// Ô bấm được mang chữ [label]. Tìm theo InkWell để bỏ qua nhãn trùng chữ (thanh
  /// dưới, nhãn thẻ việc). Thẻ đầu trang cũng có chữ "HOÀN THÀNH" nên lấy cái sau.
  Finder tappable(String label) =>
      find.ancestor(of: find.text(label), matching: find.byType(InkWell)).last;

  Future<void> tapCard(WidgetTester tester, String label) async {
    if (find.text(label).evaluate().isEmpty) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -400));
      await tester.pump();
    }
    await tester.ensureVisible(tappable(label));
    await tester.pump();
    await tester.tap(tappable(label));
    await settle(tester);
  }

  void expectTab(WidgetTester tester, int index) => expect(
      tester
          .widget<BottomNavigationBar>(find.byType(BottomNavigationBar))
          .currentIndex,
      index);

  void expectTasks(List<String> shown) {
    for (final title in _allTasks) {
      expect(find.text(title), shown.contains(title) ? findsOne : findsNothing,
          reason: title);
    }
  }

  for (final realtime in [false, true]) {
    final mode = realtime ? 'Firebase' : 'Spring Boot';

    for (final (label, tab, tasks) in [
      ('NHÂN VIÊN', 1, null),
      ('DỰ ÁN', 2, null),
      ('CÔNG VIỆC', 3, _allTasks),
      ('CHẤM CÔNG HÔM NAY', 4, null),
      ('Chờ xử lý', 3, ['Việc chờ']),
      ('Đang thực hiện', 3, ['Việc đang làm']),
      ('Hoàn thành', 3, ['Việc xong']),
    ]) {
      testWidgets('$mode, quản lý bấm "$label"', (tester) async {
        await open(tester, 'MANAGER', realtime: realtime);
        await tapCard(tester, label);
        expectTab(tester, tab);
        if (tasks != null) expectTasks(tasks);
      });
    }

    for (final (label, tab, tasks) in [
      ('Công việc của tôi', 2, _allTasks),
      ('CHỜ XỬ LÝ', 2, ['Việc chờ']),
      ('ĐANG LÀM', 2, ['Việc đang làm']),
      ('HOÀN THÀNH', 2, ['Việc xong']),
      ('CHẤM CÔNG THÁNG NÀY', 3, null),
      ('Chờ xử lý', 2, ['Việc chờ']),
      ('Đang thực hiện', 2, ['Việc đang làm']),
      ('Hoàn thành', 2, ['Việc xong']),
    ]) {
      testWidgets('$mode, nhân viên bấm "$label"', (tester) async {
        await open(tester, 'EMPLOYEE', realtime: realtime);
        await tapCard(tester, label);
        expectTab(tester, tab);
        if (tasks != null) expectTasks(tasks);
      });
    }
  }

  testWidgets('bấm ô Công việc sau khi đang lọc thì hiện lại tất cả',
      (tester) async {
    await open(tester, 'MANAGER');
    await tapCard(tester, 'Chờ xử lý');
    await tapText(tester, 'Tổng quan');
    await tapCard(tester, 'CÔNG VIỆC');
    expectTasks(_allTasks);
  });

  testWidgets('đổi tab bằng thanh dưới giữ nguyên bộ lọc đang chọn',
      (tester) async {
    await open(tester, 'MANAGER');
    await tapCard(tester, 'Chờ xử lý');
    await tapText(tester, 'Tổng quan');
    await tester.tap(find.byIcon(Icons.checklist_outlined));
    await settle(tester);
    expectTasks(['Việc chờ']);
  });

  testWidgets('nút lọc trong tab Công việc vẫn bấm được', (tester) async {
    await open(tester, 'MANAGER');
    await tester.tap(find.byIcon(Icons.checklist_outlined));
    await settle(tester);
    await tapCard(tester, 'Đang làm');
    expectTasks(['Việc đang làm']);
    await tapCard(tester, 'Tất cả');
    expectTasks(_allTasks);
  });

  testWidgets('máy hẹp: nút lọc vừa chọn nằm trọn trong màn', (tester) async {
    await open(tester, 'MANAGER', size: const Size(320, 640));
    await tapCard(tester, 'Hoàn thành');
    final chip = tester.getRect(tappable('Hoàn thành'));
    expect(chip.left, greaterThanOrEqualTo(0));
    expect(chip.right, lessThanOrEqualTo(320));
  });

  for (final role in ['MANAGER', 'EMPLOYEE']) {
    testWidgets('$role xoay ngang: bấm ô vẫn mở đúng tab, không tràn',
        (tester) async {
      await open(tester, role, size: const Size(740, 340));
      await tapCard(tester, 'Đang thực hiện');
      expectTasks(['Việc đang làm']);
      expect(tester.takeException(), isNull);
    });
  }
}
