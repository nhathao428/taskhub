import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:firebase_ai/firebase_ai.dart';

import '../../config/app_config.dart';
import '../../models/employee_suggestion.dart';
import '../api_service.dart' show ApiException;

typedef _Json = Map<String, dynamic>;

/// AI gợi ý người nhận việc cho chế độ Firebase: gọi Gemini thẳng từ app qua
/// Firebase AI Logic. Prompt rút gọn từ `AiSuggestionService` của backend.
class AiRecommender {
  static const _topN = 5;
  static const _maxInput = 500;

  final Future<String> Function(String prompt) _generate;

  AiRecommender({Future<String> Function(String prompt)? generate})
      : _generate = generate ?? _callGemini;

  Future<List<EmployeeSuggestion>> recommend({
    required String taskTitle,
    String? taskDescription,
    required List<Map<String, dynamic>> employees,
    required List<Map<String, dynamic>> tasks,
    required List<Map<String, dynamic>> attendance,
  }) async {
    if (employees.isEmpty) return const [];
    final answer = await _generate(
        _prompt(taskTitle, taskDescription, employees, tasks, attendance));
    return _parse(answer, employees);
  }

  static Future<String> _callGemini(String prompt) async {
    if (AppConfig.appCheckDebugToken.isEmpty) {
      throw ApiException(
          'AI gợi ý chưa được bật ở chế độ Firebase (thiếu APP_CHECK_DEBUG_TOKEN).',
          503);
    }
    final model = FirebaseAI.googleAI().generativeModel(
      model: AppConfig.geminiModel,
      generationConfig: GenerationConfig(
        responseMimeType: 'application/json',
        responseSchema: Schema.array(
          items: Schema.object(properties: {
            'employee': Schema.integer(),
            'rank': Schema.integer(),
            'reasoning': Schema.string(),
          }),
        ),
      ),
    );
    try {
      final response = await model
          .generateContent([Content.text(prompt)]).timeout(
              const Duration(seconds: 60));
      return response.text ?? '';
    } on QuotaExceeded {
      throw ApiException(
          'AI tạm thời hết hạn mức gọi, vui lòng thử lại sau ít phút.', 429);
    } on FirebaseAIException catch (e) {
      throw ApiException('Gọi AI thất bại: ${e.message}', 502);
    }
  }

  static String _prompt(String title, String? description,
      List<_Json> employees, List<_Json> tasks, List<_Json> attendance) {
    final sb = StringBuffer()
      ..writeln('Bạn là trợ lý AI giúp quản lý chọn nhân viên phù hợp nhất để '
          'giao một công việc.')
      ..writeln('\n=== CÔNG VIỆC CẦN GIAO ===')
      ..writeln('- Tiêu đề: ${clean(title)}');
    if (description != null && description.trim().isNotEmpty) {
      sb.writeln('- Mô tả: ${clean(description)}');
    }

    sb.writeln('\n=== NHÂN VIÊN ===');
    // Gửi mã tạm NV1..NVn thay vì ID thật lẫn họ tên: ID dài 16 chữ số thì AI
    // dễ chép sai, còn họ tên là thông tin cá nhân, không cần cho việc so khớp
    // kỹ năng. Tên thật được ghép lại ở máy trong `_parse`.
    for (final (i, e) in employees.indexed) {
      final mine = tasks.where((t) => t['assignedToId'] == e['id']).toList();
      final done = mine.where((t) => t['status'] == 'completed').toList();
      final withDue = done
          .where((t) => t['dueDate'] != null && t['completedAt'] != null)
          .toList();
      final onTime = withDue.where((t) {
        final finished = (t['completedAt'] as Timestamp).toDate();
        final day = DateTime(finished.year, finished.month, finished.day);
        return !day.isAfter(DateTime.parse(t['dueDate'] as String));
      }).length;
      final days = attendance.where((a) => a['employeeId'] == e['id']).length;

      sb
        ..writeln('NV${i + 1}'
            ' | phòng ban: ${field(e['department'])}'
            ' | chức vụ: ${field(e['position'])}'
            ' | kỹ năng: ${field(e['skills'])}')
        ..writeln('   Đã hoàn thành ${done.length}/${mine.length} việc'
            ', đúng hạn $onTime/${withDue.length}'
            ', chấm công 30 ngày qua: $days lần');
    }

    sb
      ..writeln('\n=== HƯỚNG DẪN ===')
      ..writeln('Chọn tối đa $_topN người phù hợp nhất, xét theo thứ tự: '
          '(1) kỹ năng, chức vụ, phòng ban khớp với công việc; '
          '(2) tỷ lệ hoàn thành cao, ít việc tồn đọng; '
          '(3) hoàn thành đúng hạn; (4) chấm công đầy đủ. '
          'Không tính điểm số, hãy so sánh định tính.')
      ..write('Trả về mảng JSON theo thứ tự phù hợp giảm dần, mỗi phần tử gồm '
          '"employee" (số trong mã NV ở danh sách trên, vd NV2 thì ghi 2), '
          '"rank" (từ 1) và "reasoning" (lý do ngắn gọn bằng tiếng Việt). '
          'Trong "reasoning" hãy gọi người được chọn bằng mã NV, không đặt tên.');
    return sb.toString();
  }

  static List<EmployeeSuggestion> _parse(
      String answer, List<_Json> employees) {
    try {
      final result = <EmployeeSuggestion>[];
      for (final item in jsonDecode(answer) as List<dynamic>) {
        final number = (item['employee'] as num).toInt();
        if (number < 1 || number > employees.length) continue;
        final e = employees[number - 1];
        result.add(EmployeeSuggestion(
          employeeId: e['id'] as int,
          firstName: e['firstName'] as String,
          lastName: e['lastName'] as String,
          department: e['department'] as String?,
          rank: result.length + 1,
          reasoning: item['reasoning'] as String?,
        ));
      }
      return result;
    } on Object {
      throw ApiException('AI trả về kết quả không đọc được, thử lại nhé.', 502);
    }
  }

  static final _email = RegExp(r'[\w.%+-]+@[\w.-]+\.[A-Za-z]{2,}');
  static final _longNumber = RegExp(r'\+?\d{9,}');

  /// Bỏ xuống dòng, cắt độ dài, che email và dãy số dài (SĐT, CCCD, số thẻ)
  /// trước khi gửi ra dịch vụ bên ngoài.
  /// Như [clean] nhưng cho ô có thể trống của hồ sơ nhân viên.
  static String field(Object? value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? 'chưa có' : clean(text);
  }

  static String clean(String raw) {
    final text = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    final short = text.length > _maxInput ? text.substring(0, _maxInput) : text;
    return short
        .replaceAll(_email, '[EMAIL]')
        .replaceAll(_longNumber, '[SỐ]');
  }
}
