import 'package:flutter_test/flutter_test.dart';
import 'package:task_management_system/services/api_service.dart';
import 'package:task_management_system/services/firebase/ai_recommender.dart';

void main() {
  final employees = [
    {
      'id': 1700000000000001,
      'firstName': 'An',
      'lastName': 'Nguyễn',
      'department': 'Kỹ thuật',
      'skills': 'Flutter, Dart',
    },
    {'id': 1700000000000002, 'firstName': 'Bình', 'lastName': 'Trần'},
  ];

  Future<String> promptFor({String title = 'Việc', String? description}) async {
    late String prompt;
    await AiRecommender(generate: (p) async {
      prompt = p;
      return '[]';
    }).recommend(
        taskTitle: title,
        taskDescription: description,
        employees: employees,
        tasks: const [],
        attendance: const []);
    return prompt;
  }

  Future<List<int>> run(String answer) async {
    final list = await AiRecommender(generate: (_) async => answer).recommend(
        taskTitle: 'Việc',
        employees: employees,
        tasks: const [],
        attendance: const []);
    return list.map((s) => s.employeeId).toList();
  }

  test('đổi số thứ tự AI trả về thành đúng nhân viên, giữ thứ tự', () async {
    expect(
        await run('[{"employee":2,"rank":1,"reasoning":"hợp"},'
            '{"employee":1,"rank":2,"reasoning":"ổn"}]'),
        [1700000000000002, 1700000000000001]);
  });

  test('bỏ nhân viên AI bịa ra', () async {
    expect(await run('[{"employee":9},{"employee":0},{"employee":1}]'),
        [1700000000000001]);
  });

  test('AI trả về không phải JSON thì báo lỗi, không văng app', () {
    expect(run('xin lỗi'), throwsA(isA<ApiException>()));
  });

  test('che email và dãy số dài trước khi gửi ra ngoài', () async {
    final prompt = await promptFor(
        title: 'Gọi 0901234567', description: 'mail a.b@example.com');
    expect(prompt, isNot(contains('0901234567')));
    expect(prompt, isNot(contains('a.b@example.com')));
    expect(prompt, isNot(contains('1700000000000001')));
  });

  test('không gửi họ tên nhân viên ra ngoài, chỉ gửi mã NV', () async {
    final prompt = await promptFor();
    for (final e in employees) {
      expect(prompt, isNot(contains(e['firstName'] as String)));
      expect(prompt, isNot(contains(e['lastName'] as String)));
    }
    expect(prompt, contains('NV1'));
    expect(prompt, contains('NV2'));
  });

  test('vẫn gửi phòng ban và kỹ năng để AI so khớp được', () async {
    final prompt = await promptFor();
    expect(prompt, contains('Kỹ thuật'));
    expect(prompt, contains('Flutter, Dart'));
    // Ô trống của nhân viên thứ hai không được thành "null".
    expect(prompt, isNot(contains('null')));
    expect(prompt, contains('chưa có'));
  });

  test('ghép lại họ tên ở máy khi trả kết quả cho màn hình', () async {
    final list = await AiRecommender(
            generate: (_) async => '[{"employee":1,"rank":1}]')
        .recommend(
            taskTitle: 'Việc',
            employees: employees,
            tasks: const [],
            attendance: const []);
    expect(list.single.firstName, 'An');
    expect(list.single.lastName, 'Nguyễn');
  });
}
