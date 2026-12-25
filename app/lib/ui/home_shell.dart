import 'dart:ui' as ui;

import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../state/app_state.dart';
import 'auth/login_page.dart';
import 'pages/main_sub_pages.dart';
import 'pages/settings_page.dart';
import 'pages/track_map_page.dart';
import 'tabs/battery_tabs.dart';
import 'widgets/flat_tab_bar.dart';

class HomeShell extends StatelessWidget {
  final AppState state;
  const HomeShell({super.key, required this.state});
  @override
  Widget build(BuildContext context) {
    if (state.initializing) {
      return const Scaffold(
        body: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFDDF6EE), Color(0xFFF4F7FB)],
            ),
          ),
          child: Center(
            child: CircularProgressIndicator(color: Color(0xFF1677FF)),
          ),
        ),
      );
    }
    if (!state.loggedIn) {
      return LoginPage(
        authService: state.authService,
        onSuccess: (auth) async {
          try {
            await state.onCredentialsObtained(auth);
          } catch (e) {
            if (context.mounted) {
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text('登录后拉取电池数据失败：$e')));
            }
          }
        },
      );
    }
    return _MainScaffold(state: state);
  }
}

/// Physics that freezes page position while the bottom dock droplet is being
/// dragged, then snaps smoothly with fling velocity when released.
class _DockDrivenPagePhysics extends PageScrollPhysics {
  final bool Function() isDockDragging;

  final int Function() currentPage;

  const _DockDrivenPagePhysics({
    required this.isDockDragging,
    required this.currentPage,
    super.parent,
  });

  @override
  _DockDrivenPagePhysics applyTo(ScrollPhysics? ancestor) {
    return _DockDrivenPagePhysics(
      isDockDragging: isDockDragging,
      currentPage: currentPage,
      parent: buildParent(ancestor),
    );
  }

  @override
  bool shouldAcceptUserOffset(ScrollMetrics position) {
    // On the map page, horizontal touch drags belong to the map (panning),
    // while dock drags and programmatic page switches still work.
    if (currentPage() == 1) return false;
    return super.shouldAcceptUserOffset(position);
  }

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    if (isDockDragging()) return null;
    return super.createBallisticSimulation(position, velocity);
  }
}

class _MainScaffold extends StatefulWidget {
  final AppState state;
  const _MainScaffold({required this.state});
  @override
  State<_MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends State<_MainScaffold>
    with SingleTickerProviderStateMixin {
  late final PageController _pageController = PageController();
  final ValueNotifier<double> _posNotifier = ValueNotifier<double>(0);
  final ScrollController _homeScroll = ScrollController();

  late final Ticker _springTicker = createTicker(_onSpringTick);
  Duration? _lastSpringTick;
  bool _springRunning = false;
  double _springPos = 0;
  double _springVel = 0;
  double _springTarget = 0;
  bool _holdingPage = false;

  static const SpringDescription _kSpring = SpringDescription(
    mass: 1.0,
    stiffness: 1000.0,
    // Critical damping coefficient: 2 * dampingRatio(1.0) * sqrt(stiffness).
    damping: 63.24555320336759,
  );

  int _currentPage = 0;
  static const _titles = ['小哈锂电', '电池轨迹', '电池检测', '价值与服务'];

  @override
  void initState() {
    super.initState();
    Future.microtask(() => widget.state.loadTrack());
  }

  @override
  void dispose() {
    if (_holdingPage) {
      _holdingPage = false;
    }
    _springTicker.dispose();
    _pageController.dispose();
    _posNotifier.dispose();
    _homeScroll.dispose();
    super.dispose();
  }

  double get _posValue {
    if (_pageController.hasClients && _pageController.page != null) {
      return _pageController.page!.clamp(0.0, 3.0);
    }
    return _posNotifier.value.clamp(0.0, 3.0);
  }

  void _acquireHold() {
    if (_holdingPage || !_pageController.hasClients) return;
    final pos = _pageController.position;
    pos.hold(() {});
    _holdingPage = true;
  }

  void _releasePageHold() {
    if (!_holdingPage) return;
    _holdingPage = false;
    if (_pageController.hasClients) {
      // Transition cleanly from HoldScrollActivity to IdleScrollActivity without goBallistic.
      // Inside HoldScrollActivity, hold() was created via beginActivity(HoldScrollActivity(...)).
      // Calling goIdle() disposes current activity and enters IdleScrollActivity, zero bounce.
      final pos = _pageController.position;
      if (pos is ScrollPositionWithSingleContext) {
        pos.goIdle();
      }
    }
  }

  void _writePixelsForPage(double page) {
    if (!_pageController.hasClients) return;
    final position = _pageController.position;
    final width = position.viewportDimension;
    if (width <= 0) return;
    final targetPx = (page * width).clamp(0.0, position.maxScrollExtent);
    if ((position.pixels - targetPx).abs() > 0.001) {
      // setPixels is public, updates pixels & notifies listeners WITHOUT triggering ballistic activity.
      position.setPixels(targetPx);
    }
    if ((_posNotifier.value - page).abs() > 0.00001) {
      _posNotifier.value = page;
    }
  }

  void _startSpringTo(double targetPage, {double initialVelocity = 0}) {
    _springTarget = targetPage.clamp(0.0, 3.0);
    _springPos = _posValue;
    _springVel = initialVelocity;
    _springRunning = true;
    _acquireHold();
    if (!_springTicker.isActive) {
      _lastSpringTick = null;
      _springTicker.start();
    }
  }

  void _onSpringTick(Duration elapsed) {
    if (!_springRunning) {
      _springTicker.stop();
      return;
    }
    final prev = _lastSpringTick ?? elapsed;
    var dt = (elapsed - prev).inMicroseconds / 1e6;
    _lastSpringTick = elapsed;
    if (dt <= 0 || dt > 0.064) dt = 1 / 60.0;

    final sim = SpringSimulation(
      _kSpring,
      _springPos,
      _springTarget,
      _springVel,
    );
    final newX = sim.x(dt);
    final newV = sim.dx(dt);
    _springPos = newX;
    _springVel = newV;

    final done = (newX - _springTarget).abs() < 0.0006 && newV.abs() < 0.01;
    final page = done ? _springTarget : newX.clamp(0.0, 3.0);
    _writePixelsForPage(page);

    if (done) {
      _springRunning = false;
      _springTicker.stop();
      // Release hold WITHOUT triggering a new ballistic snap: since page is already an exact
      // integer, forcePixels landed on exact pixel and spring physics settles to target (0 velocity).
      // To be 100% safe against jump, land exact integer first then release hold.
      _writePixelsForPage(_springTarget);
      _releasePageHold();
      _posNotifier.value = _springTarget;
      if (_currentPage != _springTarget.round()) {
        setState(() => _currentPage = _springTarget.round().clamp(0, 3));
      }
    }
  }

  void _goPage(int page) {
    final target = page.clamp(0, 3);
    if (_posValue.round() == target && (_posValue - target).abs() < 0.002) {
      return;
    }
    // GlassTabBar needs the new target immediately so its lifted lens and
    // jelly indicator animate toward the chosen tab while PageView follows.
    if (_currentPage != target) {
      setState(() => _currentPage = target);
    }
    _startSpringTo(target.toDouble());
  }

  Route<T> _softRoute<T>(Widget page) {
    return PageRouteBuilder<T>(
      transitionDuration: const Duration(milliseconds: 260),
      reverseTransitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (_, _, _) => page,
      transitionsBuilder: (_, anim, _, child) {
        final curved = CurvedAnimation(
          parent: anim,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.03),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  void _openSettings() {
    Navigator.of(context)
        .push(_softRoute(SettingsPage(state: widget.state)))
        .then((_) {
          if (mounted) widget.state.refreshCapabilities();
        });
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final topInset = MediaQuery.of(context).padding.top;
    final bottomInset = MediaQuery.of(context).padding.bottom;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.dark,
        systemNavigationBarContrastEnforced: false,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F7FB),
        extendBody: true,
        body: NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n.depth == 0 && !_springRunning) {
              final pos = _posValue;
              if ((_posNotifier.value - pos).abs() > 0.0005) {
                _posNotifier.value = pos;
              }
              final nearest = pos.round().clamp(0, 3);
              if (nearest != _currentPage) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) setState(() => _currentPage = nearest);
                });
              }
            }
            return false;
          },
          child: Stack(
            children: [
              // Unified gradient canvas behind all 4 main pages (seamless transition)
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0.0, 0.24, 0.55, 1.0],
                      colors: [
                        const Color(0xFFD4F4E8),
                        const Color(0xFFF0F8F7),
                        const Color(0xFFF4F7FB),
                        const Color(0xFFF4F7FB),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.only(top: topInset + 48),
                child: PageView(
                  controller: _pageController,
                  physics: _DockDrivenPagePhysics(
                    isDockDragging: () => _springRunning,
                    currentPage: () => _currentPage,
                  ),
                  children: [
                    _KeepAlivePage(
                      child: _BatteryMainPage(
                        state: s,
                        homeScroll: _homeScroll,
                        onOpenMap: () => _goPage(1),
                      ),
                    ),
                    _KeepAlivePage(
                      child: TrackMapPage(state: s, embedded: true),
                    ),
                    _KeepAlivePage(child: ReportsMainPage(state: s)),
                    _KeepAlivePage(
                      child: ProfileMainPage(
                        state: s,
                        onOpenSettings: _openSettings,
                      ),
                    ),
                  ],
                ),
              ),
              // Header transition layer: top color flows into page + soft blur mask
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: topInset + 66,
                child: IgnorePointer(
                  child: Stack(
                    children: [
                      // Progressive edge blur: sharp on page, blurred near status bar
                      ShaderMask(
                        shaderCallback: (rect) {
                          return const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: [0.0, 0.62, 1.0],
                            colors: [
                              Colors.black,
                              Colors.black,
                              Colors.transparent,
                            ],
                          ).createShader(rect);
                        },
                        blendMode: BlendMode.dstIn,
                        child: BackdropFilter(
                          filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                          child: const SizedBox.expand(),
                        ),
                      ),
                      // Smooth mint-to-clear fade with no hard bottom border
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: const [0.0, 0.72, 1.0],
                            colors: [
                              const Color(0xFFD4F4E8),
                              const Color(0xFFE2F6EF).withValues(alpha: 0.85),
                              const Color(0xFFE2F6EF).withValues(alpha: 0.0),
                            ],
                          ),
                        ),
                        child: const SizedBox.expand(),
                      ),
                    ],
                  ),
                ),
              ),
              // Unified title bar with crossfade & subtle slide between page titles
              Positioned(
                top: topInset,
                left: 0,
                right: 0,
                height: 48,
                child: ListenableBuilder(
                  listenable: _posNotifier,
                  builder: (context, _) {
                    final pos = _posValue;
                    return Stack(
                      alignment: Alignment.center,
                      children: [
                        for (var i = 0; i < _titles.length; i++)
                          _AnimatedTitleSlot(
                            title: _titles[i],
                            showIslandBadge: i == 0 && s.islandEnabled,
                            opacity: (1.0 - (pos - i).abs()).clamp(0.0, 1.0),
                            offsetX: (pos - i) * -22.0,
                          ),
                        Positioned(
                          right: 8,
                          child: Row(
                            children: [
                              _HeaderIconBtn(
                                tooltip: '蓝牙扫描精确电量',
                                icon: Icons.bluetooth_searching_rounded,
                                color: const Color(0xFF1677FF),
                                onPressed: s.loading
                                    ? null
                                    : () => s.refreshAll(withBluetooth: true),
                              ),
                              const SizedBox(width: 2),
                              _HeaderIconBtn(
                                tooltip: '设置',
                                icon: Icons.tune_rounded,
                                color: const Color(0xFF2B3A4A),
                                onPressed: _openSettings,
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              // Real GPU-refracting liquid-glass tab bar (GlassTabBar.bottom).
              // Provides lifted magnifying lens, backdrop displacement,
              // chromatic dispersion, jelly stretch and drag-to-select.
              if (s.lowPerformanceMode)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: FlatTabBar(
                    selectedIndex: _currentPage,
                    onSelected: _goPage,
                    items: const [
                      FlatTabItem(
                        icon: Icons.battery_std_rounded,
                        activeIcon: Icons.battery_charging_full_rounded,
                        label: '电池',
                      ),
                      FlatTabItem(
                        icon: Icons.map_outlined,
                        activeIcon: Icons.map_rounded,
                        label: '轨迹',
                      ),
                      FlatTabItem(
                        icon: Icons.assignment_outlined,
                        activeIcon: Icons.assignment_rounded,
                        label: '检测',
                      ),
                      FlatTabItem(
                        icon: Icons.person_outline_rounded,
                        activeIcon: Icons.person_rounded,
                        label: '我的',
                      ),
                    ],
                  ),
                )
              else
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: bottomInset,
                  child: GlassTabBar.bottom(
                    selectedIndex: _currentPage,
                    onTabSelected: _goPage,
                    horizontalPadding: 18,
                    verticalPadding: 6,
                    barHeight: 58,
                    barBorderRadius: 100,
                    spacing: 0,
                    tabPadding: EdgeInsets.zero,
                    iconSize: 22,
                    labelFontSize: 11,
                    iconLabelSpacing: 2,
                    quality: GlassQuality.premium,
                    backgroundQuality: GlassQuality.premium,
                    enableBlend: true,
                    blendAmount: 40,
                    indicatorBorderRadius: 100,
                    indicatorExpansion: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    indicatorPinchStrength: 0.55,
                    indicatorLens: IndicatorLensOptics.native,
                    magnification: 1.16,
                    pressScale: 1.05,
                    interactionBehavior: GlassInteractionBehavior.full,
                    glowOpacity: 0,
                    interactionGlowColor: Colors.transparent,
                    selectedIconColor: const Color(0xFF0D9488),
                    selectedLabelColor: const Color(0xFF0D9488),
                    unselectedIconColor: const Color(0xFF4E545C),
                    unselectedLabelColor: const Color(0xFF4E545C),
                    selectedLabelStyle: const TextStyle(
                      fontWeight: FontWeight.w700,
                    ),
                    unselectedLabelStyle: const TextStyle(
                      fontWeight: FontWeight.w500,
                    ),
                    tabs: const [
                      GlassTab(
                        icon: Icon(Icons.battery_std_rounded),
                        activeIcon: Icon(Icons.battery_charging_full_rounded),
                        label: '电池',
                      ),
                      GlassTab(
                        icon: Icon(Icons.map_outlined),
                        activeIcon: Icon(Icons.map_rounded),
                        label: '轨迹',
                      ),
                      GlassTab(
                        icon: Icon(Icons.assignment_outlined),
                        activeIcon: Icon(Icons.assignment_rounded),
                        label: '检测',
                      ),
                      GlassTab(
                        icon: Icon(Icons.person_outline_rounded),
                        activeIcon: Icon(Icons.person_rounded),
                        label: '我的',
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AnimatedTitleSlot extends StatelessWidget {
  final String title;
  final bool showIslandBadge;
  final double opacity;
  final double offsetX;
  const _AnimatedTitleSlot({
    required this.title,
    required this.showIslandBadge,
    required this.opacity,
    required this.offsetX,
  });

  @override
  Widget build(BuildContext context) {
    if (opacity <= 0.01) return const SizedBox.shrink();
    return Opacity(
      opacity: opacity,
      child: Transform.translate(
        offset: Offset(offsetX, 0),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 17,
                color: Color(0xFF16252F),
              ),
            ),
            if (showIslandBadge) ...[
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  '岛',
                  style: TextStyle(
                    fontSize: 10,
                    color: Color(0xFF16A34A),
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _HeaderIconBtn extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final Color color;
  final VoidCallback? onPressed;
  const _HeaderIconBtn({
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints.tightFor(width: 36, height: 36),
      icon: Icon(icon, color: color, size: 21),
      onPressed: onPressed,
    );
  }
}

class _KeepAlivePage extends StatefulWidget {
  final Widget child;
  const _KeepAlivePage({required this.child});
  @override
  State<_KeepAlivePage> createState() => _KeepAlivePageState();
}

class _KeepAlivePageState extends State<_KeepAlivePage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

class _BatteryMainPage extends StatefulWidget {
  final AppState state;
  final ScrollController homeScroll;
  final VoidCallback onOpenMap;
  const _BatteryMainPage({
    required this.state,
    required this.homeScroll,
    required this.onOpenMap,
  });

  @override
  State<_BatteryMainPage> createState() => _BatteryMainPageState();
}

class _BatteryMainPageState extends State<_BatteryMainPage> {
  bool _headerCollapsed = false;

  void _onScroll(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return;
    final px = n.metrics.pixels;
    if (px > 28 && !_headerCollapsed) {
      setState(() => _headerCollapsed = true);
    } else if (px <= 8 && _headerCollapsed) {
      setState(() => _headerCollapsed = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final homeScroll = widget.homeScroll;
    final onOpenMap = widget.onOpenMap;
    return DefaultTabController(
      length: 4,
      child: Column(
        children: [
          _BatteryHeader(state: s, collapsed: _headerCollapsed),
          if (s.errorMessage != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => s.refreshAll(),
                  borderRadius: BorderRadius.circular(12),
                  child: Ink(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF3E0).withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            s.errorMessage!,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFFE65100),
                            ),
                          ),
                        ),
                        const Text(
                          '重试',
                          style: TextStyle(
                            fontSize: 12,
                            color: Color(0xFF1677FF),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          Container(
            margin: const EdgeInsets.fromLTRB(14, 6, 14, 4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(16),
            ),
            child: TabBar(
              splashFactory: NoSplash.splashFactory,
              overlayColor: WidgetStateProperty.all(Colors.transparent),
              onTap: (i) {
                if (i == 1) s.loadStatus();
                if (i == 2) s.loadParams();
              },
              labelColor: const Color(0xFF0D9488),
              unselectedLabelColor: const Color(0xFF556170),
              labelStyle: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
              unselectedLabelStyle: const TextStyle(fontSize: 13.5),
              indicator: BoxDecoration(
                color: const Color(0xFF0D9488).withValues(alpha: 0.11),
                borderRadius: BorderRadius.circular(10),
              ),
              indicatorSize: TabBarIndicatorSize.tab,
              indicatorPadding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 5,
              ),
              dividerColor: Colors.transparent,
              padding: const EdgeInsets.all(3),
              labelPadding: EdgeInsets.zero,
              tabs: const [
                Tab(text: '电池'),
                Tab(text: '状态'),
                Tab(text: '参数'),
                Tab(text: '控制'),
              ],
            ),
          ),
          Expanded(
            child: NotificationListener<ScrollNotification>(
              onNotification: (n) {
                _onScroll(n);
                return false;
              },
              child: TabBarView(
              children: [
                RefreshIndicator(
                  onRefresh: () => s.refreshAll(),
                  child: ListView(
                    controller: homeScroll,
                    padding: const EdgeInsets.only(bottom: 118),
                    children: [BatteryTab0(state: s, onOpenMap: onOpenMap)],
                  ),
                ),
                RefreshIndicator(
                  onRefresh: () => s.loadStatus(),
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 118),
                    children: [StatusTab1(state: s)],
                  ),
                ),
                RefreshIndicator(
                  onRefresh: () => s.loadParams(),
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 118),
                    children: [ParamsTab2(state: s)],
                  ),
                ),
                RefreshIndicator(
                  onRefresh: () => s.refreshAll(),
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 118),
                    children: [ControlTab3(state: s)],
                  ),
                ),
              ],
            ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BatteryHeader extends StatelessWidget {
  final AppState state;
  final bool collapsed;
  const _BatteryHeader({required this.state, this.collapsed = false});
  @override
  Widget build(BuildContext context) {
    final d = state.detail;
    final pct = state.batteryLife >= 0 ? state.batteryLife : d.batteryLife;
    final color = pct < 0
        ? Colors.grey
        : (d.isCharging
              ? const Color(0xFF34C759)
              : (pct <= 20
                    ? const Color(0xFFEF4444)
                    : const Color(0xFFFFA726)));
    final reportMs = d.reportTimeMs;
    String reportStr = '';
    if (reportMs > 0) {
      final dt = DateTime.fromMillisecondsSinceEpoch(reportMs);
      reportStr =
          '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}:${dt.second.toString().padLeft(2, '0')}';
    }
    final refreshBtn = InkWell(
      onTap: state.loading ? null : () => state.refreshAll(),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (state.loading)
            const SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            Icon(
              Icons.refresh_rounded,
              size: 14,
              color: Colors.grey.shade600,
            ),
          const SizedBox(width: 3),
          Text(
            '刷新',
            style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
          ),
        ],
      ),
    );

    return AnimatedSize(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: collapsed
          ? Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
              child: Row(
                children: [
                  Icon(
                    d.isCharging
                        ? Icons.bolt_rounded
                        : Icons.battery_full_rounded,
                    color: color,
                    size: 20,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '剩余电量 ',
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey.shade800,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    pct >= 0 ? '$pct%' : '--%',
                    style: TextStyle(
                      fontSize: 16,
                      color: d.isCharging
                          ? const Color(0xFF2E7D32)
                          : const Color(0xFF111111),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (d.isCharging) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF34C759).withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        '充电中',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: Color(0xFF2E7D32),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                  const Spacer(),
                  refreshBtn,
                ],
              ),
            )
          : Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          reportStr.isNotEmpty
                              ? '上报时间 $reportStr'
                              : (state.lastUpdatedText != null
                                    ? '更新时间：${state.lastUpdatedText}'
                                    : '正在同步数据'),
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ),
                      refreshBtn,
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: 84,
                    height: 84,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox(
                          width: 78,
                          height: 78,
                          child: CircularProgressIndicator(
                            value: pct >= 0
                                ? (pct / 100.0).clamp(0.0, 1.0)
                                : 0.0,
                            strokeWidth: 7.5,
                            backgroundColor: Colors.white.withValues(
                              alpha: 0.7,
                            ),
                            valueColor: AlwaysStoppedAnimation<Color>(color),
                          ),
                        ),
                        Icon(
                          d.isCharging
                              ? Icons.bolt_rounded
                              : Icons.battery_full_rounded,
                          color: color,
                          size: 32,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 3),
                  RichText(
                    text: TextSpan(
                      children: [
                        const TextSpan(
                          text: '剩余电量 ',
                          style: TextStyle(
                            fontSize: 16,
                            color: Color(0xFF222222),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        TextSpan(
                          text: pct >= 0 ? '$pct%' : '--%',
                          style: TextStyle(
                            fontSize: 22,
                            color: d.isCharging
                                ? const Color(0xFF2E7D32)
                                : const Color(0xFF111111),
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '型号：${d.model.isEmpty ? "-" : d.model}  ｜  编号：${state.currentBatteryNo.isEmpty ? "-" : state.currentBatteryNo}',
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                  ),
                ],
              ),
            ),
    );
  }
}
