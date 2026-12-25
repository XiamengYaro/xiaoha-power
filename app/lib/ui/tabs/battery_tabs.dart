import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/api_client.dart';
import '../../state/app_state.dart';
import '../auth/official_web_page.dart';
import '../pages/report_detail_page.dart';

import 'package:url_launcher/url_launcher.dart';

class BatteryTab0 extends StatelessWidget {
  final AppState state;
  final VoidCallback onOpenMap;
  const BatteryTab0({super.key, required this.state, required this.onOpenMap});
  @override
  Widget build(BuildContext context) {
    final d = state.detail;
    final sohLabel = d.sohText.isNotEmpty && d.soh.isNotEmpty
        ? '${d.sohText}${d.soh}%'
        : (d.soh.isNotEmpty ? '健康($d.soh)' : '-');
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Row(
            children: [
              Expanded(
                child: _StatBox(
                  icon: Icons.monitor_heart_rounded,
                  value: sohLabel,
                  label: '电池健康度',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatBox(
                  icon: Icons.battery_std_rounded,
                  value: d.remainCapacity.isEmpty ? '-' : d.remainCapacity,
                  label: '剩余容量',
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(
            children: [
              Expanded(
                child: _StatBox(
                  icon: Icons.autorenew_rounded,
                  value: d.chargeCount.isEmpty ? '-' : d.chargeCount,
                  label: '累计循环次数',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatBox(
                  icon: Icons.bolt_rounded,
                  value: d.isCharging
                      ? (d.chargingPower.isEmpty ? '充电中' : d.chargingPower)
                      : (d.activeStatusLabel.isEmpty
                            ? '正常'
                            : d.activeStatusLabel),
                  label: d.isCharging ? '充电电流' : '唤醒状态',
                ),
              ),
            ],
          ),
        ),
        if (d.endurance.isNotEmpty ||
            d.energyConsumption.isNotEmpty ||
            d.totalMileages.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  if (d.endurance.isNotEmpty)
                    _MiniSpec(label: '预估续航', value: d.endurance),
                  if (d.energyConsumption.isNotEmpty)
                    _MiniSpec(label: '能耗', value: d.energyConsumption),
                  if (d.totalMileages.isNotEmpty)
                    _MiniSpec(label: '累计里程', value: d.totalMileages),
                ],
              ),
            ),
          ),
        if (d.isCharging)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
            child: Card(
              color: const Color(0xFFFFF7E8),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: Color(0xFFFFD591)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    const Icon(
                      Icons.battery_charging_full_rounded,
                      color: Color(0xFFD97706),
                      size: 28,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '电池正在充电',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Color(0xFFB45309),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '充电电流 ${d.chargingPower.isEmpty ? "-" : d.chargingPower}  ·  预计充电时长 ${d.chargeTime.isEmpty ? "-" : d.chargeTime}',
                            style: const TextStyle(fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (d.showValuation)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
            child: SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Color(0xFF1677FF), width: 1.2),
                  foregroundColor: const Color(0xFF1677FF),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () => _openValuation(context, state),
                child: const Text(
                  '电池价值评估',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ),
        if (d.showBatteryReport) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: SizedBox(
              width: double.infinity,
              height: 50,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF3B82F6), Color(0xFF34D399)],
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () => _generateReport(context, state),
                  child: const Text(
                    '立即检测',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ),
          ),
          Center(
            child: TextButton.icon(
              onPressed: () => _openHistoryReports(context, state),
              icon: const Icon(Icons.description_outlined, size: 18),
              label: const Text('查看历史检测报告', style: TextStyle(fontSize: 14)),
            ),
          ),
        ],
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Card(
            elevation: 0,
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: Colors.grey.shade200),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: onOpenMap,
              child: Column(
                children: [
                  SizedBox(
                    height: 150,
                    child: ClipRRect(
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(12),
                      ),
                      child: _MiniMapPreview(
                        lat: state.trackResult.location?.lat,
                        lng: state.trackResult.location?.lng,
                        tracks: state.trackResult.tracks,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.location_on_rounded,
                          color: Color(0xFF1677FF),
                          size: 18,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            state.trackResult.location?.address ??
                                state.lastAddress ??
                                '点击查看电池定位与轨迹',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: Colors.grey,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Card(
            elevation: 0,
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: Colors.grey.shade200),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        d.failureMessages.isEmpty
                            ? Icons.shield_outlined
                            : Icons.warning_amber_rounded,
                        size: 20,
                        color: d.failureMessages.isEmpty
                            ? Colors.green
                            : Colors.red,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          '电池异常预警信息',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                          ),
                        ),
                      ),
                      Text(
                        d.failureMessages.isEmpty
                            ? '暂无异常信息'
                            : '${d.failureMessages.length} 条异常',
                        style: TextStyle(
                          color: d.failureMessages.isEmpty
                              ? Colors.grey.shade600
                              : Colors.red,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                  if (d.failureMessages.isNotEmpty) ...[
                    const Divider(height: 20),
                    for (final msg in d.failureMessages)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          '• $msg',
                          style: const TextStyle(
                            color: Colors.red,
                            fontSize: 13,
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    OfficialWebPage.openSaasHash(
                      context,
                      title: '回收订单',
                      hashPath:
                          'pages/user-center/battery/recyclingOrder/index',
                      query: {},
                      auth: state.authService.auth,
                    );
                  },
                  icon: const Icon(Icons.history_rounded, size: 16),
                  label: const Text('回收订单', style: TextStyle(fontSize: 13)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    launchUrl(
                      Uri.parse(
                        'https://m.hellobike.com/h5-activity/latest/activity20211123025242243861.html?adSource=Batteryinformationpage',
                      ),
                      mode: LaunchMode.externalApplication,
                    );
                  },
                  icon: const Icon(Icons.shopping_bag_outlined, size: 16),
                  label: const Text('续购 / 商城', style: TextStyle(fontSize: 13)),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Center(
          child: TextButton.icon(
            onPressed: () {
              OfficialWebPage.openSaasHash(
                context,
                title: '官方电池管理',
                hashPath: 'pages/user-center/battery/myBatteryDetails/index',
                query: {'batteryNo': state.currentBatteryNo},
                auth: state.authService.auth,
              );
            },
            icon: const Icon(Icons.open_in_new_rounded, size: 16),
            label: const Text(
              '解绑 / 复杂售后操作（跳官方页面）',
              style: TextStyle(fontSize: 12),
            ),
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Future<void> _generateReport(BuildContext context, AppState state) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(),
            SizedBox(width: 16),
            Expanded(child: Text('报告正在生成中...')),
          ],
        ),
      ),
    );
    try {
      final reportNo = await state.api.generateReport(state.currentBatteryNo);
      await Future.delayed(const Duration(seconds: 2));
      if (!context.mounted) return;
      Navigator.of(context).pop();
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ReportDetailPage(state: state, reportNo: reportNo),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('生成报告失败：$e')));
    }
  }

  void _openHistoryReports(BuildContext context, AppState state) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => HistoryReportPage(state: state)));
  }

  Future<void> _openValuation(BuildContext context, AppState state) async {
    final ticket = await state.api.queryLatestTicket(state.currentBatteryNo);
    if (!context.mounted) return;
    final ticketId = (ticket?['ticketId'] ?? '').toString();
    final status = int.tryParse('${ticket?['status'] ?? -1}') ?? -1;
    final hasActive = ticketId.isNotEmpty && status != 2 && status != 9;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ValuationPage(
          state: state,
          ticketId: ticketId,
          hasActiveTicket: hasActive,
        ),
      ),
    );
  }
}

class _MiniMapPreview extends StatelessWidget {
  final double? lat;
  final double? lng;
  final List<dynamic> tracks;
  const _MiniMapPreview({this.lat, this.lng, this.tracks = const []});

  @override
  Widget build(BuildContext context) {
    final latStr = (lat ?? 35.05).toString();
    final lngStr = (lng ?? 118.35).toString();
    final loc = '$lngStr,$latStr';
    String url;
    if (tracks.length >= 2) {
      double minLat = 90, maxLat = -90, minLng = 180, maxLng = -180;
      final ptsList = <String>[];
      for (final t in tracks) {
        final la = (t.lat as num).toDouble();
        final ln = (t.lng as num).toDouble();
        if (la < minLat) minLat = la;
        if (la > maxLat) maxLat = la;
        if (ln < minLng) minLng = ln;
        if (ln > maxLng) maxLng = ln;
        ptsList.add('${ln.toStringAsFixed(6)},${la.toStringAsFixed(6)}');
      }
      final latSpan = (maxLat - minLat).abs() < 0.0006
          ? 0.0025
          : (maxLat - minLat);
      final lngSpan = (maxLng - minLng).abs() < 0.001
          ? 0.004
          : (maxLng - minLng);
      final cLat = (minLat + maxLat) / 2;
      final cLng = (minLng + maxLng) / 2;
      final centerLoc = '${cLng.toStringAsFixed(6)},${cLat.toStringAsFixed(6)}';
      final zoom = _zoomForSpan(lngSpan, latSpan).toString();
      url =
          'https://restapi.amap.com/v3/staticmap?key=${ApiClient.amapKey}&location=$centerLoc&zoom=$zoom&size=750*300&scale=2&paths=5,0x1677FF,0.95,,:${Uri.encodeComponent(ptsList.join(';'))}&markers=mid,0xE53935,:$loc';
    } else {
      url =
          'https://restapi.amap.com/v3/staticmap?key=${ApiClient.amapKey}&location=$loc&zoom=14&size=750*300&scale=2&markers=mid,0x1677FF,A:$loc';
    }
    return Image.network(
      url,
      fit: BoxFit.cover,
      width: double.infinity,
      errorBuilder: (_, __, ___) => Container(
        color: const Color(0xFFEFF6FF),
        alignment: Alignment.center,
        child: const Text('地图预览加载失败，点击查看轨迹'),
      ),
    );
  }
}

int _zoomForSpan(double lngSpan, double latSpan) {
  final safeLng = lngSpan <= 0 ? 0.004 : lngSpan;
  // Fit within ~55% of 375pt map width for comfortable margin
  final z = (104.0 * 360.0 / (safeLng * 256.0)).clamp(32.0, 65536.0);
  final zz = (() {
    var k = 0;
    var v = z;
    while (v > 1 && k < 20) {
      v /= 2;
      k++;
    }
    return k - 1;
  })();
  return zz.clamp(5, 16).toInt();
}

class _StatBox extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  const _StatBox({
    required this.icon,
    required this.value,
    required this.label,
  });
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF90CAF9)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFFE3F2FD),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: const Color(0xFF1565C0), size: 24),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF1565C0),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  label,
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniSpec extends StatelessWidget {
  final String label;
  final String value;
  const _MiniSpec({required this.label, required this.value});
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        value,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: Color(0xFF1677FF),
        ),
      ),
      const SizedBox(height: 3),
      Text(label, style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
    ],
  );
}

class StatusTab1 extends StatefulWidget {
  final AppState state;
  const StatusTab1({super.key, required this.state});
  @override
  State<StatusTab1> createState() => _StatusTab1State();
}

class _StatusTab1State extends State<StatusTab1> {
  @override
  void initState() {
    super.initState();
    widget.state.loadStatus();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final info = s.statusInfo;
    if (s.loadingStatus && info.cellVoltages.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(48),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (s.statusError != null && info.cellVoltages.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(32),
        child: Center(
          child: Column(
            children: [
              Text(s.statusError!),
              const SizedBox(height: 12),
              FilledButton(onPressed: s.loadStatus, child: const Text('重试')),
            ],
          ),
        ),
      );
    }
    final cells = info.cellVoltages;
    double minV = 0, maxV = 0, diffV = 0;
    if (cells.isNotEmpty) {
      minV = cells.reduce((a, b) => a < b ? a : b);
      maxV = cells.reduce((a, b) => a > b ? a : b);
      diffV = maxV - minV;
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
          child: Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: Color(0xFF90CAF9)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _MetricTile(
                          icon: Icons.offline_bolt_rounded,
                          title: '总电压',
                          value: '${info.voltage}V',
                        ),
                      ),
                      Expanded(
                        child: _MetricTile(
                          icon: Icons.electric_bolt_rounded,
                          title: '电流',
                          value: '${info.current}A',
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _TempChip(label: 'MOS', value: '${info.mosTemp}°C'),
                      _TempChip(label: '环境', value: '${info.envTemp}°C'),
                      _TempChip(label: 'T1', value: '${info.t1}°C'),
                      _TempChip(label: 'T2', value: '${info.t2}°C'),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: Colors.grey.shade200),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text(
                        '单体电压',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE8F5E9),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          diffV < 0.05
                              ? '均衡良好'
                              : '压差 ${(diffV * 1000).toStringAsFixed(0)}mV',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF2E7D32),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '最高 ${maxV.toStringAsFixed(3)}V  ·  最低 ${minV.toStringAsFixed(3)}V  ·  共 ${cells.length} 串',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                  const SizedBox(height: 12),
                  if (cells.isNotEmpty)
                    SizedBox(
                      height: 195,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: cells.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (context, i) {
                          final v = cells[i];
                          final isMin =
                              i + 1 == info.minCellNo ||
                              (info.minCellNo == 0 && v == minV);
                          final isMax = i + 1 == info.maxCellNo;
                          final h = ((v / 5.0).clamp(0.05, 1.0)) * 112;
                          final barColor = isMin
                              ? const Color(0xFFFF9800)
                              : (isMax
                                    ? const Color(0xFF1677FF)
                                    : const Color(0xFF34C759));
                          return SizedBox(
                            width: 40,
                            child: Column(
                              children: [
                                Text(
                                  '${i + 1}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: (isMin || isMax)
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                    color: barColor,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Expanded(
                                  child: Container(
                                    width: 28,
                                    decoration: BoxDecoration(
                                      border: Border.all(color: barColor),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    alignment: Alignment.bottomCenter,
                                    child: Container(
                                      height: h,
                                      decoration: BoxDecoration(
                                        color: barColor,
                                        borderRadius: BorderRadius.circular(3),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  v.toStringAsFixed(3),
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: barColor,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    )
                  else
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('暂无单体电压数据'),
                    ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      _LegendDot(color: const Color(0xFF34C759), label: '正常单体'),
                      const SizedBox(width: 12),
                      _LegendDot(color: const Color(0xFFFF9800), label: '最低电压'),
                      const SizedBox(width: 12),
                      _LegendDot(color: const Color(0xFF1677FF), label: '最高电压'),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MetricTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;
  const _MetricTile({
    required this.icon,
    required this.title,
    required this.value,
  });
  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      Icon(icon, color: const Color(0xFF1565C0), size: 28),
      const SizedBox(width: 10),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1565C0),
            ),
          ),
          Text(
            title,
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
          ),
        ],
      ),
    ],
  );
}

class _TempChip extends StatelessWidget {
  final String label;
  final String value;
  const _TempChip({required this.label, required this.value});
  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(label, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
      const SizedBox(height: 4),
      Text(
        value,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ],
  );
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  const _LegendDot({required this.color, required this.label});
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 4),
      Text(label, style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
    ],
  );
}

class ParamsTab2 extends StatefulWidget {
  final AppState state;
  const ParamsTab2({super.key, required this.state});
  @override
  State<ParamsTab2> createState() => _ParamsTab2State();
}

class _ParamsTab2State extends State<ParamsTab2> {
  @override
  void initState() {
    super.initState();
    widget.state.loadParams();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    if (s.loadingParams && s.paramList.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(48),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (s.paramsError != null && s.paramList.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(32),
        child: Center(
          child: Column(
            children: [
              Text(s.paramsError!),
              const SizedBox(height: 12),
              FilledButton(onPressed: s.loadParams, child: const Text('重试')),
            ],
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Card(
        elevation: 0,
        color: const Color(0xFFF2F8FF),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: Color(0xFFBBDEFB)),
        ),
        child: Column(
          children: [
            for (int i = 0; i < s.paramList.length; i++) ...[
              if (i > 0)
                Divider(
                  height: 1,
                  indent: 16,
                  endIndent: 16,
                  color: Colors.blue.shade100,
                ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 18,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        s.paramList[i].name,
                        style: const TextStyle(
                          fontSize: 14,
                          color: Color(0xFF333333),
                        ),
                      ),
                    ),
                    Text(
                      s.paramList[i].value,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF333333),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (s.paramList.isEmpty)
              const Padding(padding: EdgeInsets.all(32), child: Text('暂无参数数据')),
          ],
        ),
      ),
    );
  }
}

class ControlTab3 extends StatefulWidget {
  final AppState state;
  const ControlTab3({super.key, required this.state});
  @override
  State<ControlTab3> createState() => _ControlTab3State();
}

class _ControlTab3State extends State<ControlTab3> {
  bool _loadingMos = true;
  bool _mosOn = true;
  String _mosError = '';
  bool _loadingLimit = true;
  int _currentLimit = 20;
  int _maxCurrent = 20;
  bool _busy = false;
  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loadingMos = true;
      _loadingLimit = true;
    });
    final no = widget.state.currentBatteryNo;
    if (no.isEmpty) return;
    try {
      final r = await widget.state.api.getMosStatus(no);
      if (mounted) {
        setState(() {
          _mosOn = r['mosButtonStatus'] == 1 || r['mosButtonStatus'] == '1';
          _mosError = (r['errorMsg'] ?? '').toString();
        });
      }
    } catch (e) {
      if (mounted) setState(() => _mosError = e.toString());
    } finally {
      if (mounted) setState(() => _loadingMos = false);
    }
    try {
      final r = await widget.state.api.getMaxChargeCurrent(no);
      if (mounted) {
        setState(() {
          _currentLimit = int.tryParse('${r['current']}') ?? 20;
          _maxCurrent = int.tryParse('${r['maxCurrent']}') ?? 20;
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingLimit = false);
    }
  }

  bool get _isAwake => widget.state.detail.activeStatus == 1;
  Future<bool> _confirmDanger(
    String title,
    String content,
    String mustType,
  ) async {
    final ctrl = TextEditingController();
    final res = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.warning_amber_rounded, color: Colors.red),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(color: Colors.red, fontSize: 17),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(content, style: const TextStyle(fontSize: 14, height: 1.5)),
              const SizedBox(height: 14),
              Text(
                '请输入「$mustType」确认操作：',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: ctrl,
                onChanged: (_) => setS(() {}),
                decoration: InputDecoration(
                  hintText: mustType,
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              onPressed: ctrl.text.trim() == mustType
                  ? () => Navigator.pop(ctx, true)
                  : null,
              child: const Text('确认执行'),
            ),
          ],
        ),
      ),
    );
    return res == true;
  }

  Future<void> _toggleMos() async {
    final s = widget.state;
    if (!_isAwake) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('电池处于休眠状态，请刷新唤醒电池！')));
      return;
    }
    final targetOn = !_mosOn;
    final ok = await _confirmDanger(
      targetOn ? '确认开启充放电 MOS？' : '危险：关闭充放电 MOS',
      targetOn
          ? '开启后电池恢复正常的充放电输出。'
          : '关闭MOS开关后，电池无法正常使用！车辆将失去动力输出（充电也可能受影响），请确保车辆处于安全停放状态。',
      targetOn ? '开启MOS' : '关闭MOS',
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await s.api.mosControl(s.currentBatteryNo, targetOn ? 1 : 0);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(targetOn ? '开启指令已下发，正在刷新...' : '关闭指令已下发，正在刷新...'),
        ),
      );
      await Future.delayed(const Duration(seconds: 5));
      await _loadAll();
      await s.refreshAll(initial: true);
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('MOS 操作失败：$e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editLimit() async {
    if (!_isAwake) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('电池处于休眠状态，请刷新唤醒电池！')));
      return;
    }
    final ctrl = TextEditingController(text: '$_currentLimit');
    final val = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('充电限流值修改'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '可设置范围：1A ~ $_maxCurrent A',
              style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              keyboardType: TextInputType.number,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: '充电限流 (A)',
                suffixText: 'A',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              final n = int.tryParse(ctrl.text.trim());
              final maxV = _maxCurrent > 0 ? _maxCurrent : 20;
              if (n == null || n < 1 || n > maxV) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('请输入大于等于1小于等于$maxV的正整数')),
                );
                return;
              }
              Navigator.pop(ctx, n);
            },
            child: const Text('下一步'),
          ),
        ],
      ),
    );
    if (val == null || !mounted) return;
    final ok = await _confirmDanger(
      '确认修改充电限流为 ${val}A？',
      '下发后电池 BMS 将更新最大充电电流限制。若充电器功率过大，限流过小会导致充电变慢。',
      '修改限流',
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      final optId = await widget.state.api.setMaxChargeCurrentAsync(
        widget.state.currentBatteryNo,
        val,
      );
      bool success = false;
      for (int i = 0; i < 5; i++) {
        await Future.delayed(const Duration(seconds: 1));
        final r = await widget.state.api.checkMaxChargeCurrentReply(optId);
        if (r['success'] == true) {
          success = true;
          setState(
            () => _currentLimit = int.tryParse('${r['current']}') ?? val,
          );
          break;
        }
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(success ? '充电限流设置成功' : '限流指令超时未回执，请稍后刷新查看')),
      );
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('充电限流设置失败：$e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final awake = _isAwake;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          if (!awake)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF7E6),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFFFD591)),
              ),
              child: const Text(
                '当前电池未处于唤醒状态（或唤醒状态未知），如需修改控制项，请先点击顶部「刷新」唤醒电池。',
                style: TextStyle(fontSize: 12, color: Color(0xFF92400E)),
              ),
            ),
          const SizedBox(height: 6),
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: Colors.grey.shade200),
            ),
            child: InkWell(
              onTap: _busy ? null : _editLimit,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 20,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      '充电限流',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Row(
                      children: [
                        if (_loadingLimit)
                          const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        else
                          Text(
                            '${_currentLimit}A',
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        const SizedBox(width: 8),
                        const Icon(
                          Icons.edit_rounded,
                          size: 20,
                          color: Color(0xFF555555),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: Colors.grey.shade200),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    '充放电MOS',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                  Row(
                    children: [
                      Text(
                        _mosOn ? '已开启' : '已关闭',
                        style: TextStyle(
                          fontSize: 13,
                          color: _mosOn
                              ? const Color(0xFF2E7D32)
                              : Colors.grey.shade600,
                        ),
                      ),
                      const SizedBox(width: 6),
                      if (_loadingMos)
                        const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else
                        Switch(
                          value: _mosOn,
                          activeThumbColor: Colors.white,
                          activeTrackColor: const Color(0xFF34C759),
                          onChanged: _busy ? null : (_) => _toggleMos(),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (_mosError.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8, left: 4),
              child: Text(
                _mosError,
                style: const TextStyle(fontSize: 12, color: Colors.red),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 18, 6, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '*注：',
                  style: TextStyle(color: Color(0xFFE57373), fontSize: 13),
                ),
                const SizedBox(height: 6),
                Text(
                  '1、电池未唤醒时无法修改控制，可刷新唤醒电池。',
                  style: TextStyle(
                    color: Colors.grey.shade600,
                    fontSize: 13,
                    height: 1.6,
                  ),
                ),
                Text(
                  '2、关闭MOS开关后，电池无法正常使用。',
                  style: TextStyle(
                    color: Colors.grey.shade600,
                    fontSize: 13,
                    height: 1.6,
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

class HistoryReportPage extends StatefulWidget {
  final AppState state;
  const HistoryReportPage({super.key, required this.state});
  @override
  State<HistoryReportPage> createState() => _HistoryReportPageState();
}

class _HistoryReportPageState extends State<HistoryReportPage> {
  bool _loading = true;
  String? _err;
  List<Map<String, dynamic>> _items = [];
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _err = null;
    });
    try {
      _items = await widget.state.api.getHistoryReports(
        widget.state.currentBatteryNo,
      );
    } catch (e) {
      _err = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('历史检测报告')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _err != null
          ? Center(child: Text(_err!))
          : _items.isEmpty
          ? const Center(child: Text('暂无历史检测报告'))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: _items.length,
                itemBuilder: (ctx, i) {
                  final item = _items[i];
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      title: Text(
                        '报告编号：${item['reportNo'] ?? '-'}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          '得分：${item['score'] ?? '-'}分\n生成时间：${item['reportCreateTm'] ?? '-'}\n样本范围：${item['sampleDateStart'] ?? '-'} ~ ${item['sampleDateEnd'] ?? '-'}',
                          style: const TextStyle(fontSize: 12, height: 1.5),
                        ),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () {
                        final rn = (item['reportNo'] ?? '').toString();
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ReportDetailPage(
                              state: widget.state,
                              reportNo: rn,
                            ),
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
            ),
    );
  }
}

class ValuationPage extends StatefulWidget {
  final AppState state;
  final String ticketId;
  final bool hasActiveTicket;
  const ValuationPage({
    super.key,
    required this.state,
    required this.ticketId,
    required this.hasActiveTicket,
  });
  @override
  State<ValuationPage> createState() => _ValuationPageState();
}

class _ValuationPageState extends State<ValuationPage> {
  bool _loading = true;
  Map<String, dynamic>? _val;
  String? _err;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _err = null;
    });
    try {
      _val = await widget.state.api.getValuation(
        widget.state.currentBatteryNo,
        cityCode: widget.state.cityCode,
      );
    } catch (e) {
      _err = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.hasActiveTicket ? '电池回收中' : '电池价值评估')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          const Text(
                            '预估回收价值',
                            style: TextStyle(color: Colors.grey),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '¥ ${_val?['valuation'] ?? _val?['estimatedRecycleValue'] ?? '--'}',
                            style: const TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFFE53935),
                            ),
                          ),
                          if (_val?['preValuation'] != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(
                                '原价估值：¥${_val?['preValuation']}',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: Colors.grey.shade600,
                                  decoration: TextDecoration.lineThrough,
                                ),
                              ),
                            ),
                          if (_val?['testingFee'] != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                '预估检测费：¥${_val?['testingFee']}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey,
                                ),
                              ),
                            ),
                          if (_val?['estimatedLogisticsCost'] != null &&
                              _val?['estimatedLogisticsCost'] != 0)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                '预估运费：¥${_val?['estimatedLogisticsCost']}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey,
                                ),
                              ),
                            ),
                          if (_err != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(
                                _err!,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.orange,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    '电池实际信息与您所知信息可能存在差异，实际检测完成后估值可能发生变化。',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  const Spacer(),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: FilledButton(
                      onPressed: () {
                        final extra = widget.ticketId.isNotEmpty
                            ? '&ticketId=${Uri.encodeComponent(widget.ticketId)}'
                            : '';
                        final path =
                            'pages/user-center/battery/myBatteryDetails/valuation/index?batteryNo=${widget.state.currentBatteryNo}&isRecycle=${widget.hasActiveTicket ? 1 : 0}$extra';
                        final url = '${OfficialWebPage.saasBase}#/$path';
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => OfficialWebPage(
                              title: widget.hasActiveTicket
                                  ? '回收进度详情'
                                  : '发起电池回收',
                              url: url,
                              auth: widget.state.authService.auth,
                            ),
                          ),
                        );
                      },
                      child: Text(
                        widget.hasActiveTicket
                            ? '查看回收进度 / 管理寄回'
                            : '去官方流程发起预约回收',
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
