import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../i18n/language_provider.dart';
import '../models/employee.dart';
import '../models/task.dart';
import '../providers/data_provider.dart';
import '../services/data_source.dart';
import '../theme/app_theme.dart';

/// Mở danh sách nhân viên để giao, đổi người hoặc bỏ giao [task].
Future<void> assignTask(BuildContext context, Task task) async {
  final messenger = ScaffoldMessenger.of(context);
  final language = context.read<LanguageProvider>();

  final choice = await showModalBottomSheet<({Employee? employee})>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    constraints: const BoxConstraints(maxWidth: 560),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _EmployeePicker(selectedId: task.assignedToId),
  );
  if (choice == null || choice.employee?.employeeId == task.assignedToId) {
    return;
  }

  String message;
  var color = AppTheme.emerald500;
  try {
    await dataSource
        .updateTask(task.taskId, {'assignedToId': choice.employee?.employeeId});
    message = choice.employee == null
        ? language.tr('Đã bỏ giao công việc')
        : language
            .tr('Đã giao cho {name}', {'name': choice.employee!.fullName});
  } catch (e) {
    message = '$e';
    color = AppTheme.rose500;
  }
  messenger
      .showSnackBar(SnackBar(content: Text(message), backgroundColor: color));
}

/// Người được giao của một công việc, bấm vào để đổi.
class AssigneeChip extends StatelessWidget {
  final Task task;

  const AssigneeChip({super.key, required this.task});

  @override
  Widget build(BuildContext context) {
    final assigned = task.assignedToId != null;
    final color = assigned ? AppTheme.brand700 : AppTheme.brand600;
    return Semantics(
      container: true,
      button: true,
      child: Material(
        color: assigned ? AppTheme.brand50 : Colors.white,
        shape: StadiumBorder(
          side: BorderSide(
              color: assigned ? AppTheme.brand50 : AppTheme.brand600),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: () => assignTask(context, task),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                    assigned
                        ? Icons.person_rounded
                        : Icons.person_add_alt_1_rounded,
                    size: 14,
                    color: color),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    task.assignedToName ?? context.tr('Giao việc'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmployeePicker extends StatefulWidget {
  final int? selectedId;

  const _EmployeePicker({required this.selectedId});

  @override
  State<_EmployeePicker> createState() => _EmployeePickerState();
}

class _EmployeePickerState extends State<_EmployeePicker> {
  String _query = '';

  bool _matches(Employee e) => [e.fullName, e.position, e.department]
      .any((s) => s != null && s.toLowerCase().contains(_query));

  @override
  Widget build(BuildContext context) {
    final all = context.watch<DataProvider>().employees;
    final shown = all.where(_matches).toList()
      ..sort((a, b) => a.fullName.compareTo(b.fullName));

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: TextField(
                decoration: InputDecoration(
                  isDense: true,
                  prefixIcon: const Icon(Icons.search_rounded),
                  hintText: context.tr('Tìm nhân viên để giao'),
                ),
                onChanged: (v) =>
                    setState(() => _query = v.trim().toLowerCase()),
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.only(bottom: 12),
                children: [
                  if (widget.selectedId != null)
                    ListTile(
                      leading: const Icon(Icons.person_off_rounded,
                          color: AppTheme.rose500),
                      title: Text(context.tr('Bỏ giao')),
                      onTap: () => Navigator.pop(context, (employee: null)),
                    ),
                  for (final e in shown)
                    ListTile(
                      selected: e.employeeId == widget.selectedId,
                      leading: Icon(e.employeeId == widget.selectedId
                          ? Icons.radio_button_checked
                          : Icons.radio_button_off),
                      title: Text(e.fullName,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                        e.hasAccount
                            ? [e.position, e.department]
                                .whereType<String>()
                                .join(' · ')
                            : context
                                .tr('Chưa có tài khoản, sẽ không thấy việc'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => Navigator.pop(context, (employee: e)),
                    ),
                  if (shown.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(context.tr('Không tìm thấy nhân viên'),
                          textAlign: TextAlign.center),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
