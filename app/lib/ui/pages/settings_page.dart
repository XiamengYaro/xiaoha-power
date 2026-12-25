import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/battery_models.dart';
import '../../state/app_state.dart';
import '../auth/login_page.dart';

class SettingsPage extends StatelessWidget {
  final AppState state;
  const SettingsPage({super.key, required this.state});
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: const Text('设置与灵动岛')),
        body: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            _sectionTitle('界面与性能'),
            Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: Colors.grey.shade200),
              ),
              child: SwitchListTile(
                title: const Text(
                  '低性能模式（关闭液态玻璃）',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                subtitle: const Text(
                  '关闭底栏的 GPU 折射、色散和透镜动画，改用普通扁平底栏；更省电、更流畅。',
                  style: TextStyle(fontSize: 12),
                ),
                value: state.lowPerformanceMode,
                onChanged: state.setLowPerformanceMode,
              ),
            ),
            const SizedBox(height: 10),
            _sectionTitle('小米灵动岛'),
            Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: Colors.grey.shade200),
              ),
              child: Column(
                children: [
                  SwitchListTile(
                    title: const Text(
                      '灵动岛电量显示（平时也显示）',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text(
                      '平时显示「电量 XX%」，充电自动变「充电 XX%」\n开启后会挂一个前台服务保持定时刷新',
                    ),
                    value: state.islandEnabled,
                    activeTrackColor: const Color(0xFF34C759),
                    activeThumbColor: Colors.white,
                    onChanged: (v) async {
                      if (v) {
                        await state.native.requestNotificationPermission();
                        final st = await state.native.getCapabilityStatus();
                        if (st['notificationsEnabled'] != true &&
                            context.mounted) {
                          final go = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text('需要开启通知权限'),
                              content: const Text(
                                '新安装的 App 在小米系统上默认关闭通知权限，开启后灵动岛和通知才能显示。',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx, false),
                                  child: const Text('稍后'),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.pop(ctx, true),
                                  child: const Text('去开启'),
                                ),
                              ],
                            ),
                          );
                          if (go == true)
                            await state.native.openNotificationSettings();
                          return;
                        }
                      }
                      await state.setIslandEnabled(v);
                    },
                  ),
                  ListTile(
                    dense: true,
                    title: Text(
                      '系统权限状态：通知 ${state.capabilities['notificationsEnabled'] == true ? "已开启" : "未开启"} · 实时活动 ${state.capabilities['canPostPromoted'] == true ? "已授权" : "未授权"}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: TextButton(
                      onPressed: state.refreshCapabilities,
                      child: const Text('重新检测'),
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(
                      Icons.bolt_rounded,
                      color: Color(0xFF1677FF),
                    ),
                    title: const Text(
                      '实时活动权限设置',
                      style: TextStyle(fontSize: 14),
                    ),
                    subtitle: const Text(
                      '如灵动岛未显示，点此确认允许实时活动',
                      style: TextStyle(fontSize: 12),
                    ),
                    onTap: () => state.native.openPromotedSettings(),
                  ),
                  ListTile(
                    leading: const Icon(
                      Icons.notifications_outlined,
                      color: Color(0xFF1677FF),
                    ),
                    title: const Text(
                      '通知权限与渠道设置',
                      style: TextStyle(fontSize: 14),
                    ),
                    onTap: () => state.native.openNotificationSettings(),
                  ),
                  ListTile(
                    leading: const Icon(
                      Icons.battery_saver_rounded,
                      color: Color(0xFF34C759),
                    ),
                    title: Text(
                      state.capabilities['batteryOptimizationIgnored'] == true
                          ? '已忽略电池优化（后台刷新更稳）'
                          : '关闭电池优化（强烈建议开启）',
                      style: const TextStyle(fontSize: 14),
                    ),
                    subtitle: const Text(
                      '防止 HyperOS 后台冻结导致灵动岛数字不更新',
                      style: TextStyle(fontSize: 12),
                    ),
                    onTap: () =>
                        state.native.requestIgnoreBatteryOptimizations(),
                  ),
                  ListTile(
                    leading: const Icon(
                      Icons.rocket_launch_outlined,
                      color: Color(0xFFFF9800),
                    ),
                    title: const Text(
                      '开启小米自启动权限',
                      style: TextStyle(fontSize: 14),
                    ),
                    subtitle: const Text(
                      '让灵动岛在重启手机或后台被清理后自动恢复',
                      style: TextStyle(fontSize: 12),
                    ),
                    onTap: () => state.native.openAutoStartSettings(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            _sectionTitle('刷新频率与低电量提醒'),
            Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: Colors.grey.shade200),
              ),
              child: Column(
                children: [
                  ListTile(
                    title: Text(
                      '平时刷新间隔：${state.islandNormalMinutes} 分钟',
                      style: const TextStyle(fontSize: 14),
                    ),
                    subtitle: Slider(
                      min: 1,
                      max: 30,
                      divisions: 29,
                      value: state.islandNormalMinutes.toDouble().clamp(
                        1.0,
                        30.0,
                      ),
                      onChanged: (v) =>
                          state.updateIslandIntervals(normalMin: v.round()),
                    ),
                  ),
                  ListTile(
                    title: Text(
                      '充电时刷新间隔：${state.islandChargeMinutes} 分钟',
                      style: const TextStyle(fontSize: 14),
                    ),
                    subtitle: Slider(
                      min: 1,
                      max: 15,
                      divisions: 14,
                      value: state.islandChargeMinutes.toDouble().clamp(
                        1.0,
                        15.0,
                      ),
                      onChanged: (v) =>
                          state.updateIslandIntervals(chargeMin: v.round()),
                    ),
                  ),
                  SwitchListTile(
                    title: const Text('低电量提醒', style: TextStyle(fontSize: 14)),
                    value: state.lowAlertEnabled,
                    onChanged: (v) => state.setLowAlert(v),
                  ),
                  if (state.lowAlertEnabled)
                    ListTile(
                      title: Text(
                        '低电量阈值：${state.lowThreshold}%',
                        style: const TextStyle(fontSize: 13),
                      ),
                      subtitle: Slider(
                        min: 5,
                        max: 50,
                        divisions: 9,
                        value: state.lowThreshold.toDouble().clamp(5.0, 50.0),
                        onChanged: (v) => state.setLowAlert(
                          state.lowAlertEnabled,
                          threshold: v.round(),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            _sectionTitle('账号与电池绑定'),
            Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: Colors.grey.shade200),
              ),
              child: Column(
                children: [
                  ListTile(
                    title: Text(
                      '当前电池编号：${state.currentBatteryNo.isEmpty ? "-" : state.currentBatteryNo}',
                      style: const TextStyle(fontSize: 13),
                    ),
                    subtitle: Text(
                      '手机号：${state.authService.auth.mobile.isEmpty ? "未知" : _maskMobile(state.authService.auth.mobile)}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: TextButton(
                      onPressed: () => _editBatteryNo(context),
                      child: const Text('手动指定'),
                    ),
                  ),
                  if (state.batteryList.length > 1)
                    ListTile(
                      title: const Text(
                        '切换已购买电池',
                        style: TextStyle(fontSize: 14),
                      ),
                      subtitle: Text('共 ${state.batteryList.length} 块'),
                      onTap: () => _pickBattery(context),
                    ),
                  ListTile(
                    title: const Text(
                      '重新登录 / 切换账号',
                      style: TextStyle(fontSize: 14),
                    ),
                    leading: const Icon(
                      Icons.people_outline_rounded,
                      color: Color(0xFF1677FF),
                    ),
                    onTap: () async {
                      final newAuth = await Navigator.of(context)
                          .push<BatteryAuth>(
                            MaterialPageRoute(
                              builder: (_) => _ReLoginPage(state: state),
                            ),
                          );
                      if (newAuth != null) {
                        await state.onCredentialsObtained(newAuth);
                      }
                    },
                  ),
                  ListTile(
                    title: const Text(
                      '退出登录并清除本机凭证',
                      style: TextStyle(fontSize: 14, color: Colors.red),
                    ),
                    onTap: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('确认退出登录？'),
                          content: const Text('将关闭灵动岛并清除本机保存的登录凭证。'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('取消'),
                            ),
                            FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.red,
                              ),
                              onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('退出'),
                            ),
                          ],
                        ),
                      );
                      if (ok == true) await state.logout();
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Center(
              child: Text(
                '小哈锂电独立客户端 · 凭证仅存本机',
                style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _maskMobile(String m) => m.length >= 7
      ? '${m.substring(0, 3)}****${m.substring(m.length - 4)}'
      : m;
  Widget _sectionTitle(String t) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
    child: Text(
      t,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: Colors.grey,
      ),
    ),
  );
  void _editBatteryNo(BuildContext context) {
    final ctrl = TextEditingController(text: state.currentBatteryNo);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('指定电池编号'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            hintText: '10位电池编号',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              state.manualSetBatteryNo(ctrl.text);
            },
            child: const Text('保存并刷新'),
          ),
        ],
      ),
    );
  }

  void _pickBattery(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => ListView(
        shrinkWrap: true,
        children: [
          for (final b in state.batteryList)
            ListTile(
              title: Text('电池 ${b['batteryNo'] ?? b['batteryCode'] ?? b}'),
              onTap: () {
                Navigator.pop(ctx);
                state.manualSetBatteryNo(
                  (b['batteryNo'] ?? b['batteryCode'] ?? '').toString(),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _ReLoginPage extends StatelessWidget {
  final AppState state;
  const _ReLoginPage({required this.state});
  @override
  Widget build(BuildContext context) {
    return LoginPage(
      authService: state.authService,
      embedded: true,
      onSuccess: (auth) {
        Navigator.of(context).pop(auth);
      },
    );
  }
}
