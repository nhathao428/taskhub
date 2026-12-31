import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:task_management_system/i18n/language_provider.dart';
import 'package:task_management_system/models/task.dart';
import 'package:task_management_system/providers/data_provider.dart';
import 'package:task_management_system/screens/tasks_screen.dart';
import 'package:task_management_system/services/data_source.dart';
import 'package:task_management_system/services/rest_data_source.dart';

/// Nguồn dữ liệu giả: ghi lại lời gọi để kiểm tra nhân viên chỉ XIN đổi trạng
/// thái, còn quản lý mới là người duyệt.
class _FakeSource implements DataSource {
  _FakeSource({required this.manager, required this.tasks});

  final bool manager;
  List<Task> tasks;

  final statusRequests = <(int, String)>[];
  final reviews = <(int, bool)>[];

  @override
  bool get isRealtime => true;
  @override
  bool get canManageTeam => manager;
  @override
  bool get asksTaskStatusApproval => true;
  @override
  int? get myEmployeeId => 9;

  @override
  Stream<List<Task>> watchTasks() => Stream.value(tasks);
  @override
  Stream<List<Task>> watchMyTasks() => Stream.value(tasks);

  @override
  Future<Task> updateMyTaskStatus(int taskId, String status) async {
    statusRequests.add((taskId, status));
    // Server chỉ ghi pendingStatus, status giữ nguyên.
    return tasks.first = _task(pending: status);
  }

  @override
  Future<Task> reviewTaskStatus(int taskId, {required bool approve}) async {
    reviews.add((taskId, approve));
    return tasks.first =
        approve ? _task(status: 'in_progress') : _task();
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Task _task({String status = 'pending', String? pending}) => Task(
      taskId: 5,
      title: 'Toi uu trang gio hang',
      status: status,
      pendingStatus: pending,
      assignedToId: 1,
      assignedToName: 'Bui Khanh Linh',
    );

void main() {
  late _FakeSource source;

  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => dataSource = RestDataSource());

  Future<void> show(WidgetTester tester, {required bool mine}) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => LanguageProvider()),
        ChangeNotifierProvider(create: (_) => DataProvider()),
      ],
      child: MaterialApp(
        home: TasksScreen(mine: mine, filter: 'all', onFilter: (_) {}),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('nhân viên đổi trạng thái chỉ là gửi yêu cầu, chưa đổi thật',
      (tester) async {
    dataSource = source = _FakeSource(manager: false, tasks: [_task()]);
    await show(tester, mine: true);

    await tester.tap(find.text('Đổi trạng thái'));
    await tester.pumpAndSettle();
    expect(find.text('Xin đổi trạng thái'), findsOneWidget);
    expect(find.text('Quản lý duyệt xong thì trạng thái mới đổi'),
        findsOneWidget);

    // 'Đang làm' có cả ở nút lọc phía trên, nên chỉ bấm dòng trong tấm chọn.
    await tester.tap(find.widgetWithText(ListTile, 'Đang làm'));
    await tester.pumpAndSettle();

    expect(source.statusRequests, [(5, 'in_progress')]);
    expect(find.text('Đã gửi yêu cầu, chờ quản lý duyệt'), findsOneWidget);
    // Thẻ vẫn mang trạng thái cũ, kèm dấu đang chờ duyệt.
    expect(find.text('Chờ xử lý'), findsWidgets);
    expect(find.text('Chờ duyệt: Đang làm'), findsOneWidget);
  });

  testWidgets('nhân viên không có nút duyệt yêu cầu của chính mình',
      (tester) async {
    dataSource = source =
        _FakeSource(manager: false, tasks: [_task(pending: 'completed')]);
    await show(tester, mine: true);

    expect(find.text('Chờ duyệt: Hoàn thành'), findsOneWidget);
    expect(find.text('Duyệt'), findsNothing);
    expect(find.text('Từ chối'), findsNothing);
  });

  testWidgets('việc đang chờ duyệt được xếp lên đầu danh sách', (tester) async {
    dataSource = source = _FakeSource(manager: true, tasks: [
      Task(taskId: 1, title: 'Viec thuong', status: 'pending'),
      Task(
          taskId: 2,
          title: 'Viec cho duyet',
          status: 'pending',
          pendingStatus: 'completed'),
    ]);
    await show(tester, mine: false);

    final cho = tester.getTopLeft(find.text('Viec cho duyet')).dy;
    final thuong = tester.getTopLeft(find.text('Viec thuong')).dy;
    expect(cho, lessThan(thuong));
  });

  testWidgets('quản lý duyệt yêu cầu thì trạng thái mới đổi', (tester) async {
    dataSource = source =
        _FakeSource(manager: true, tasks: [_task(pending: 'in_progress')]);
    await show(tester, mine: false);

    expect(find.textContaining('Bui Khanh Linh'), findsWidgets);
    await tester.tap(find.text('Duyệt'));
    await tester.pumpAndSettle();

    expect(source.reviews, [(5, true)]);
    expect(find.text('Đã duyệt'), findsOneWidget);
  });

  testWidgets('quản lý từ chối thì công việc giữ nguyên trạng thái cũ',
      (tester) async {
    dataSource = source =
        _FakeSource(manager: true, tasks: [_task(pending: 'completed')]);
    await show(tester, mine: false);

    await tester.tap(find.text('Từ chối'));
    await tester.pumpAndSettle();

    expect(source.reviews, [(5, false)]);
    expect(find.text('Đã từ chối'), findsOneWidget);
    expect(find.text('Chờ duyệt: Hoàn thành'), findsNothing);
  });
}
