import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../i18n/language_provider.dart';
import '../models/employee.dart';
import '../providers/data_provider.dart';
import '../theme/app_theme.dart';
import 'responsive.dart';

/// Ô nhập nhóm kèm các nhóm đang có. Dự án và nhân viên khớp nhau theo đúng tên
/// nhóm, nên bấm chọn sẽ tránh gõ lệch.
class GroupInput extends StatelessWidget {
  final TextEditingController controller;
  final String hint;

  const GroupInput({super.key, required this.controller, required this.hint});

  @override
  Widget build(BuildContext context) {
    final groups = context.watch<DataProvider>().groups;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextFormField(
          controller: controller,
          maxLength: 100,
          decoration: InputDecoration(
            labelText: context.tr('Nhóm'),
            helperText: hint,
            helperMaxLines: 2,
            counterText: '',
          ),
        ),
        if (groups.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final g in groups)
                ActionChip(
                  label: Text(g),
                  onPressed: () => controller.text = g,
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Đổi nhóm của [employee]. Để trống là đưa ra khỏi nhóm.
Future<void> editEmployeeGroup(BuildContext context, Employee employee) async {
  final messenger = ScaffoldMessenger.of(context);
  final language = context.read<LanguageProvider>();
  final data = context.read<DataProvider>();
  final controller = TextEditingController(text: employee.group);

  final group = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(employee.fullName),
      content: SingleChildScrollView(
        child: GroupInput(
          controller: controller,
          hint: ctx.tr('Nhân viên chỉ thấy dự án cùng nhóm'),
        ),
      ),
      actions: [
        DialogButtons(
          cancelLabel: ctx.tr('Huỷ'),
          confirmLabel: ctx.tr('Lưu'),
          onCancel: () => Navigator.pop(ctx),
          onConfirm: () => Navigator.pop(ctx, controller.text.trim()),
        ),
      ],
    ),
  );
  if (group == null || group == (employee.group ?? '')) return;

  final error = await data.setEmployeeGroup(employee.employeeId, group);
  messenger.showSnackBar(SnackBar(
    content: Text(error ??
        language.tr('Đã lưu nhóm của {name}', {'name': employee.fullName})),
    backgroundColor: error == null ? AppTheme.emerald500 : AppTheme.rose500,
  ));
}
