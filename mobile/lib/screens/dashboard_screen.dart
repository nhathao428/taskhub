import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../i18n/language_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/data_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/aurora_background.dart';
import '../widgets/chat_button.dart';
import '../widgets/loading_widget.dart';
import '../widgets/responsive.dart';
import 'employees_screen.dart';
import 'projects_screen.dart';
import 'tasks_screen.dart';
import 'attendance_screen.dart';
import 'ai_suggestions_screen.dart';

enum _Tab { home, employees, projects, tasks, attendance }

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  _Tab _tab = _Tab.home;
  String _taskFilter = 'all';

  /// Giữ nguyên màn đang mở (vị trí cuộn, chữ đã nhập) khi xoay máy.
  final _stackKey = GlobalKey();

  void _open(_Tab tab, {String? taskFilter}) => setState(() {
        _tab = tab;
        _taskFilter = taskFilter ?? _taskFilter;
      });

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadAll());
  }

  void _loadAll() {
    final data = context.read<DataProvider>();
    final isManager =
        context.read<AuthProvider>().user?.isManagerOrAdmin ?? false;
    data.fetchProjects();
    if (isManager) {
      data.fetchEmployees();
      data.fetchTasks();
      data.fetchAttendance();
    } else {
      // Nhân viên: chỉ công việc được giao + chấm công của mình
      // (tránh gọi endpoint manager-only -> 403).
      data.fetchMyTasks();
      data.fetchMyAttendance();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isManager =
        context.watch<AuthProvider>().user?.isManagerOrAdmin ?? false;
    final tabs = [
      for (final t in _Tab.values)
        if (isManager || t != _Tab.employees) t
    ];
    // Vai trò đổi giữa chừng làm mất tab đang mở thì về Tổng quan.
    final index = tabs.contains(_tab) ? tabs.indexOf(_tab) : 0;
    final screens = [
      _DashboardHome(onOpen: _open),
      if (isManager) const EmployeesScreen(),
      ProjectsScreen(canManage: isManager),
      TasksScreen(
        mine: !isManager,
        filter: _taskFilter,
        onFilter: (f) => setState(() => _taskFilter = f),
      ),
      AttendanceScreen(mine: !isManager),
    ];

    final items = <BottomNavigationBarItem>[
      BottomNavigationBarItem(
        icon: const Icon(Icons.dashboard_outlined),
        activeIcon: const Icon(Icons.dashboard_rounded),
        label: context.tr('Tổng quan'),
      ),
      if (isManager)
        BottomNavigationBarItem(
          icon: const Icon(Icons.people_outline),
          activeIcon: const Icon(Icons.people_rounded),
          label: context.tr('Nhân viên'),
        ),
      BottomNavigationBarItem(
        icon: const Icon(Icons.folder_outlined),
        activeIcon: const Icon(Icons.folder_rounded),
        label: context.tr('Dự án'),
      ),
      BottomNavigationBarItem(
        icon: const Icon(Icons.checklist_outlined),
        activeIcon: const Icon(Icons.checklist_rounded),
        label: context.tr(isManager ? 'Công việc' : 'Công việc của tôi'),
      ),
      BottomNavigationBarItem(
        icon: const Icon(Icons.access_time_outlined),
        activeIcon: const Icon(Icons.access_time_filled_rounded),
        label: context.tr('Chấm công'),
      ),
    ];

    final stack = IndexedStack(key: _stackKey, index: index, children: screens);

    // Xoay ngang thì thanh dưới chiếm gần 1/4 chiều cao, nên chuyển menu sang
    // cạnh trái.
    if (isLandscapePhone(context)) {
      return Scaffold(
        body: Row(
          children: [
            _SideNav(
              items: items,
              index: index,
              onTap: (i) => _open(tabs[i]),
            ),
            Expanded(
              child: MediaQuery.removePadding(
                context: context,
                removeLeft: true,
                child: stack,
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      body: stack,
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border(
            top: BorderSide(color: AppTheme.slate200, width: 1),
          ),
        ),
        child: BottomNavigationBar(
          currentIndex: index,
          onTap: (i) => _open(tabs[i]),
          type: BottomNavigationBarType.fixed,
          backgroundColor: Colors.white,
          selectedItemColor: AppTheme.brand600,
          unselectedItemColor: AppTheme.slate400,
          elevation: 0,
          items: items,
        ),
      ),
    );
  }
}

class _SideNav extends StatelessWidget {
  final List<BottomNavigationBarItem> items;
  final int index;
  final ValueChanged<int> onTap;
  const _SideNav(
      {required this.items, required this.index, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(right: BorderSide(color: AppTheme.slate200)),
      ),
      child: SafeArea(
        right: false,
        child: SizedBox(
          width: 84,
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    for (var i = 0; i < items.length; i++)
                      _item(items[i], i == index, () => onTap(i)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _item(BottomNavigationBarItem item, bool selected, VoidCallback tap) {
    final color = selected ? AppTheme.brand600 : AppTheme.slate400;
    return Semantics(
      selected: selected,
      button: true,
      child: InkResponse(
        onTap: tap,
        radius: 40,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconTheme(
                data: IconThemeData(color: color, size: 24),
                child: selected ? item.activeIcon : item.icon,
              ),
              const SizedBox(height: 3),
              Text(
                item.label ?? '',
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontSize: 11.5,
                  height: 1.2,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashboardHome extends StatelessWidget {
  final void Function(_Tab tab, {String? taskFilter}) onOpen;
  const _DashboardHome({required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final data = context.watch<DataProvider>();
    final isManager = auth.user?.isManagerOrAdmin ?? false;

    final isLoading = isManager
        ? (data.loadingEmployees ||
            data.loadingProjects ||
            data.loadingTasks ||
            data.loadingAttendance)
        : (data.loadingTasks || data.loadingAttendance);

    final today = DateTime.now();
    final todayStr =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    final monthPrefix = todayStr.substring(0, 7);
    final attendanceToday =
        data.attendance.where((a) => a.date == todayStr).length;
    final attendanceThisMonth =
        data.attendance.where((a) => a.date.startsWith(monthPrefix)).length;

    final totalTasks = data.tasks.length;
    final doneTasks = data.tasks.where((t) => t.status == 'completed').length;
    final pendingTasks = data.tasks.where((t) => t.status == 'pending').length;
    final inProgressTasks =
        data.tasks.where((t) => t.status == 'in_progress').length;
    final pct = totalTasks > 0 ? (doneTasks * 100 ~/ totalTasks) : 0;

    return Scaffold(
      backgroundColor: AppTheme.slate50,
      appBar: AppBar(
        title: Text(context.tr('Bảng điều khiển')),
        actions: [
          IconButton(
            tooltip: context.tr('Đổi ngôn ngữ'),
            icon: Text(
              context.watch<LanguageProvider>().isVietnamese ? 'EN' : 'VI',
              style: const TextStyle(
                color: AppTheme.brand600,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
            onPressed: () {
              final lp = context.read<LanguageProvider>();
              lp.setLocale(lp.isVietnamese ? 'en' : 'vi');
            },
          ),
          // AI gợi ý phân công là chức năng cấp quản lý (gọi /api/suggestions
          // -> MANAGER/ADMIN). Ẩn với nhân viên để tránh nút lỗi 403.
          if (isManager)
            IconButton(
              icon: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.brand50,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.auto_awesome_rounded,
                    color: AppTheme.brand600, size: 18),
              ),
              tooltip: context.tr('AI Gợi ý'),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AiSuggestionsScreen()),
              ),
            ),
          const ChatButton(),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (v) {
              if (v == 'logout') context.read<AuthProvider>().logout();
            },
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'logout',
                child: Row(
                  children: [
                    const Icon(Icons.logout_rounded, size: 18),
                    const SizedBox(width: 10),
                    Text(context.trOnce('Đăng xuất')),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: isLoading
          ? LoadingWidget(message: context.tr('Đang tải dữ liệu...'))
          : RefreshIndicator(
              color: AppTheme.brand600,
              onRefresh: () async {
                final d = context.read<DataProvider>();
                await Future.wait([
                  d.fetchProjects(),
                  if (isManager) ...[
                    d.fetchEmployees(),
                    d.fetchTasks(),
                    d.fetchAttendance(),
                  ] else ...[
                    d.fetchMyTasks(),
                    d.fetchMyAttendance(),
                  ],
                ]);
              },
              child: PageBody(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                      kPagePadding, 4, kPagePadding, kPagePadding),
                  children: [
                    _HeroCard(
                      title: context.tr(isManager
                          ? 'Tổng quan hệ thống'
                          : 'Công việc của tôi'),
                      username: auth.user?.username ?? '',
                      totalTasks: totalTasks,
                      doneTasks: doneTasks,
                      pct: pct,
                      onTap: isManager
                          ? null
                          : () => onOpen(_Tab.tasks, taskFilter: 'all'),
                    ),
                    const SizedBox(height: 16),
                    LayoutBuilder(
                      builder: (context, box) => GridView(
                        shrinkWrap: true,
                        padding: EdgeInsets.zero,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: box.maxWidth >= 480 ? 4 : 2,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          // Cao cố định (theo cỡ chữ của máy) để bốn thẻ luôn bằng
                          // nhau, không giãn theo bề rộng màn.
                          mainAxisExtent:
                              64 + MediaQuery.textScalerOf(context).scale(44),
                        ),
                        children: isManager
                            ? [
                                _StatCard(
                                  icon: Icons.people_rounded,
                                  color: AppTheme.brand600,
                                  bgColor: AppTheme.brand50,
                                  title: context.tr('Nhân viên'),
                                  value: '${data.employees.length}',
                                  onTap: () => onOpen(_Tab.employees),
                                ),
                                _StatCard(
                                  icon: Icons.folder_rounded,
                                  color: AppTheme.sky500,
                                  bgColor: AppTheme.sky100,
                                  title: context.tr('Dự án'),
                                  value: '${data.projects.length}',
                                  onTap: () => onOpen(_Tab.projects),
                                ),
                                _StatCard(
                                  icon: Icons.checklist_rounded,
                                  color: AppTheme.emerald500,
                                  bgColor: AppTheme.emerald100,
                                  title: context.tr('Công việc'),
                                  value: '${data.tasks.length}',
                                  onTap: () =>
                                      onOpen(_Tab.tasks, taskFilter: 'all'),
                                ),
                                _StatCard(
                                  icon: Icons.access_time_filled_rounded,
                                  color: AppTheme.amber500,
                                  bgColor: AppTheme.amber100,
                                  title: context.tr('Chấm công hôm nay'),
                                  value: '$attendanceToday',
                                  onTap: () => onOpen(_Tab.attendance),
                                ),
                              ]
                            : [
                                _StatCard(
                                  icon: Icons.hourglass_empty_rounded,
                                  color: AppTheme.amber500,
                                  bgColor: AppTheme.amber100,
                                  title: context.tr('Chờ xử lý'),
                                  value: '$pendingTasks',
                                  onTap: () =>
                                      onOpen(_Tab.tasks, taskFilter: 'pending'),
                                ),
                                _StatCard(
                                  icon: Icons.play_arrow_rounded,
                                  color: AppTheme.brand600,
                                  bgColor: AppTheme.brand50,
                                  title: context.tr('Đang làm'),
                                  value: '$inProgressTasks',
                                  onTap: () => onOpen(_Tab.tasks,
                                      taskFilter: 'in_progress'),
                                ),
                                _StatCard(
                                  icon: Icons.task_alt_rounded,
                                  color: AppTheme.emerald500,
                                  bgColor: AppTheme.emerald100,
                                  title: context.tr('Hoàn thành'),
                                  value: '$doneTasks',
                                  onTap: () => onOpen(_Tab.tasks,
                                      taskFilter: 'completed'),
                                ),
                                _StatCard(
                                  icon: Icons.event_available_rounded,
                                  color: AppTheme.sky500,
                                  bgColor: AppTheme.sky100,
                                  title: context.tr('Chấm công tháng này'),
                                  value: '$attendanceThisMonth',
                                  onTap: () => onOpen(_Tab.attendance),
                                ),
                              ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    _TaskBreakdownCard(
                      tasks: data.tasks,
                      onOpen: (status) =>
                          onOpen(_Tab.tasks, taskFilter: status),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

/// Vùng bấm được bên trong một thẻ, gợn sóng theo đúng góc bo của thẻ.
class _Tappable extends StatelessWidget {
  final double radius;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final Widget child;
  const _Tappable({
    required this.radius,
    required this.padding,
    required this.onTap,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: onTap != null,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(radius),
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  final String title;
  final String username;
  final int totalTasks;
  final int doneTasks;
  final int pct;
  final VoidCallback? onTap;
  const _HeroCard({
    required this.title,
    required this.username,
    required this.totalTasks,
    required this.doneTasks,
    required this.pct,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      // Chiều cao tối thiểu: cỡ chữ hệ thống lớn thì thẻ cao thêm, không tràn.
      constraints:
          BoxConstraints(minHeight: isLandscapePhone(context) ? 120 : 152),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        boxShadow: AppTheme.softShadowMd,
      ),
      child: Stack(
        // Truyền chiều cao tối thiểu xuống để vùng bấm phủ kín thẻ.
        fit: StackFit.passthrough,
        children: [
          const Positioned.fill(
            child: AuroraBackground(
              fullScreen: true,
              child: SizedBox.shrink(),
            ),
          ),
          _Tappable(
            radius: 22,
            padding: const EdgeInsets.all(18),
            onTap: onTap,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(
                        children: [
                          Flexible(
                              child: Text(
                            title,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.3,
                            ),
                          )),
                          if (onTap != null)
                            const Icon(Icons.chevron_right_rounded,
                                color: Colors.white, size: 22),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        context.tr('Xin chào, {name}!', {
                          'name':
                              username.isEmpty ? context.tr('bạn') : username
                        }),
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.85),
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        context.tr('{total} công việc · {done} đã hoàn thành',
                            {'total': totalTasks, 'done': doneTasks}),
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.7),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.trending_up_rounded,
                              color: Colors.white, size: 16),
                          const SizedBox(width: 6),
                          Text(
                            context.tr('HOÀN THÀNH'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$pct%',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final Color bgColor;
  final String title;
  final String value;
  final VoidCallback onTap;

  const _StatCard({
    required this.icon,
    required this.color,
    required this.bgColor,
    required this.title,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.slate200),
        boxShadow: AppTheme.softShadow,
      ),
      child: _Tappable(
        radius: 18,
        padding: const EdgeInsets.all(14),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Tiêu đề dài (vd "CHẤM CÔNG HÔM NAY") phải co lại, nếu không
                // Row sẽ tràn ở máy màn hẹp (360dp trở xuống).
                Expanded(
                  child: Text(
                    title.toUpperCase(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                      color: AppTheme.slate500,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: color, size: 18),
                ),
              ],
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.slate900,
                    letterSpacing: -0.6,
                  ),
                ),
                const Icon(Icons.chevron_right_rounded,
                    color: AppTheme.slate400),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TaskBreakdownCard extends StatelessWidget {
  final List tasks;
  final ValueChanged<String> onOpen;
  const _TaskBreakdownCard({required this.tasks, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final pending = tasks.where((t) => t.status == 'pending').length;
    final progress = tasks.where((t) => t.status == 'in_progress').length;
    final done = tasks.where((t) => t.status == 'completed').length;
    final rows = [
      _TaskStatusRow(
          label: context.tr('Chờ xử lý'),
          count: pending,
          color: AppTheme.amber500,
          bgColor: AppTheme.amber100,
          onTap: () => onOpen('pending')),
      _TaskStatusRow(
          label: context.tr('Đang thực hiện'),
          count: progress,
          color: AppTheme.brand600,
          bgColor: AppTheme.brand50,
          onTap: () => onOpen('in_progress')),
      _TaskStatusRow(
          label: context.tr('Hoàn thành'),
          count: done,
          color: AppTheme.emerald500,
          bgColor: AppTheme.emerald100,
          onTap: () => onOpen('completed')),
    ];

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.slate200),
        boxShadow: AppTheme.softShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: AppTheme.brand50,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.pie_chart_rounded,
                    color: AppTheme.brand600, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  context.tr('Phân bố trạng thái công việc'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: AppTheme.slate900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (isLandscapePhone(context))
            Row(
              children: [
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(child: rows[i]),
                ],
              ],
            )
          else
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) const SizedBox(height: 8),
              rows[i],
            ],
        ],
      ),
    );
  }
}

class _TaskStatusRow extends StatelessWidget {
  final String label;
  final int count;
  final Color color;
  final Color bgColor;
  final VoidCallback onTap;

  const _TaskStatusRow({
    required this.label,
    required this.count,
    required this.color,
    required this.bgColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: bgColor.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: _Tappable(
        radius: 12,
        padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
        onTap: onTap,
        child: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  color: AppTheme.slate700,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: color,
                  fontSize: 13,
                ),
              ),
            ),
            const Icon(Icons.chevron_right_rounded,
                color: AppTheme.slate400, size: 18),
          ],
        ),
      ),
    );
  }
}
