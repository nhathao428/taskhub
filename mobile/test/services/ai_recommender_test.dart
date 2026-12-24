import 'package:flutter_test/flutter_test.dart';
import 'package:task_management_system/services/api_service.dart';
import 'package:task_management_system/services/firebase/ai_recommender.dart';

void main() {
  final employees = [
    {'id': 1700000000000001, 'firstName': 'An', 'lastName': 'Nguyễn'},
    {'id': 1700000000000002, 'firstName': 'Bình', 'lastName': 'Trần'},
  ];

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
    late String prompt;
    await AiRecommender(generate: (p) async {
      prompt = p;
      return '[]';
    }).recommend(
        taskTitle: 'Gọi 0901234567',
        taskDescription: 'mail a.b@example.com',
        employees: employees,
        tasks: const [],
        attendance: const []);
    expect(prompt, isNot(contains('0901234567')));
    expect(prompt, isNot(contains('a.b@example.com')));
    expect(prompt, isNot(contains('1700000000000001')));
  });
}
