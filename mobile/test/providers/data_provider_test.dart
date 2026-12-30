import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:task_management_system/models/employee.dart';
import 'package:task_management_system/providers/data_provider.dart';
import 'package:task_management_system/services/api_service.dart';
import 'package:task_management_system/services/data_source.dart';
import 'package:task_management_system/services/rest_data_source.dart';

class _FakeSource implements DataSource {
  final controller = StreamController<List<Employee>>.broadcast();
  var opened = 0;

  @override
  bool isRealtime = true;

  @override
  Stream<List<Employee>> watchEmployees() {
    opened++;
    return controller.stream;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Employee _employee(int id) => Employee.fromJson(
    {'employeeId': id, 'firstName': 'NV', 'lastName': '$id'});

void main() {
  late _FakeSource source;
  late DataProvider data;

  setUp(() {
    dataSource = source = _FakeSource();
    data = DataProvider();
  });
  tearDown(() => dataSource = RestDataSource());

  test('nhận tiếp thay đổi sau lần tải đầu', () async {
    final first = data.fetchEmployees();
    source.controller.add([_employee(1)]);
    await first;
    expect(data.employees, hasLength(1));

    source.controller.add([_employee(1), _employee(2)]);
    await pumpEventQueue();
    expect(data.employees, hasLength(2));
  });

  test('hai màn cùng xin một danh sách thì chỉ mở một stream', () async {
    final both = Future.wait([data.fetchEmployees(), data.fetchEmployees()]);
    source.controller.add([_employee(1)]);
    await both;
    expect(source.opened, 1);

    final refresh = data.fetchEmployees();
    source.controller.add([_employee(1)]);
    await refresh;
    expect(source.opened, 2);
  });

  test('REST: lần gọi sau luôn tải lại', () async {
    source.isRealtime = false;
    final both = Future.wait([data.fetchEmployees(), data.fetchEmployees()]);
    source.controller.add([_employee(1)]);
    await both;
    expect(source.opened, 2);
  });

  test('lỗi thì báo, có dữ liệu lại thì xoá lỗi', () async {
    final first = data.fetchEmployees();
    source.controller.addError(ApiException('mất mạng', 0));
    await first;
    expect(data.employeesError, contains('mất mạng'));

    source.controller.add([_employee(1)]);
    await pumpEventQueue();
    expect(data.employeesError, isNull);
  });

  test('đăng xuất thì ngừng nghe và dọn dữ liệu cũ', () async {
    final first = data.fetchEmployees();
    source.controller.add([_employee(1)]);
    await first;

    data.clearAll();
    source.controller.add([_employee(1)]);
    await pumpEventQueue();
    expect(data.employees, isEmpty);
    expect(source.controller.hasListener, isFalse);
  });
}
