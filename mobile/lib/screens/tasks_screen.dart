import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../i18n/language_provider.dart';
import '../widgets/empty_view.dart';
import '../providers/data_provider.dart';
import '../models/task.dart';
import '../services/data_source.dart';
import '../theme/app_theme.dart';
import '../widgets/assignee_chip.dart';
import '../widgets/loading_widget.dart';
import '../widgets/responsive.dart';
import '../widgets/review_buttons.dart';
import '../widgets/status_badge.dart';

class TasksScreen extends StatefulWidget {
  /// mine=true: nhân viên chỉ xem/cập nhật công việc được giao cho mình
  /// (gọi /api/tasks/me + PATCH status). mine=false: quản lý xem toàn bộ.
  final bool mine;

  /// Trạng thái đang lọc, hoặc 'all'. Dashboard giữ giá trị này để ô ở Tổng quan
  /// mở được thẳng danh sách đã lọc.
  final String filter;
  final ValueChanged<String> onFilter;

  const TasksScreen({
    super.key,
    this.mine = false,
    required this.filter,
    required this.onFilter,
  });

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  /// Các công việc đang gửi lệnh duyệt, để khoá nút trong lúc chờ.
  final _reviewing = <int>{};

  Future<void> _load() => widget.mine
      ? context.read<DataProvider>().fetchMyTasks()
      : context.read<DataProvider>().fetchTasks();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.read<DataProvider>().tasks.isEmpty) {
        _load();
      }
    });
  }

  List<Task> _filteredTasks(List<Task> tasks) {
    final list = widget.filter == 'all'
        ? [...tasks]
        : tasks.where((t) => t.status == widget.filter).toList();
    // Việc đang chờ duyệt lên đầu: quản lý thấy ngay việc cần xử lý, không phải
    // cuộn tìm trong danh sách dài.
    list.sort((a, b) {
      final wa = a.pendingStatus == null ? 1 : 0;
      final wb = b.pendingStatus == null ? 1 : 0;
      return wa.compareTo(wb);
    });
    return list;
  }

  void _showAddDialog() {
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final dueDateCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('Tạo công việc mới')),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: titleCtrl,
                  decoration: InputDecoration(labelText: ctx.tr('Tiêu đề *')),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? ctx.trOnce('Bắt buộc')
                      : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: descCtrl,
                  decoration: InputDecoration(labelText: ctx.tr('Mô tả')),
                  maxLines: 3,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: dueDateCtrl,
                  decoration: InputDecoration(
                      labelText: ctx.tr('Hạn hoàn thành (YYYY-MM-DD)')),
                ),
              ],
            ),
          ),
        ),
        actions: [
          DialogButtons(
            cancelLabel: ctx.tr('Huỷ'),
            confirmLabel: ctx.tr('Tạo'),
            onCancel: () => Navigator.pop(ctx),
            onConfirm: () async {
              if (!formKey.currentState!.validate()) return;
              Navigator.pop(ctx);
              final result = await context.read<DataProvider>().addTask({
                'title': titleCtrl.text.trim(),
                if (descCtrl.text.trim().isNotEmpty)
                  'description': descCtrl.text.trim(),
                if (dueDateCtrl.text.trim().isNotEmpty)
                  'dueDate': dueDateCtrl.text.trim(),
                'status': 'pending',
              });
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text(result != null
                    ? context.trOnce(
                        'Đã tạo công việc "{title}"', {'title': result.title})
                    : (context.read<DataProvider>().tasksError ??
                        context.trOnce('Tạo công việc thất bại'))),
                backgroundColor:
                    result != null ? AppTheme.emerald500 : AppTheme.rose500,
              ));
              if (result != null && dataSource.canManageTeam) {
                await assignTask(context, result);
              }
            },
          ),
        ],
      ),
    );
  }

  /// Nhân viên chỉ xin đổi trạng thái, quản lý duyệt mới có hiệu lực.
  bool get _needsApproval => widget.mine && dataSource.asksTaskStatusApproval;

  Future<void> _changeStatus(Task task) async {
    final dataProvider = context.read<DataProvider>();
    const statuses = ['pending', 'in_progress', 'completed'];
    final labels = {
      'pending': context.trOnce('Chờ xử lý'),
      'in_progress': context.trOnce('Đang làm'),
      'completed': context.trOnce('Hoàn thành'),
    };

    final selected = await showAppSheet<String>(
      context,
      (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
              context.trOnce(
                  _needsApproval ? 'Xin đổi trạng thái' : 'Cập nhật trạng thái'),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppTheme.slate900,
              )),
          if (_needsApproval) ...[
            const SizedBox(height: 4),
            Text(context.trOnce('Quản lý duyệt xong thì trạng thái mới đổi'),
                style: const TextStyle(
                    fontSize: 12.5, color: AppTheme.slate500, height: 1.35)),
          ],
          const SizedBox(height: 12),
          ...statuses.map((s) {
            final isCurrent = task.status == s;
            final isWanted = task.pendingStatus == s;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                tileColor: isCurrent ? AppTheme.brand50 : Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                      color: isCurrent ? AppTheme.brand600 : AppTheme.slate200),
                ),
                leading: Icon(
                  isCurrent
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  color: isCurrent ? AppTheme.brand600 : AppTheme.slate400,
                ),
                title: Text(labels[s] ?? s,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: isCurrent ? AppTheme.brand700 : AppTheme.slate900,
                    )),
                trailing: isWanted
                    ? Text(context.trOnce('Đang chờ duyệt'),
                        style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.amber500))
                    : null,
                onTap: () => Navigator.pop(ctx, s),
              ),
            );
          }),
        ],
      ),
    );

    if (selected == null || selected == task.status) return;
    final success = widget.mine
        ? await dataProvider.updateMyTaskStatus(task.taskId, selected)
        : await dataProvider.updateTask(task.taskId, {'status': selected});
    if (!mounted) return;
    final done = _needsApproval
        ? context.trOnce('Đã gửi yêu cầu, chờ quản lý duyệt')
        : context.trOnce('Đã cập nhật trạng thái');
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(success
          ? done
          : (dataProvider.tasksError ?? context.trOnce('Cập nhật thất bại'))),
      backgroundColor: success ? AppTheme.emerald500 : AppTheme.rose500,
    ));
  }

  /// Quản lý bấm Duyệt / Từ chối ngay trên thẻ công việc.
  Future<void> _reviewStatus(Task task, bool approve) async {
    final dataProvider = context.read<DataProvider>();
    setState(() => _reviewing.add(task.taskId));
    final success =
        await dataProvider.reviewTaskStatus(task.taskId, approve: approve);
    if (!mounted) return;
    setState(() => _reviewing.remove(task.taskId));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(success
          ? context.trOnce(approve ? 'Đã duyệt' : 'Đã từ chối')
          : (dataProvider.tasksError ?? context.trOnce('Cập nhật thất bại'))),
      backgroundColor: success ? AppTheme.emerald500 : AppTheme.rose500,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<DataProvider>();
    final tasks = _filteredTasks(data.tasks);

    return Scaffold(
      backgroundColor: AppTheme.slate50,
      appBar: AppBar(
        title:
            Text(context.tr(widget.mine ? 'Công việc của tôi' : 'Công việc')),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _load,
          ),
          const SizedBox(width: 4),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: Container(
            color: AppTheme.slate50,
            // Canh trái để các nút lọc thẳng hàng với tiêu đề và thẻ.
            alignment: Alignment.centerLeft,
            child: PageBody(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                    horizontal: kPagePadding, vertical: 8),
                child: Row(
                  children: [
                    _FilterChip(
                        label: context.tr('Tất cả'),
                        count: data.tasks.length,
                        selected: widget.filter == 'all',
                        onTap: () => widget.onFilter('all')),
                    _FilterChip(
                        label: context.tr('Chờ xử lý'),
                        count: data.tasks
                            .where((t) => t.status == 'pending')
                            .length,
                        selected: widget.filter == 'pending',
                        onTap: () => widget.onFilter('pending')),
                    _FilterChip(
                        label: context.tr('Đang làm'),
                        count: data.tasks
                            .where((t) => t.status == 'in_progress')
                            .length,
                        selected: widget.filter == 'in_progress',
                        onTap: () => widget.onFilter('in_progress')),
                    _FilterChip(
                        label: context.tr('Hoàn thành'),
                        count: data.tasks
                            .where((t) => t.status == 'completed')
                            .length,
                        selected: widget.filter == 'completed',
                        onTap: () => widget.onFilter('completed')),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      floatingActionButton: widget.mine
          ? null
          : FloatingActionButton.extended(
              // Các màn này cùng sống trong IndexedStack của Dashboard, nên FAB
              // phải có heroTag riêng, nếu không mọi lần push route sẽ ném
              // "multiple heroes share the same tag".
              heroTag: 'fab-tasks',
              onPressed: _showAddDialog,
              icon: const Icon(Icons.add_rounded),
              label: Text(context.tr('Tạo')),
            ),
      body: data.loadingTasks
          ? LoadingWidget(
              message: context.tr('Đang tải danh sách công việc...'))
          : data.tasksError != null
              ? _ErrorView(
                  error: data.tasksError!,
                  onRetry: _load,
                )
              : tasks.isEmpty
                  ? EmptyView(context.tr('Không có công việc nào'))
                  : RefreshIndicator(
                      // Đổi bộ lọc thì xem danh sách mới từ đầu.
                      key: ValueKey(widget.filter),
                      color: AppTheme.brand600,
                      onRefresh: _load,
                      child: CardList(
                        children: [
                          for (final task in tasks)
                            _TaskCard(
                              task: task,
                              onChangeStatus: () => _changeStatus(task),
                              // Chỉ quản lý mới duyệt được yêu cầu của người khác.
                              onReview: widget.mine || !dataSource.canManageTeam
                                  ? null
                                  : (approve) => _reviewStatus(task, approve),
                              reviewing: _reviewing.contains(task.taskId),
                            ),
                        ],
                      ),
                    ),
    );
  }
}

class _FilterChip extends StatefulWidget {
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_FilterChip> createState() => _FilterChipState();
}

class _FilterChipState extends State<_FilterChip> {
  @override
  void didUpdateWidget(_FilterChip old) {
    super.didUpdateWidget(old);
    if (!widget.selected || old.selected) return;
    // Máy hẹp không đủ chỗ cho bốn nút: nút vừa chọn mà bị khuất (bên phải hoặc
    // bên trái) thì cuộn vừa đủ để thấy.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Scrollable.ensureVisible(context,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
      Scrollable.ensureVisible(context,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart);
    });
  }

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: selected ? AppTheme.brand600 : Colors.white,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                  color: selected ? AppTheme.brand600 : AppTheme.slate200),
              boxShadow: selected ? AppTheme.brandGlow : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(widget.label,
                    style: TextStyle(
                      color: selected ? Colors.white : AppTheme.slate700,
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                    )),
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: selected
                        ? Colors.white.withValues(alpha: 0.25)
                        : AppTheme.slate100,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text('${widget.count}',
                      style: TextStyle(
                        color: selected ? Colors.white : AppTheme.slate500,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      )),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  final Task task;
  final VoidCallback onChangeStatus;

  /// null: người xem không có quyền duyệt yêu cầu của công việc này.
  final ValueChanged<bool>? onReview;
  final bool reviewing;

  const _TaskCard({
    required this.task,
    required this.onChangeStatus,
    this.onReview,
    this.reviewing = false,
  });

  static const _statusLabels = {
    'pending': 'Chờ xử lý',
    'in_progress': 'Đang làm',
    'completed': 'Hoàn thành',
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.slate200),
        boxShadow: AppTheme.softShadow,
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    task.title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14.5,
                      color: AppTheme.slate900,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                StatusBadge(status: task.status),
              ],
            ),
            if (task.description != null) ...[
              const SizedBox(height: 6),
              Text(
                task.description!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppTheme.slate500,
                  fontSize: 12.5,
                  height: 1.4,
                ),
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (task.projectName != null)
                        _ChipPill(
                          icon: Icons.folder_rounded,
                          text: task.projectName!,
                          color: AppTheme.sky500,
                          bg: AppTheme.sky100,
                        ),
                      if (task.dueDate != null)
                        _ChipPill(
                          icon: Icons.event_outlined,
                          text: task.dueDate!,
                          color: AppTheme.slate500,
                          bg: AppTheme.slate100,
                        ),
                      if (dataSource.canManageTeam) AssigneeChip(task: task),
                      if (task.pendingStatus != null)
                        _ChipPill(
                          icon: Icons.hourglass_top_rounded,
                          text:
                              '${context.tr('Chờ duyệt')}: ${context.tr(_statusLabels[task.pendingStatus] ?? task.pendingStatus!)}',
                          color: AppTheme.amber500,
                          bg: AppTheme.amber100,
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                TextButton.icon(
                  onPressed: onChangeStatus,
                  icon: const Icon(Icons.sync_rounded, size: 16),
                  label: Text(context.tr('Đổi trạng thái'),
                      style: const TextStyle(fontSize: 12.5)),
                  style: TextButton.styleFrom(
                    foregroundColor: AppTheme.brand600,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ],
            ),
            if (task.pendingStatus != null && onReview != null) ...[
              const Divider(height: 20, color: AppTheme.slate200),
              Text(
                '${task.assignedToName ?? context.tr('Nhân viên')} ${context.tr('xin chuyển sang')} '
                '${context.tr(_statusLabels[task.pendingStatus] ?? task.pendingStatus!)}',
                style: const TextStyle(
                    fontSize: 12.5, color: AppTheme.slate500, height: 1.35),
              ),
              const SizedBox(height: 8),
              ReviewButtons(onReview: reviewing ? null : onReview),
            ],
          ],
        ),
      ),
    );
  }
}

class _ChipPill extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  final Color bg;
  const _ChipPill({
    required this.icon,
    required this.text,
    required this.color,
    required this.bg,
  });
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: color,
                )),
          ),
        ],
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  final String error;
  final VoidCallback onRetry;
  const _ErrorView({required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: AppTheme.rose500.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Icon(Icons.error_outline_rounded,
                  color: AppTheme.rose500, size: 28),
            ),
            const SizedBox(height: 12),
            Text(error,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppTheme.slate700)),
            const SizedBox(height: 14),
            ElevatedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(context.tr('Thử lại'))),
          ],
        ),
      ),
    );
  }
}
