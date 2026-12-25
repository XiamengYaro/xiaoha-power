import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'state/app_state.dart';
import 'ui/home_shell.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarIconBrightness: Brightness.dark,
      systemNavigationBarContrastEnforced: false,
    ),
  );
  runApp(const XiaoHaApp());
}

class XiaoHaApp extends StatefulWidget {
  const XiaoHaApp({super.key});
  @override
  State<XiaoHaApp> createState() => _XiaoHaAppState();
}

class _XiaoHaAppState extends State<XiaoHaApp> with WidgetsBindingObserver {
  late final AppState state = AppState();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    state.init();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycleState) {
    if (lifecycleState == AppLifecycleState.resumed && state.loggedIn) {
      state.refreshBatteryLight();
      state.refreshCapabilities();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: '小哈锂电',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1677FF),
          primary: const Color(0xFF1677FF),
        ),
        scaffoldBackgroundColor: const Color(0xFFF4F7FB),
        fontFamilyFallback: const [
          'PingFang SC',
          'Noto Sans CJK SC',
          'sans-serif',
        ],
        cardTheme: CardThemeData(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarIconBrightness: Brightness.dark,
          systemNavigationBarContrastEnforced: false,
        ),
        child: child ?? const SizedBox(),
      ),
      home: AnimatedBuilder(
        animation: state,
        builder: (context, _) => HomeShell(state: state),
      ),
    );
  }
}
