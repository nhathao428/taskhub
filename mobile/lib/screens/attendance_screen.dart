import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import '../i18n/language_provider.dart';
import '../models/attendance.dart';
import '../models/check_in_photo.dart';
import '../models/office_location.dart';
import '../providers/data_provider.dart';
import '../services/data_source.dart';
import '../theme/app_theme.dart';
import '../widgets/responsive.dart';
import '../widgets/check_in_photo_sheet.dart';
import '../widgets/pending_reviews.dart';
import 'check_in_photo_screen.dart';

class AttendanceScreen extends StatefulWidget {
  /// mine=true: nhân viên chỉ xem lịch sử chấm công của chính mình
  /// (gọi /api/attendance/me). mine=false: quản lý xem toàn bộ.
  /// Check-in/out luôn là self-service (resolve employee từ JWT).
  final bool mine;

  const AttendanceScreen({super.key, this.mine = false});

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  bool _busy = false;

  Future<void> _loadAttendance() => widget.mine
      ? context.read<DataProvider>().fetchMyAttendance()
      : context.read<DataProvider>().fetchAttendance();
  Position? _pos;
  bool _gpsLoading = false;
  String? _gpsError;
  List<OfficeLocation> _offices = [];
  final MapController _mapController = MapController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadAttendance();
      _loadOffices();
      _refreshPosition();
    });
  }

  Future<void> _loadOffices() async {
    try {
      final list = await dataSource.getOfficeLocations();
      if (!mounted) return;
      setState(() => _offices = list);
    } catch (_) {/* ignore */}
  }

  Future<void> _refreshPosition() async {
    // Tra cứu tất cả message cần dùng trước khi await, vì context không thể
    // dùng qua async gap (use_build_context_synchronously).
    final msgService =
        context.trOnce('Vui lòng bật Dịch vụ Định vị (Location).');
    final msgDenied = context.trOnce('Bạn từ chối quyền truy cập vị trí.');
    final msgPermanent =
        context.trOnce('Quyền vị trí bị tắt vĩnh viễn. Hãy bật trong cài đặt.');
    final msgTimeout = context
        .trOnce('Không lấy được vị trí GPS. Hãy ra chỗ thoáng rồi thử lại.');
    setState(() {
      _gpsLoading = true;
      _gpsError = null;
    });
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        throw msgService;
      }
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied) {
        throw msgDenied;
      }
      if (perm == LocationPermission.deniedForever) {
        throw msgPermanent;
      }
      // timeLimit là bắt buộc: không có nó, khi thiết bị không trả về được
      // toạ độ (máy ảo chưa có fix GPS, trong nhà, GPS yếu...) lời gọi này
      // treo vĩnh viễn, màn hình kẹt ở "Đang lấy GPS…" và nút Cập nhật bị
      // disable nên người dùng không thể thử lại.
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      if (!mounted) return;
      setState(() {
        _pos = p;
        _gpsLoading = false;
      });
      _mapController.move(LatLng(p.latitude, p.longitude), 16);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _gpsError = _gpsMessage(e, msgService, msgTimeout);
        _gpsLoading = false;
      });
    }
  }

  /// Đổi lỗi của plugin geolocator (vốn là tiếng Anh, vd
  /// "The location service on the device is disabled.") sang tiếng Việt.
  /// Các String do chính hàm này ném ra đã là tiếng Việt nên giữ nguyên.
  String _gpsMessage(Object e, String msgService, String msgTimeout) {
    if (e is String) return e;
    if (e is LocationServiceDisabledException) return msgService;
    if (e is TimeoutException) return msgTimeout;
    return msgTimeout;
  }

  double _distance(double lat1, double lng1, double lat2, double lng2) {
    const r = 6371000.0;
    final dLat = (lat2 - lat1) * pi / 180;
    final dLng = (lng2 - lng1) * pi / 180;
    final a = pow(sin(dLat / 2), 2) +
        cos(lat1 * pi / 180) * cos(lat2 * pi / 180) * pow(sin(dLng / 2), 2);
    return 2 * r * asin(sqrt(a));
  }

  ({OfficeLocation office, double distance, bool within})? get _nearest {
    if (_pos == null || _offices.isEmpty) return null;
    OfficeLocation? best;
    double bestDist = double.infinity;
    for (final o in _offices) {
      final d =
          _distance(_pos!.latitude, _pos!.longitude, o.latitude, o.longitude);
      if (d < bestDist) {
        bestDist = d;
        best = o;
      }
    }
    if (best == null) return null;
    return (
      office: best,
      distance: bestDist,
      within: bestDist <= best.radiusMeters
    );
  }

  Future<void> _doCheckInOut({required bool isCheckIn}) async {
    final baseKey = isCheckIn ? 'Check-in' : 'Check-out';
    final msgSuccess = context.trOnce('$baseKey thành công');
    final msgPending =
        context.trOnce('$baseKey thành công – chờ quản lý duyệt');
    // Template "Lỗi: {error}" với placeholder marker để format lại sau catch.
    const errMarker = '__ERR__';
    final errorTemplate = context.trOnce('Lỗi: {error}', {'error': errMarker});
    final scaffold = ScaffoldMessenger.of(context);
    final dataProvider = context.read<DataProvider>();

    final msgAlready =
        context.trOnce('Bạn đã check-in hôm nay và chưa check-out.');

    CheckInPhoto? photo;
    if (isCheckIn && dataSource.asksCheckInPhoto) {
      // Kiểm tra trước khi mở camera, đừng chụp mặt người ta rồi mới báo lỗi.
      final today = DateTime.now().toIso8601String().substring(0, 10);
      if (dataProvider.attendance.any((a) =>
          a.employeeId == dataSource.myEmployeeId &&
          a.date == today &&
          a.checkOut == null)) {
        scaffold.showSnackBar(SnackBar(
            content: Text(msgAlready), backgroundColor: AppTheme.rose500));
        return;
      }
      scaffold.clearSnackBars(); // đừng che nút ở màn chụp
      photo = await CheckInPhotoScreen.open(context, dataSource.myEmployeeId);
      if (photo == null || !mounted) return;
    }

    setState(() => _busy = true);
    try {
      Attendance? rec;
      final lat = _pos?.latitude;
      final lng = _pos?.longitude;
      final mocked = _pos?.isMocked == true;
      if (isCheckIn) {
        rec = await dataSource.checkInSelf(
          latitude: lat,
          longitude: lng,
          isMocked: mocked,
          photo: photo,
        );
      } else {
        rec = await dataSource.checkOutSelf(
          latitude: lat,
          longitude: lng,
          isMocked: mocked,
        );
      }
      if (!mounted) return;
      final pending = rec.reviewStatus == 'PENDING_REVIEW';
      scaffold.showSnackBar(SnackBar(
        content: Text(pending ? msgPending : msgSuccess),
        backgroundColor: pending ? AppTheme.amber500 : AppTheme.emerald500,
      ));
      widget.mine
          ? dataProvider.fetchMyAttendance()
          : dataProvider.fetchAttendance();
    } catch (e) {
      if (!mounted) return;
      scaffold.showSnackBar(SnackBar(
        content: Text(errorTemplate.replaceFirst(errMarker, '$e')),
        backgroundColor: AppTheme.rose500,
      ));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<DataProvider>();
    final today = DateTime.now();
    final todayStr =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    final todayList = data.attendance.where((a) => a.date == todayStr).toList()
      ..sort((a, b) => b.attendanceId.compareTo(a.attendanceId));
    final near = _nearest;

    final map = Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.slate200),
        boxShadow: AppTheme.softShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: FlutterMap(
        mapController: _mapController,
        options: MapOptions(
          initialCenter: _pos != null
              ? LatLng(_pos!.latitude, _pos!.longitude)
              : _offices.isNotEmpty
                  ? LatLng(_offices[0].latitude, _offices[0].longitude)
                  : const LatLng(10.7769, 106.7009),
          initialZoom: 15,
        ),
        children: [
          TileLayer(
            urlTemplate: 'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'com.example.taskmanagement',
          ),
          CircleLayer(
            circles: _offices
                .map((o) => CircleMarker(
                      point: LatLng(o.latitude, o.longitude),
                      radius: o.radiusMeters.toDouble(),
                      useRadiusInMeter: true,
                      color: AppTheme.brand500.withValues(alpha: 0.15),
                      borderColor: AppTheme.brand600,
                      borderStrokeWidth: 2,
                    ))
                .toList(),
          ),
          MarkerLayer(
            markers: [
              ..._offices.map((o) => Marker(
                    point: LatLng(o.latitude, o.longitude),
                    width: 36,
                    height: 36,
                    child: const Icon(Icons.location_on_rounded,
                        color: AppTheme.brand600, size: 32),
                  )),
              if (_pos != null)
                Marker(
                  point: LatLng(_pos!.latitude, _pos!.longitude),
                  width: 40,
                  height: 40,
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppTheme.rose500,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3),
                      boxShadow: [
                        BoxShadow(
                          color: AppTheme.rose500.withValues(alpha: 0.5),
                          blurRadius: 14,
                        ),
                      ],
                    ),
                    child: const Icon(Icons.my_location_rounded,
                        color: Colors.white, size: 16),
                  ),
                ),
            ],
          ),
        ],
      ),
    );

    final gpsCard = Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.slate200),
        boxShadow: AppTheme.softShadow,
      ),
      child: SingleChildScrollView(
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
                  child: const Icon(Icons.my_location_rounded,
                      size: 16, color: AppTheme.brand600),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(context.tr('Vị trí GPS'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppTheme.slate900,
                        fontSize: 14.5,
                      )),
                ),
                TextButton.icon(
                  onPressed: _gpsLoading ? null : _refreshPosition,
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: Text(context.tr('Cập nhật'),
                      style: const TextStyle(fontSize: 12.5)),
                ),
              ],
            ),
            if (_gpsLoading)
              Padding(
                padding: const EdgeInsets.only(top: 6, left: 42),
                child: Text(context.tr('Đang lấy GPS…'),
                    style: const TextStyle(
                        color: AppTheme.slate500, fontSize: 12.5)),
              ),
            if (_gpsError != null)
              Padding(
                padding: const EdgeInsets.only(top: 6, left: 42),
                child: Text(_gpsError!,
                    style:
                        const TextStyle(color: AppTheme.rose500, fontSize: 12)),
              ),
            if (_pos != null)
              Padding(
                padding: const EdgeInsets.only(top: 6, left: 42),
                child: Text(
                  '${_pos!.latitude.toStringAsFixed(6)}, '
                  '${_pos!.longitude.toStringAsFixed(6)}'
                  '${_pos!.isMocked ? "  ⚠ mock detected" : ""}',
                  style: const TextStyle(
                      fontSize: 12,
                      fontFamily: 'monospace',
                      color: AppTheme.slate700),
                ),
              ),
            if (near != null)
              Container(
                margin: const EdgeInsets.only(top: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: near.within
                      ? AppTheme.emerald100.withValues(alpha: 0.6)
                      : AppTheme.amber100.withValues(alpha: 0.6),
                  border: Border.all(
                      color: near.within
                          ? AppTheme.emerald500
                          : AppTheme.amber500),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(
                      near.within
                          ? Icons.check_circle_rounded
                          : Icons.warning_amber_rounded,
                      color:
                          near.within ? AppTheme.emerald500 : AppTheme.amber500,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        near.within
                            ? context.tr('{office} – {dist}m (trong vùng)', {
                                'office': near.office.name,
                                'dist': near.distance.round(),
                              })
                            : context.tr(
                                '{office} – {dist}m / {max}m (ngoài vùng, sẽ chờ duyệt)',
                                {
                                    'office': near.office.name,
                                    'dist': near.distance.round(),
                                    'max': near.office.radiusMeters,
                                  }),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: near.within
                              ? const Color(0xFF065F46)
                              : const Color(0xFF92400E),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (_offices.isEmpty && !_gpsLoading)
              Padding(
                padding: const EdgeInsets.only(top: 8, left: 42),
                child: Text(
                    context.tr(
                        'Chưa có văn phòng nào được cấu hình. Liên hệ quản lý.'),
                    style: const TextStyle(
                        color: AppTheme.slate500, fontSize: 12)),
              ),
          ],
        ),
      ),
    );

    final buttons = Row(
      children: [
        Expanded(
          child: ElevatedButton.icon(
            icon: const Icon(Icons.login_rounded, size: 18),
            label: const Text('Check-in'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.emerald500,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: _busy ? null : () => _doCheckInOut(isCheckIn: true),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: ElevatedButton.icon(
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: const Text('Check-out'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.amber500,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: _busy ? null : () => _doCheckInOut(isCheckIn: false),
          ),
        ),
      ],
    );

    return Scaffold(
      backgroundColor: AppTheme.slate50,
      appBar: AppBar(
        title: Text(context.tr('Chấm công')),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () {
              _loadAttendance();
              _loadOffices();
              _refreshPosition();
            },
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: PageBody(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(kPagePadding, 4, kPagePadding, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (isLandscapePhone(context))
                SizedBox(
                  height: 232,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: map),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(child: gpsCard),
                            const SizedBox(height: 12),
                            buttons,
                          ],
                        ),
                      ),
                    ],
                  ),
                )
              else ...[
                SizedBox(height: 240, child: map),
                const SizedBox(height: 12),
                gpsCard,
                const SizedBox(height: 12),
                buttons,
              ],
              const SizedBox(height: 20),

              if (dataSource.canManageTeam) const PendingReviews(),

              _SectionHeader(
                  icon: Icons.today_rounded,
                  title: context.tr('Chấm công hôm nay'),
                  count: todayList.length),
              const SizedBox(height: 8),
              if (todayList.isEmpty)
                _EmptyHint(text: context.tr('Chưa có bản ghi hôm nay'))
              else
                CardRows(
                  gap: 8,
                  children: [
                    for (final a in todayList) _AttendanceCard(attendance: a),
                  ],
                ),

              const SizedBox(height: 20),
              _SectionHeader(
                  icon: Icons.history_rounded,
                  title: context.tr('Lịch sử chấm công'),
                  count: data.attendance.length),
              const SizedBox(height: 8),
              if (data.attendance.isEmpty)
                _EmptyHint(text: context.tr('Không có dữ liệu chấm công'))
              else
                CardRows(
                  gap: 8,
                  children: [
                    for (final a in data.attendance.reversed.take(20))
                      _AttendanceCard(attendance: a),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  final int count;
  const _SectionHeader(
      {required this.icon, required this.title, required this.count});
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: AppTheme.slate700),
        const SizedBox(width: 8),
        Flexible(
          child: Text(title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14,
                color: AppTheme.slate900,
              )),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
          decoration: BoxDecoration(
            color: AppTheme.slate100,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text('$count',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppTheme.slate500,
              )),
        ),
      ],
    );
  }
}

class _EmptyHint extends StatelessWidget {
  final String text;
  const _EmptyHint({required this.text});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.slate200, style: BorderStyle.solid),
      ),
      child: Row(
        children: [
          const Icon(Icons.inbox_outlined, size: 18, color: AppTheme.slate400),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text,
                style: const TextStyle(color: AppTheme.slate500, fontSize: 13)),
          ),
        ],
      ),
    );
  }
}

class _AttendanceCard extends StatelessWidget {
  final Attendance attendance;
  const _AttendanceCard({required this.attendance});

  @override
  Widget build(BuildContext context) {
    Color statusColor = AppTheme.emerald500;
    Color statusBg = AppTheme.emerald100;
    String statusLabel = context.trOnce('Đã duyệt');
    if (attendance.reviewStatus == 'PENDING_REVIEW') {
      statusColor = AppTheme.amber500;
      statusBg = AppTheme.amber100;
      statusLabel = context.trOnce('Chờ duyệt');
    } else if (attendance.reviewStatus == 'REJECTED') {
      statusColor = AppTheme.rose500;
      statusBg = AppTheme.rose500.withValues(alpha: 0.12);
      statusLabel = context.trOnce('Từ chối');
    }
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.slate200),
        boxShadow: AppTheme.softShadow,
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: statusBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              attendance.checkOut != null
                  ? Icons.check_circle_rounded
                  : Icons.pending_rounded,
              color: statusColor,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  attendance.employeeName ??
                      context.trOnce(
                          'Nhân viên #{id}', {'id': attendance.employeeId}),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                    color: AppTheme.slate900,
                  ),
                ),
                const SizedBox(height: 2),
                Text(attendance.date,
                    style: const TextStyle(
                      color: AppTheme.slate500,
                      fontSize: 11.5,
                    )),
                if (attendance.checkInOfficeName != null ||
                    attendance.checkInDistanceMeters != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      [
                        if (attendance.checkInOfficeName != null)
                          attendance.checkInOfficeName!,
                        if (attendance.checkInDistanceMeters != null)
                          '${attendance.checkInDistanceMeters}m',
                      ].join(' · '),
                      style: const TextStyle(
                          fontSize: 11, color: AppTheme.slate400),
                    ),
                  ),
                if (attendance.canViewPhoto)
                  InkWell(
                    onTap: () => showCheckInPhoto(context, attendance),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(context.tr('Xem ảnh'),
                          style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.brand600)),
                    ),
                  ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('In  ${attendance.checkIn}',
                  style: const TextStyle(
                    color: AppTheme.emerald500,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  )),
              if (attendance.checkOut != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text('Out  ${attendance.checkOut}',
                      style: const TextStyle(
                        color: AppTheme.amber500,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      )),
                ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(statusLabel,
                    style: TextStyle(
                        fontSize: 10,
                        color: statusColor,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.2)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
