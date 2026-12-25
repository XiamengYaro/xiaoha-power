import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../state/app_state.dart';
import '../widgets/liquid_glass.dart';

class TrackMapPage extends StatefulWidget {
  final AppState state;
  final bool embedded;
  const TrackMapPage({super.key, required this.state, this.embedded = false});
  @override
  State<TrackMapPage> createState() => _TrackMapPageState();
}

class _TrackMapPageState extends State<TrackMapPage> {
  late final WebViewController _controller;
  bool _mapReady = false;
  bool _ringing = false;
  bool _playing = false;
  String _playTimeText = '';
  int _playIndex = 0;
  String _mapStyleKey = 'normal';
  int _lineColorIndex = 0;

  final List<Map<String, String>> _lineColors = const [
    {'hex': '#1677FF', 'name': '高德蓝'},
    {'hex': '#19B368', 'name': '翡翠绿'},
    {'hex': '#FF6A00', 'name': '活力橙'},
    {'hex': '#722ED1', 'name': '极光紫'},
  ];

  String? _lastRenderedSig;
  int _renderSeq = 0;
  HttpServer? _localServer;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFFF2F1EE))
      ..addJavaScriptChannel('AmapChannel', onMessageReceived: _onMapMessage)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            Future.delayed(const Duration(milliseconds: 600), () {
              if (mounted && !_mapReady) {
                setState(() => _mapReady = true);
                _pushTrackToMap(forceFit: true);
              }
            });
          },
        ),
      );
    _loadHtml();
    widget.state.addListener(_onStateChanged);
    Future.microtask(() {
      if (mounted) widget.state.loadTrack();
    });
  }

  Future<void> _loadHtml() async {
    String html = await rootBundle.loadString('assets/amap_track_map.html');
    html = html.replaceAll(
      '</head>',
      '<style>#map{width:100vw;height:100vh;}</style></head>',
    );
    _localServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final port = _localServer!.port;
    final htmlBytes = utf8.encode(html);
    _localServer!.listen((HttpRequest req) async {
      req.response.statusCode = HttpStatus.ok;
      req.response.headers.set(
        HttpHeaders.contentTypeHeader,
        'text/html; charset=utf-8',
      );
      req.response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
      req.response.add(htmlBytes);
      await req.response.close();
    });
    await _controller.loadRequest(
      Uri.parse('http://127.0.0.1:$port/track_map.html'),
    );
  }

  @override
  void dispose() {
    widget.state.removeListener(_onStateChanged);
    _localServer?.close(force: true);
    super.dispose();
  }

  void _onStateChanged() {
    if (!mounted) return;
    setState(() {});
    _pushTrackToMap(forceFit: false);
  }

  String _trackSignature(AppState s) {
    final tracks = s.trackResult.tracks;
    final loc = s.trackResult.location;
    return '${s.selectedMinutes}|${tracks.length}|${tracks.isNotEmpty ? '${tracks.first.locateTime}_${tracks.last.locateTime}' : ''}|${loc?.lat},${loc?.lng},${loc?.locateTime}|${_lineColors[_lineColorIndex]['hex']}';
  }

  Future<void> _pushTrackToMap({bool forceFit = false}) async {
    if (!_mapReady || !mounted) return;
    final s = widget.state;
    final sig = _trackSignature(s);
    if (!forceFit && sig == _lastRenderedSig) return;
    _lastRenderedSig = sig;
    final seq = ++_renderSeq;

    final tracksJson = s.trackResult.tracks
        .map((t) => {'lat': t.lat, 'lng': t.lng, 'time': t.locateTime})
        .toList();
    final loc = s.trackResult.location;
    final payload = json.encode({
      'tracks': tracksJson,
      'location': loc != null
          ? {
              'lat': loc.lat,
              'lng': loc.lng,
              'time': loc.locateTime,
              'address': loc.address.isNotEmpty
                  ? loc.address
                  : (s.lastAddress ?? ''),
            }
          : null,
      'color': _lineColors[_lineColorIndex]['hex'],
      'fitSig': sig,
      'forceFit': forceFit,
    });

    // Ensure map object is initialized in JS context before rendering
    await _controller.runJavaScript('window.__pendingTrack = $payload;');
    if (seq != _renderSeq || !mounted) return;
    await _controller.runJavaScript(
      'if (typeof renderData === "function") { renderData(window.__pendingTrack); }',
    );
  }

  Future<void> _js(String script) async {
    try {
      await _controller.runJavaScript(script);
    } catch (_) {}
  }

  Future<void> _onMapMessage(JavaScriptMessage msg) async {
    try {
      final data = json.decode(msg.message);
      if (data is! Map) return;
      final type = data['type'];
      if (type == 'ready') {
        if (mounted && !_mapReady) {
          setState(() => _mapReady = true);
        }
        _pushTrackToMap(forceFit: true);
      } else if (type == 'pointClick') {
        final idx = data['index'] as int? ?? 0;
        final lat = (data['lat'] as num?)?.toDouble() ?? 0;
        final lng = (data['lng'] as num?)?.toDouble() ?? 0;
        final addr = await widget.state.api.regeoAddress(lng, lat);
        if (addr.isNotEmpty && mounted) {
          await _controller.runJavaScript(
            'updateInfoAddress(${json.encode(addr)});',
          );
        }
        if (idx >= 0) _playIndex = idx;
      } else if (type == 'playTick') {
        if (mounted) {
          setState(() {
            _playTimeText = '${data['time'] ?? ''}';
            _playIndex = data['index'] as int? ?? 0;
          });
        }
      } else if (type == 'playEnd') {
        if (mounted) setState(() => _playing = false);
      }
    } catch (_) {}
  }

  Future<void> _openNavigation() async {
    final loc = widget.state.trackResult.location;
    if (loc == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('暂无位置信息，无法导航')));
      return;
    }
    final uriAmap = Uri.parse(
      'amapuri://route/plan/?sourceApplication=xiaoha&to=${Uri.encodeComponent('${loc.lng},${loc.lat}')}&mode=ride&t=2',
    );
    final uriWeb = Uri.parse(
      'https://uri.amap.com/navigation?to=${loc.lng},${loc.lat},${Uri.encodeComponent("电池位置")}&mode=ride&coordinate=gaode&callnative=1',
    );
    try {
      if (await canLaunchUrl(uriAmap)) {
        await launchUrl(uriAmap, mode: LaunchMode.externalApplication);
        return;
      }
    } catch (_) {}
    await launchUrl(uriWeb, mode: LaunchMode.externalApplication);
  }

  Future<void> _ringBell() async {
    final s = widget.state;
    if (_ringing) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('电池响铃中，请稍后再试')));
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('确认响铃寻电？'),
        content: const Text('下发后电池扬声器将发出响声用于近距离寻找，请确认电池处于安全环境。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF1677FF),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('开始响铃'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _ringing = true);
    try {
      final reqId = await s.api.ringBell(s.currentBatteryNo);
      bool finished = false;
      for (int i = 0; i < 4; i++) {
        await Future.delayed(const Duration(seconds: 1));
        final r = await s.api.pollBellResult(s.currentBatteryNo, reqId);
        if (r == 1) {
          finished = true;
          if (mounted) {
            ScaffoldMessenger.of(context)
                .showSnackBar(const SnackBar(content: Text('响铃成功！')));
          }
          break;
        } else if (r == 0) {
          finished = true;
          if (mounted) {
            ScaffoldMessenger.of(context)
                .showSnackBar(const SnackBar(content: Text('响铃失败，请稍后再试')));
          }
          break;
        }
      }
      if (!finished && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('操作超时，请稍后再试')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('响铃请求失败：$e')));
      }
    } finally {
      if (mounted) setState(() => _ringing = false);
    }
  }

  Future<void> _showStyleMenu() async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        Widget tile(String key, IconData icon, String title, String sub) {
          final active = _mapStyleKey == key;
          return ListTile(
            leading: Icon(
              icon,
              color: active ? const Color(0xFF1677FF) : Colors.black54,
            ),
            title: Text(
              title,
              style: TextStyle(
                fontWeight: active ? FontWeight.w700 : FontWeight.normal,
              ),
            ),
            subtitle: Text(sub, style: const TextStyle(fontSize: 12)),
            trailing: active
                ? const Icon(
                    Icons.check_circle_rounded,
                    color: Color(0xFF1677FF),
                  )
                : null,
            onTap: () => Navigator.pop(ctx, key),
          );
        }

        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 16, bottom: 6),
                child: Text(
                  '地图样式',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
              tile('normal', Icons.map_rounded, '高德标准', '经典蓝绿配色，路名与 POI 完整清晰'),
              tile(
                'whitesmoke',
                Icons.wb_sunny_outlined,
                '清新简约',
                '低饱和浅色底图，突出轨迹线',
              ),
              tile('satellite', Icons.public_rounded, '卫星影像', '真实航拍卫星图 + 路网标注'),
              const SizedBox(height: 10),
            ],
          ),
        );
      },
    );
    if (selected != null && mounted) {
      setState(() => _mapStyleKey = selected);
      _js('setMapStyle(${json.encode(selected)});');
    }
  }

  String get _styleLabel => switch (_mapStyleKey) {
    'whitesmoke' => '清新',
    'satellite' => '卫星',
    _ => '标准',
  };

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final loc = s.trackResult.location;
    final tracks = s.trackResult.tracks;
    DateTime? lastTime;
    if (loc?.locateTime != null) {
      final n = int.tryParse('${loc!.locateTime}') ?? 0;
      if (n > 0) {
        lastTime = DateTime.fromMillisecondsSinceEpoch(
          n < 10000000000 ? n * 1000 : n,
        );
      }
    }
    final isStale =
        lastTime != null && DateTime.now().difference(lastTime).inHours >= 24;

    return Scaffold(
      backgroundColor: const Color(0xFFF2F1EE),
      body: Stack(
        children: [
          Positioned.fill(
            child: WebViewWidget(
              controller: _controller,
              gestureRecognizers: const <Factory<OneSequenceGestureRecognizer>>{
                Factory<OneSequenceGestureRecognizer>(
                  EagerGestureRecognizer.new,
                ),
              },
            ),
          ),
          // Loading indicator overlay
          if (!_mapReady)
            const Positioned.fill(
              child: ColoredBox(
                color: Color(0xFFF5F6F8),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(color: Color(0xFF1677FF)),
                      SizedBox(height: 14),
                      Text(
                        '正在加载高德矢量地图...',
                        style: TextStyle(fontSize: 13, color: Colors.black54),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          // Top info card
          SafeArea(
            top: !widget.embedded,
            child: Padding(
              padding: EdgeInsets.fromLTRB(12, widget.embedded ? 4 : 10, 12, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!widget.embedded)
                    _roundIcon(
                      icon: Icons.arrow_back_ios_new_rounded,
                      size: 38,
                      iconSize: 18,
                      onTap: () => Navigator.pop(context),
                    ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.82),
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.08),
                              blurRadius: 12,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEFF6FF),
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: const Text(
                                    '最新上报',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF1677FF),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    _fmtTime(loc?.locateTime),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF222222),
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (isStale)
                                  const Text(
                                    '已超24h',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: Colors.red,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Padding(
                                  padding: EdgeInsets.only(top: 1),
                                  child: Icon(
                                    Icons.location_on_rounded,
                                    size: 14,
                                    color: Color(0xFF1677FF),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    loc?.address.isNotEmpty == true
                                        ? loc!.address
                                        : ((s.lastAddress ?? '').isNotEmpty
                                              ? s.lastAddress!
                                              : '正在获取位置...'),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: Color(0xFF444444),
                                      height: 1.35,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Right floating toolbar
          Positioned(
            right: 12,
            top: 120,
            child: Column(
              children: [
                _toolbarGroup([
                  _ToolbarItem(
                    icon: Icons.layers_outlined,
                    label: _styleLabel,
                    onTap: _showStyleMenu,
                  ),
                  const _DividerLine(),
                  _ToolbarItem(
                    icon: Icons.add_rounded,
                    onTap: () => _js('zoomBy(1);'),
                  ),
                  _ToolbarItem(
                    icon: Icons.remove_rounded,
                    onTap: () => _js('zoomBy(-1);'),
                  ),
                ]),
                const SizedBox(height: 10),
                _toolbarGroup([
                  _ToolbarItem(
                    icon: Icons.my_location_rounded,
                    onTap: () => _js('focusLocation();'),
                  ),
                  const _DividerLine(),
                  _ToolbarItem(
                    icon: Icons.route_rounded,
                    onTap: () => _js('focusTrack();'),
                  ),
                ]),
              ],
            ),
          ),
          // Playback status floating pill when playing
          if (_playing)
            Positioned(
              left: 16,
              bottom: 168,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.circle, size: 9, color: Color(0xFFFF6A00)),
                    const SizedBox(width: 6),
                    Text(
                      '回放中 ${_playIndex + 1}/${tracks.length}  $_playTimeText',
                      style: const TextStyle(fontSize: 12, color: Colors.white),
                    ),
                  ],
                ),
              ),
            ),
          // Bottom panel
          Positioned(
            left: 12,
            right: 12,
            bottom:
                MediaQuery.of(context).padding.bottom +
                (widget.embedded ? 84 : 10),
            child: LiquidGlass(
              borderRadius: BorderRadius.circular(22),
              blurSigma: 28,
              tintOpacity: 0.72,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 9),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (final t in s.timeLimits)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: _durationChip(s, t),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        // Track line color dot switcher
                        GestureDetector(
                          onTap: () {
                            setState(() {
                              _lineColorIndex =
                                  (_lineColorIndex + 1) % _lineColors.length;
                            });
                            _pushTrackToMap(forceFit: false);
                          },
                          child: Container(
                            margin: const EdgeInsets.only(left: 4),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF5F7FA),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 11,
                                  height: 11,
                                  decoration: BoxDecoration(
                                    color: _parseHexColor(
                                      _lineColors[_lineColorIndex]['hex']!,
                                    ),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                const Text(
                                  '线色',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.black54,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF1677FF),
                              side: BorderSide(
                                color: const Color(0xFF1677FF)
                                    .withValues(alpha: 0.35),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: () {
                              if (tracks.length < 2) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('当前时段轨迹点不足，无法回放'),
                                  ),
                                );
                                return;
                              }
                              setState(() => _playing = !_playing);
                              _js('togglePlay();');
                            },
                            icon: Icon(
                              _playing
                                  ? Icons.stop_rounded
                                  : Icons.play_arrow_rounded,
                              size: 19,
                            ),
                            label: Text(
                              _playing ? '停止' : '轨迹回放',
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.visible,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (s.detail.supportBell)
                          SizedBox(
                            width: 66,
                            child: IconButton.outlined(
                              style: IconButton.styleFrom(
                                foregroundColor: _ringing
                                    ? Colors.orange
                                    : const Color(0xFF555555),
                                side: BorderSide(color: Colors.grey.shade200),
                                padding: EdgeInsets.zero,
                                minimumSize: const Size(46, 44),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              tooltip: '响铃寻电',
                              onPressed: _ringBell,
                              icon: Icon(
                                _ringing
                                    ? Icons.notifications_active_rounded
                                    : Icons.notifications_none_rounded,
                                size: 21,
                              ),
                            ),
                          ),
                        if (s.detail.supportBell) const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF1677FF),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: _openNavigation,
                            icon: const Icon(Icons.near_me_rounded, size: 18),
                            label: const Text(
                              '导航寻电',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (s.loadingTrack)
            const Positioned(
              top: 112,
              left: 20,
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Color(0xFF1677FF),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _durationChip(AppState s, Map<String, dynamic> t) {
    final code = int.tryParse('${t['code']}') ?? 120;
    final selected = s.selectedMinutes == code;
    return GestureDetector(
      onTap: () {
        if (s.loadingTrack) return;
        s.loadTrack(minutes: code);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF1677FF) : const Color(0xFFF3F5F8),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          '${t['name'] ?? '${code ~/ 60}小时'}',
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
            color: selected ? Colors.white : const Color(0xFF444444),
          ),
        ),
      ),
    );
  }

  Widget _roundIcon({
    required IconData icon,
    required VoidCallback onTap,
    double size = 40,
    double iconSize = 20,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.82),
          borderRadius: BorderRadius.circular(13),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.1),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Icon(icon, size: iconSize, color: const Color(0xFF333333)),
      ),
    );
  }

  Widget _toolbarGroup(List<Widget> items) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.09),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: items),
    );
  }

  String _fmtTime(dynamic t) {
    if (t == null) return '-';
    if (t is String && t.contains('-')) return t;
    final n = int.tryParse(t.toString()) ?? 0;
    if (n <= 0) return '-';
    final ms = n < 10000000000 ? n * 1000 : n;
    final dt = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}:${dt.second.toString().padLeft(2, '0')}';
  }
}

Color _parseHexColor(String hex) =>
    Color(int.parse(hex.replaceAll('#', ''), radix: 16) + 0xFF000000);

class _ToolbarItem extends StatelessWidget {
  final IconData icon;
  final String? label;
  final VoidCallback onTap;
  const _ToolbarItem({required this.icon, this.label, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 10),
        child: label != null
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 19, color: const Color(0xFF333333)),
                  const SizedBox(height: 1),
                  Text(
                    label!,
                    style: const TextStyle(
                      fontSize: 9,
                      color: Color(0xFF666666),
                    ),
                  ),
                ],
              )
            : Icon(icon, size: 20, color: const Color(0xFF333333)),
      ),
    );
  }
}

class _DividerLine extends StatelessWidget {
  const _DividerLine();
  @override
  Widget build(BuildContext context) =>
      Container(height: 1, width: 26, color: Colors.grey.shade200);
}
