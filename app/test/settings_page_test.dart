import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xiaoha_power/state/app_state.dart';
import 'package:xiaoha_power/ui/pages/settings_page.dart';

void main() {
  const nativeChannel = MethodChannel('com.xiaoha.power/native');

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(nativeChannel, (call) async {
          if (call.method == 'getCapabilityStatus') {
            return <String, dynamic>{};
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(nativeChannel, null);
  });

  Future<AppState> pumpSettingsPage(WidgetTester tester) async {
    final state = AppState();
    addTearDown(state.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => SettingsPage(state: state),
                    ),
                  );
                },
                child: const Text('打开设置'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开设置'));
    await tester.pumpAndSettle();
    return state;
  }

  testWidgets('SettingsPage switches and sliders update AppState and UI', (
    tester,
  ) async {
    final state = await pumpSettingsPage(tester);

    // 1. Toggle 低性能模式（关闭液态玻璃）
    final lowPerfFinder = find.widgetWithText(
      SwitchListTile,
      '低性能模式（关闭液态玻璃）',
    );
    expect(lowPerfFinder, findsOneWidget);
    expect(tester.widget<SwitchListTile>(lowPerfFinder).value, isFalse);

    await tester.tap(lowPerfFinder);
    await tester.pumpAndSettle();

    expect(state.lowPerformanceMode, isTrue);
    expect(tester.widget<SwitchListTile>(lowPerfFinder).value, isTrue);

    // 2. Scroll to and toggle 低电量提醒 off and back on
    final scrollable = find.byType(Scrollable).first;
    final lowAlertFinder = find.widgetWithText(SwitchListTile, '低电量提醒');
    await tester.scrollUntilVisible(
      lowAlertFinder,
      200,
      scrollable: scrollable,
    );
    await tester.pumpAndSettle();

    expect(state.lowAlertEnabled, isTrue);
    expect(find.textContaining('低电量阈值'), findsOneWidget);

    await tester.tap(lowAlertFinder);
    await tester.pumpAndSettle();

    expect(state.lowAlertEnabled, isFalse);
    expect(find.textContaining('低电量阈值'), findsNothing);

    await tester.tap(lowAlertFinder);
    await tester.pumpAndSettle();

    expect(state.lowAlertEnabled, isTrue);
    expect(find.textContaining('低电量阈值'), findsOneWidget);

    // 3. Drag 平时刷新间隔 slider
    final normalIntervalTile = find.widgetWithText(
      ListTile,
      '平时刷新间隔：${state.islandNormalMinutes} 分钟',
    );
    await tester.ensureVisible(normalIntervalTile);
    await tester.pumpAndSettle();

    final initialMinutes = state.islandNormalMinutes;
    final normalSlider = find.descendant(
      of: normalIntervalTile,
      matching: find.byType(Slider),
    );
    expect(normalSlider, findsOneWidget);

    await tester.drag(normalSlider, const Offset(150, 0));
    await tester.pumpAndSettle();

    expect(state.islandNormalMinutes, isNot(initialMinutes));
    expect(
      find.text('平时刷新间隔：${state.islandNormalMinutes} 分钟'),
      findsOneWidget,
    );
  });
}
