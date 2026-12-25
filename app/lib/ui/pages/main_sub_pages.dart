import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../state/app_state.dart';
import '../tabs/battery_tabs.dart';
import 'report_detail_page.dart';

class ReportsMainPage extends StatefulWidget {
  final AppState state;
  const ReportsMainPage({super.key, required this.state});
  @override
  State<ReportsMainPage> createState() => _ReportsMainPageState();
}

class _ReportsMainPageState extends State<ReportsMainPage> {
  bool _loading = true;
  bool _generating = false;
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

  Future<void> _generate() async {
    if (_generating) return;
    setState(() => _generating = true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('报告正在生成中...'),
        duration: Duration(seconds: 2),
      ),
    );
    try {
      final reportNo = await widget.state.api.generateReport(
        widget.state.currentBatteryNo,
      );
      await Future.delayed(const Duration(seconds: 2));
      await _load();
      if (!mounted) return;
      await Navigator.of(context).push(
        _softRoute(ReportDetailPage(state: widget.state, reportNo: reportNo)),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('生成失败：$e')));
      }
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
          child: SizedBox(
            width: double.infinity,
            height: 48,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF3B82F6), Color(0xFF34D399)],
                ),
                borderRadius: BorderRadius.circular(14),
              ),
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: _generating ? null : _generate,
                icon: _generating
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(Icons.bolt_rounded, size: 20),
                label: Text(
                  _generating ? '报告生成中...' : '立即检测当前电池',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
          child: Row(
            children: [
              const Text(
                '历史检测报告',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF333333),
                ),
              ),
              const Spacer(),
              Text(
                '${_items.length} 份',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _err != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_err!),
                      const SizedBox(height: 8),
                      TextButton(onPressed: _load, child: const Text('重试')),
                    ],
                  ),
                )
              : _items.isEmpty
              ? const Center(child: Text('暂无检测报告'))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 110),
                    itemCount: _items.length,
                    itemBuilder: (ctx, i) {
                      final item = _items[i];
                      final score = item['score'] ?? '-';
                      return Container(
                        margin: const EdgeInsets.only(bottom: 9),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.03),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          leading: Container(
                            width: 44,
                            height: 44,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: const Color(0xFFE8F8EF),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '$score',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF16A34A),
                              ),
                            ),
                          ),
                          title: Text(
                            '${item['sampleDateStart'] ?? ''} ~ ${item['sampleDateEnd'] ?? ''}',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              '生成于 ${item['reportCreateTm'] ?? '-'}  ·  ${item['techTypeText'] ?? item['batteryType'] ?? ''}',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Colors.grey.shade600,
                              ),
                            ),
                          ),
                          trailing: const Icon(
                            Icons.chevron_right_rounded,
                            color: Colors.grey,
                          ),
                          onTap: () {
                            Navigator.of(context).push(
                              _softRoute(
                                ReportDetailPage(
                                  state: widget.state,
                                  reportNo: (item['reportNo'] ?? '').toString(),
                                ),
                              ),
                            );
                          },
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }
}

class ProfileMainPage extends StatelessWidget {
  final AppState state;
  final VoidCallback onOpenSettings;
  const ProfileMainPage({
    super.key,
    required this.state,
    required this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 110),
      children: [
        _ValuationCard(state: state),
        const SizedBox(height: 12),
        _sectionCard(
          title: '快捷工具',
          children: [
            _row(
              Icons.autorenew_rounded,
              '查看电池循环与衰减记录',
              '查看历史检测样本',
              () =>
                  Navigator.of(context)
                      .push(_softRoute(HistoryReportPage(state: state))),
            ),
            _row(
              Icons.settings_outlined,
              '灵动岛、刷新与权限设置',
              '后台保活与白名单设置',
              onOpenSettings,
            ),
            _row(Icons.shopping_bag_outlined, '续购电池 / 官方商城', '打开官方活动页', () {
              launchUrl(
                Uri.parse(
                  'https://m.hellobike.com/h5-activity/latest/activity20211123025242243861.html?adSource=Batteryinformationpage',
                ),
                mode: LaunchMode.externalApplication,
              );
            }),
          ],
        ),
        const SizedBox(height: 12),
        _sectionCard(
          title: '账户与电池',
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '电池编号：${state.currentBatteryNo}',
                    style: const TextStyle(fontSize: 13),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '绑定账号：${state.authService.auth.mobile}',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: onOpenSettings,
                      child: const Text(
                        '管理 / 切换账号',
                        style: TextStyle(fontSize: 13),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _sectionCard({required String title, required List<Widget> children}) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Colors.black54,
              ),
            ),
          ),
          ...children,
        ],
      ),
    );
  }

  Widget _row(IconData icon, String title, String sub, VoidCallback onTap) {
    return ListTile(
      dense: true,
      leading: Icon(icon, color: const Color(0xFF1677FF), size: 21),
      title: Text(title, style: const TextStyle(fontSize: 13.5)),
      subtitle: Text(
        sub,
        style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
      ),
      trailing: const Icon(
        Icons.chevron_right_rounded,
        size: 18,
        color: Colors.grey,
      ),
      onTap: onTap,
    );
  }
}

class _ValuationCard extends StatefulWidget {
  final AppState state;
  const _ValuationCard({required this.state});
  @override
  State<_ValuationCard> createState() => _ValuationCardState();
}

class _ValuationCardState extends State<_ValuationCard> {
  Map<String, dynamic>? _v;
  bool _loading = true;
  Map<String, dynamic>? _ticket;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await Future.wait([
        widget.state.api.getValuation(
          widget.state.currentBatteryNo,
          cityCode: widget.state.cityCode,
        ),
        widget.state.api.queryLatestTicket(widget.state.currentBatteryNo),
      ]);
      _v = res[0] as Map<String, dynamic>;
      _ticket = res[1];
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ticketId = (_ticket?['ticketId'] ?? '').toString();
    final status = int.tryParse('${_ticket?['status'] ?? -1}') ?? -1;
    final hasActive = ticketId.isNotEmpty && status != 2 && status != 9;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1677FF), Color(0xFF3AB7BF)],
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                '电池当前预估价值',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
              const Spacer(),
              GestureDetector(
                onTap: _load,
                child: Icon(
                  Icons.refresh_rounded,
                  size: 17,
                  color: Colors.white.withValues(alpha: 0.85),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                _loading ? '¥ --' : '¥ ${_v?['valuation'] ?? '--'}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 10),
              if (_v?['preValuation'] != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    '原价 ¥${_v!['preValuation']}',
                    style: const TextStyle(
                      color: Colors.white60,
                      fontSize: 12,
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            _v?['testingFee'] != null
                ? '预估检测费 ¥${_v!['testingFee']}'
                : '电池实际信息以检测后为准',
            style: const TextStyle(color: Colors.white70, fontSize: 11),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF1677FF),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () {
                Navigator.of(context).push(
                  _softRoute(
                    ValuationPage(
                      state: widget.state,
                      ticketId: ticketId,
                      hasActiveTicket: hasActive,
                    ),
                  ),
                );
              },
              child: Text(
                hasActive ? '查看回收进度' : '去发起预约回收',
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Route<T> _softRoute<T>(Widget page) {
  return PageRouteBuilder<T>(
    transitionDuration: const Duration(milliseconds: 280),
    reverseTransitionDuration: const Duration(milliseconds: 240),
    pageBuilder: (_, __, ___) => page,
    transitionsBuilder: (_, anim, __, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.04, 0.02),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}
