import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../models/battery_models.dart';
import '../../services/auth_service.dart';
import '../../services/native_bridge.dart';

class LoginPage extends StatefulWidget {
  final AuthService authService;
  final ValueChanged<BatteryAuth> onSuccess;
  final bool embedded;
  const LoginPage({
    super.key,
    required this.authService,
    required this.onSuccess,
    this.embedded = false,
  });
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  late final WebViewController _controller;
  Timer? _pollTimer;
  bool _verifying = false;
  bool _loadingPage = true;
  bool _finished = false;
  String _status = '请在下方官方页面输入手机号与验证码完成登录，成功后将自动进入';
  final TextEditingController _manualCtrl = TextEditingController();
  static const _landingUrl =
      'https://m.hellobike.com/AppHelloPowerSaaSH5/latest/index.html#/pages/user-center/battery/index';

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFFFFFFFF))
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (mounted) setState(() => _loadingPage = true);
            _checkAll();
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _loadingPage = false);
            _checkAll();
          },
          onUrlChange: (_) => _checkAll(),
        ),
      );
    _startOfficialLogin();
    _pollTimer = Timer.periodic(
      const Duration(milliseconds: 1000),
      (_) => _checkAll(),
    );
  }

  void _startOfficialLogin() {
    final url =
        Uri.parse('https://m.hellobike.com/AppAuthH5/latest/index.html#/')
            .replace(
              queryParameters: {'redirectUrl': _landingUrl, 'systemCode': '63'},
            );
    _controller.loadRequest(url);
  }

  Future<void> _checkAll() async {
    if (_verifying || _finished || !mounted) return;
    BatteryAuth? found;
    try {
      final nativeCookies = await NativeBridge().getWebViewCookies();
      if (nativeCookies.contains('h5_auth_userInfo_pro')) {
        found = AuthService.parseCredentialBlob(nativeCookies);
      }
    } catch (_) {}

    if (found == null) {
      try {
        final js = '''
(function() {
  var out = {
    cookie: document.cookie,
    url: window.location.href,
    ls: localStorage.getItem("login-info_power_pile_mp_pro"),
    authCookie: getCookieVal("h5_auth_userInfo_pro")
  };
  function getCookieVal(k) {
    var parts = ("; " + document.cookie).split("; " + k + "=");
    if (parts.length === 2) return decodeURIComponent(parts.pop().split(";").shift());
    return "";
  }
  return JSON.stringify(out);
})();
''';
        final raw = await _controller.runJavaScriptReturningResult(js);
        String decoded = '';
        try {
          final inner = json.decode(raw.toString());
          decoded = inner is String ? inner : raw.toString();
        } catch (_) {
          decoded = raw.toString().replaceAll('"', '');
        }
        try {
          final obj = json.decode(decoded);
          if (obj is Map) {
            if (obj['authCookie'] is String &&
                (obj['authCookie'] as String).isNotEmpty) {
              found = AuthService.parseCredentialBlob(
                'h5_auth_userInfo_pro=${obj['authCookie']}',
              );
            }
            found ??= AuthService.parseCredentialBlob(
              obj['cookie']?.toString() ?? '',
            );
            found ??= AuthService.parseCredentialBlob(
              obj['url']?.toString() ?? '',
            );
            if (found == null && obj['ls'] is String) {
              final ls = json.decode(obj['ls'] as String);
              if (ls is Map && ls['val'] != null)
                found = AuthService.parseCredentialBlob(json.encode(ls['val']));
            }
          }
        } catch (_) {}
      } catch (_) {}
    }

    if (found != null && found.token.isNotEmpty) {
      if (found.guid.isEmpty) {
        found = found.copyWith(guid: found.userNewId);
      }
      _verifying = true;
      if (mounted) setState(() => _status = '已获取登录凭证，正在进入电池首页...');
      _pollTimer?.cancel();
      _finished = true;
      widget.onSuccess(found);
    }
  }

  Future<void> _submitManual() async {
    final parsed = AuthService.parseCredentialBlob(_manualCtrl.text);
    if (parsed == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            '未识别到 token，请粘贴完整的 h5_auth_userInfo_pro Cookie 或含 token/ticket 的 JSON',
          ),
        ),
      );
      return;
    }
    _pollTimer?.cancel();
    widget.onSuccess(parsed);
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _manualCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('登录哈啰账号'),
        centerTitle: true,
        automaticallyImplyLeading: widget.embedded,
        actions: [
          IconButton(
            tooltip: '重新加载登录页',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => _controller.reload(),
          ),
          IconButton(
            tooltip: '手动导入凭证',
            icon: const Icon(Icons.key_rounded),
            onPressed: _showManualDialog,
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            color: const Color(0xFFEFF6FF),
            child: Row(
              children: [
                const Icon(
                  Icons.verified_user_outlined,
                  color: Color(0xFF1677FF),
                  size: 16,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _status,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF1E40AF),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Stack(
              children: [
                WebViewWidget(controller: _controller),
                if (_loadingPage) const LinearProgressIndicator(minHeight: 2),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showManualDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('手动导入登录凭证'),
        content: TextField(
          controller: _manualCtrl,
          maxLines: 5,
          decoration: const InputDecoration(
            hintText: '粘贴 h5_auth_userInfo_pro Cookie 内容，或 {"token":"...","ticket":"...","guid":"..."} JSON',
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
              _submitManual();
            },
            child: const Text('验证并登录'),
          ),
        ],
      ),
    );
  }
}
