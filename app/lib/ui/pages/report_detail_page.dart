import 'package:flutter/material.dart';

import '../../state/app_state.dart';

class ReportDetailPage extends StatefulWidget {
  final AppState state;
  final String reportNo;
  const ReportDetailPage({
    super.key,
    required this.state,
    required this.reportNo,
  });
  @override
  State<ReportDetailPage> createState() => _ReportDetailPageState();
}

class _ReportDetailPageState extends State<ReportDetailPage> {
  bool _loading = true;
  String? _err;
  Map<String, dynamic>? _d;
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
      _d = await widget.state.api.getReportDetail(widget.reportNo);
    } catch (e) {
      _err = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: const Text('电池检测报告')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_err != null || _d == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('电池检测报告')),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_err ?? '加载失败', textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(onPressed: _load, child: const Text('重试')),
            ],
          ),
        ),
      );
    }
    final d = _d!;
    final scoreDetail = (d['batteryScoreDetail'] as Map?) ?? {};
    final checkInfo = (d['checkInfo'] as Map?) ?? {};
    final risks = (d['riskList'] as List? ?? const []);
    final scores = <MapEntry<String, dynamic>>[
      MapEntry('健康度评分', scoreDetail['sohScore']),
      MapEntry('衰减评分', scoreDetail['decyRateScore']),
      MapEntry('电压评分', scoreDetail['voltageScore']),
      MapEntry('温度评分', scoreDetail['temperatureScore']),
      MapEntry('故障评分', scoreDetail['faultScore']),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('电池检测报告')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: Colors.grey.shade200),
              ),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Text(
                      '${d['batteryScoreText'] ?? '-'}',
                      style: const TextStyle(
                        fontSize: 52,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF16A34A),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      scoreDetail['healthText']?.toString() ?? '',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      scoreDetail['riskText']?.toString() ?? '',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                    const Divider(height: 28),
                    for (final e in scores)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 86,
                              child: Text(
                                e.key,
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                            Expanded(
                              child: LinearProgressIndicator(
                                value:
                                    ((e.value as num?)?.toDouble() ?? 0) /
                                    100.0,
                                minHeight: 8,
                                borderRadius: BorderRadius.circular(4),
                                valueColor: const AlwaysStoppedAnimation(
                                  Color(0xFF16A34A),
                                ),
                                backgroundColor: const Color(0xFFE5E7EB),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              '${e.value ?? "-"}',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Card(
              elevation: 0,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '电池档案信息',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _kv('电池型号', '${checkInfo['batteryType'] ?? '-'}'),
                    _kv(
                      '标称电压 / 容量',
                      '${checkInfo['ratedVoltage'] ?? '-'} / ${checkInfo['ratedCapacitance'] ?? '-'}',
                    ),
                    _kv('电芯类型', '${checkInfo['techTypeText'] ?? '-'}'),
                    _kv(
                      '电芯厂商',
                      '${checkInfo['cellManufacturer'] ?? checkInfo['supplierName'] ?? '-'}',
                    ),
                    _kv('已使用时长', '${checkInfo['useTime'] ?? '-'}'),
                    _kv('报告生成时间', '${d['reportCreateTm'] ?? '-'}'),
                    _kv('报告编号', '${d['reportNo'] ?? '-'}'),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Card(
              elevation: 0,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          '安全与故障项检测',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '异常 ${d['riskCount'] ?? 0} 项',
                          style: TextStyle(
                            fontSize: 12,
                            color: (d['riskCount'] ?? 0) == 0
                                ? Colors.green
                                : Colors.red,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final r in risks)
                          if (r is Map)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: r['riskStatus'] == 1
                                    ? const Color(0xFFF0FDF4)
                                    : const Color(0xFFFEF2F2),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    r['riskStatus'] == 1
                                        ? Icons.check_circle_rounded
                                        : Icons.error_rounded,
                                    size: 15,
                                    color: r['riskStatus'] == 1
                                        ? Colors.green
                                        : Colors.red,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '${r['riskItem']}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            _CurveCard(
              title: '电压 - SOC 曲线',
              data: (d['voltageChart'] as List? ?? const []),
              valueKey: 'voltage',
              unit: 'V',
              color: const Color(0xFF1677FF),
            ),
            const SizedBox(height: 10),
            _CurveCard(
              title: '电流 - SOC 曲线',
              data: (d['currentChart'] as List? ?? const []),
              valueKey: 'current',
              unit: 'A',
              color: const Color(0xFFEA580C),
            ),
            const SizedBox(height: 10),
            _CurveCard(
              title: '温度 - SOC 曲线',
              data: (d['temperatureChart'] as List? ?? const []),
              valueKey: 'temperature',
              unit: '°C',
              color: const Color(0xFF16A34A),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _kv(String k, String v) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(k, style: TextStyle(fontSize: 13, color: Colors.grey.shade600)),
        Text(
          v,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ],
    ),
  );
}

class _CurveCard extends StatelessWidget {
  final String title;
  final List<dynamic> data;
  final String valueKey;
  final String unit;
  final Color color;
  const _CurveCard({
    required this.title,
    required this.data,
    required this.valueKey,
    required this.unit,
    required this.color,
  });
  @override
  Widget build(BuildContext context) {
    final points = <double>[];
    for (final e in data) {
      if (e is Map && e[valueKey] != null)
        points.add((e[valueKey] as num).toDouble());
    }
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  '${points.length} 个采样点',
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (points.length >= 2)
              SizedBox(
                height: 140,
                width: double.infinity,
                child: CustomPaint(painter: _LinePainter(points, color)),
              )
            else
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text('样本点不足，暂无曲线'),
              ),
            if (points.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '区间 ${points.reduce((a, b) => a < b ? a : b).toStringAsFixed(1)} ~ ${points.reduce((a, b) => a > b ? a : b).toStringAsFixed(1)} $unit',
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  final List<double> values;
  final Color color;
  _LinePainter(this.values, this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final minV = values.reduce((a, b) => a < b ? a : b);
    final maxV = values.reduce((a, b) => a > b ? a : b);
    final span = (maxV - minV).abs() < 0.001 ? 1.0 : (maxV - minV);
    final path = Path();
    for (int i = 0; i < values.length; i++) {
      final x = size.width * i / (values.length - 1);
      final y =
          size.height - ((values[i] - minV) / span) * (size.height - 12) - 6;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..strokeWidth = 2.2
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _LinePainter oldDelegate) =>
      oldDelegate.values != values || oldDelegate.color != color;
}

class RecycleOrdersPage extends StatefulWidget {
  final AppState state;
  const RecycleOrdersPage({super.key, required this.state});
  @override
  State<RecycleOrdersPage> createState() => _RecycleOrdersPageState();
}

class _RecycleOrdersPageState extends State<RecycleOrdersPage> {
  bool _loading = true;
  List<Map<String, dynamic>> _items = [];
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
      _items = await widget.state.api.getRecycleHistory();
    } catch (e) {
      _err = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('回收订单')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _err != null
          ? Center(child: Text(_err!))
          : _items.isEmpty
          ? const Center(child: Text('暂无回收订单'))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: _items.length,
                itemBuilder: (ctx, i) {
                  final item = _items[i];
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final e in item.entries.take(10))
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Text(
                                '${e.key}: ${e.value}',
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}
