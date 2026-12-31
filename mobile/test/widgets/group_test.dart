import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:task_management_system/i18n/language_provider.dart';
import 'package:task_management_system/models/employee.dart';
import 'package:task_management_system/models/project.dart';
import 'package:task_management_system/providers/data_provider.dart';
import 'package:task_management_system/screens/employees_screen.dart';
import 'package:task_management_system/screens/projects_screen.dart';
import 'package:task_management_system/services/api_service.dart';
import 'package:task_management_system/services/data_source.dart';
import 'package:task_management_system/services/rest_data_source.dart';

class _FakeSource implements DataSource {
  final created = <Map<String, dynamic>>[];
  final groups = <(int, String)>[];
  Object? groupError;

  @override
  bool get isRealtime => false;

  @override
  Stream<List<Project>> watchProjects() => Stream.value([
        Project(
            projectId: 1,
            name: 'Web bán hàng',
            startDate: '2026-12-01',
            status: 'ongoing',
            group: 'Nhóm A'),
      ]);

  @override
  Stream<List<Employee>> watchEmployees() =>
      Stream.value([Employee(employeeId: 7, firstName: 'An', lastName: 'Lê')]);

  @override
  Future<Project> createProject(Map<String, dynamic> body) async {
    created.add(body);
    return Project.fromJson({...body, 'projectId': 2});
  }

  @override
  Future<Employee> setEmployeeGroup(int employeeId, String group) async {
    if (groupError != null) throw groupError!;
    groups.add((employeeId, group));
    return Employee(
        employeeId: employeeId, firstName: 'An', lastName: 'Lê', group: group);
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  late _FakeSource source;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dataSource = source = _FakeSource();
  });
  tearDown(() => dataSource = RestDataSource());

  Future<void> show(WidgetTester tester, Widget screen, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final data = DataProvider();
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => LanguageProvider()),
        ChangeNotifierProvider.value(value: data),
      ],
      child: MaterialApp(home: screen),
    ));
    await tester.runAsync(
        () => Future.wait([data.fetchEmployees(), data.fetchProjects()]));
    await tester.pumpAndSettle();
  }

  for (final (name, size) in [
    ('dọc', const Size(360, 640)),
    ('ngang', const Size(740, 340)),
  ]) {
    testWidgets('màn $name: tạo dự án, bấm chọn nhóm có sẵn', (tester) async {
      await show(tester, const ProjectsScreen(canManage: true), size);
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).at(0), 'Dự án mới');
      await tester.enterText(find.byType(TextFormField).at(2), '2026-12-30');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.widgetWithText(ActionChip, 'Nhóm A'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ActionChip, 'Nhóm A'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tạo'));
      await tester.pumpAndSettle();
      expect(source.created.single['group'], 'Nhóm A');
    });

    testWidgets('màn $name: xếp nhân viên vào nhóm', (tester) async {
      await show(tester, const EmployeesScreen(), size);
      await tester.tap(find.text('An Lê'));
      await tester.pumpAndSettle();
      expect(find.text('Chưa có nhóm'), findsOneWidget);
      await tester.ensureVisible(find.text('Đổi nhóm'));
      await tester.tap(find.text('Đổi nhóm'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), ' Nhóm A ');
      await tester.tap(find.text('Lưu'));
      await tester.pumpAndSettle();
      expect(source.groups, [(7, 'Nhóm A')]);
      expect(find.text('Đã lưu nhóm của An Lê'), findsOneWidget);

      await tester.tap(find.text('An Lê'));
      await tester.pumpAndSettle();
      expect(find.text('Nhóm: Nhóm A'), findsOneWidget);
    });
  }

  testWidgets('server từ chối thì báo lỗi, không đổi nhóm trên màn hình',
      (tester) async {
    source.groupError = ApiException('Bạn không có quyền', 403);
    await show(tester, const EmployeesScreen(), const Size(360, 640));
    await tester.tap(find.text('An Lê'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đổi nhóm'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Nhóm A');
    await tester.tap(find.text('Lưu'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Bạn không có quyền'), findsOneWidget);
  });
}
