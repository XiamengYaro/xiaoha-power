import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../models/battery_models.dart';
import '../../services/auth_service.dart';

class OfficialWebPage extends StatefulWidget {
  final String title;
  final String url;
  final BatteryAuth auth;
  final bool injectQueryAuth;
  const OfficialWebPage({
    super.key,
    required this.title,
    required this.url,
    required this.auth,
    this.injectQueryAuth = true,
  });
  static const String saasBase =
      'https://m.hellobike.com/AppHelloPowerSaaSH5/latest/index.html';
  static const String powerH5Base =
      'https://m.hellobike.com/AppHelloPowerH5/latest/index.html';
  static Future<void> openSaasHash(
    BuildContext context, {
    required String title,
    required String hashPath,
    required Map<String, String> query,
    required BatteryAuth auth,
  }) {
    final qp = StringBuffer();
    query.forEach(
      (k, v) =>
          qp.write('${qp.isEmpty ? '?' : '&'}$k=${Uri.encodeComponent(v)}'),
    );
    final url = '$saasBase#/$hashPath$qp';
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => OfficialWebPage(title: title, url: url, auth: auth),
      ),
    );
  }

  @override
  State<OfficialWebPage> createState() => _OfficialWebPageState();
}

class _OfficialWebPageState extends State<OfficialWebPage> {
  late final WebViewController _controller;
  final WebViewCookieManager _cookieManager = WebViewCookieManager();
  bool _loading = true;
  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (mounted) setState(() => _loading = true);
            _controller.runJavaScript(AuthService.buildAuthJs(widget.auth));
          },
          onPageFinished: (_) async {
            await _controller.runJavaScript(
              AuthService.buildAuthJs(widget.auth),
            );
            if (mounted) setState(() => _loading = false);
          },
        ),
      );
    _seedAndLoad();
  }

  Future<void> _seedAndLoad() async {
    final cookieVal = Uri.encodeComponent(
      '{"token":"${widget.auth.token}","ticket":"${widget.auth.ticket}","guid":"${widget.auth.effectiveGuid}","userNewId":"${widget.auth.effectiveUserNewId}","mobile":"${widget.auth.mobile}"}',
    );
    await _cookieManager.setCookie(
      WebViewCookie(
        name: 'h5_auth_userInfo_pro',
        value: cookieVal,
        domain: '.hellobike.com',
        path: '/',
      ),
    );
    var uri = Uri.parse(widget.url);
    if (widget.injectQueryAuth && uri.fragment.isNotEmpty) {
      final hash = uri.fragment;
      final qIdx = hash.indexOf('?');
      final pathPart = qIdx >= 0 ? hash.substring(0, qIdx) : hash;
      final queryPart = qIdx >= 0 ? hash.substring(qIdx + 1) : '';
      final merged = <String, String>{};
      for (final seg in queryPart.split('&')) {
        final idx = seg.indexOf('=');
        if (idx > 0) merged[seg.substring(0, idx)] = seg.substring(idx + 1);
      }
      merged['token'] = widget.auth.token;
      if (widget.auth.ticket.isNotEmpty) merged['ticket'] = widget.auth.ticket;
      merged['guid'] = widget.auth.effectiveGuid;
      final newHash =
          '$pathPart?${merged.entries.map((e) => '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}').join('&')}';
      uri = uri.replace(fragment: newHash);
    }
    await _controller.loadRequest(uri);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => _controller.reload(),
          ),
          IconButton(
            icon: const Icon(Icons.open_in_browser_rounded),
            tooltip: '浏览器打开',
            onPressed: () async {
              await launchUrl(
                Uri.parse(widget.url),
                mode: LaunchMode.externalApplication,
              );
            },
          ),
        ],
      ),
      body: Stack(
        children: [
          WebViewWidget(controller: _controller),
          if (_loading) const LinearProgressIndicator(minHeight: 2),
        ],
      ),
    );
  }
}
