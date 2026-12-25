import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';

class NativeBridge {
  static final NativeBridge _instance = NativeBridge._();
  factory NativeBridge() => _instance;
  NativeBridge._();
  static const _method = MethodChannel('com.xiaoha.power/native');
  static const _events = EventChannel('com.xiaoha.power/events');
  final _controller = StreamController<Map<String, dynamic>>.broadcast();
  StreamSubscription? _sub;
  Stream<Map<String, dynamic>> get events => _controller.stream;
  void init() {
    _sub ??= _events.receiveBroadcastStream().listen((event) {
      if (event is Map) {
        final m = Map<String, dynamic>.from(event);
        if (m['snapshot'] is String) {
          try {
            m['decoded'] = json.decode(m['snapshot'] as String);
          } catch (_) {}
        }
        _controller.add(m);
      }
    }, onError: (e) {});
  }

  Future<Map<String, dynamic>> getCapabilityStatus() async {
    final res = await _method.invokeMethod<Map>('getCapabilityStatus');
    return res == null ? <String, dynamic>{} : Map<String, dynamic>.from(res);
  }

  Future<void> requestNotificationPermission() =>
      _method.invokeMethod('requestNotificationPermission');
  Future<void> openNotificationSettings() =>
      _method.invokeMethod('openNotificationSettings');
  Future<void> openPromotedSettings() =>
      _method.invokeMethod('openPromotedSettings');
  Future<void> openAutoStartSettings() =>
      _method.invokeMethod('openAutoStartSettings');
  Future<void> requestIgnoreBatteryOptimizations() =>
      _method.invokeMethod('requestIgnoreBatteryOptimizations');
  Future<void> setIslandEnabled(bool enabled) =>
      _method.invokeMethod('setIslandEnabled', {'enabled': enabled});
  Future<void> updateIslandNow(Map<String, dynamic> data) =>
      _method.invokeMethod('updateIslandNow', data);
  Future<void> syncToken({
    required String token,
    required String ticket,
    required String guid,
    required String userNewId,
    required String mobile,
  }) => _method.invokeMethod('syncTokenToNative', {
    'token': token,
    'ticket': ticket,
    'guid': guid,
    'userNewId': userNewId,
    'mobile': mobile,
  });
  Future<void> setCityCode(String cityCode) =>
      _method.invokeMethod('setCityCode', {'cityCode': cityCode});
  Future<void> saveNativeConfig(Map<String, dynamic> config) =>
      _method.invokeMethod('saveNativeConfig', config);
  Future<int> getNativeConfigInt(String key, int def) async {
    return (await _method.invokeMethod<int>('getNativeConfigInt', {
          'key': key,
          'default': def,
        })) ??
        def;
  }

  Future<String> getNativeSnapshot() async {
    return (await _method.invokeMethod<String>('getNativeSnapshot')) ?? '';
  }

  Future<String> getWebViewCookies() async {
    return (await _method.invokeMethod<String>('getWebViewCookies')) ?? '';
  }

  Future<void> startService() => _method.invokeMethod('startService');
  Future<void> stopService() => _method.invokeMethod('stopService');
  Future<bool> requestBtPermissions() async {
    return (await _method.invokeMethod<bool>('requestBtPermissions')) ?? false;
  }

  Future<Map<String, dynamic>> scanBtLevel(String batteryNo) async {
    final res = await _method.invokeMethod<Map>('scanBtLevel', {
      'batteryNo': batteryNo,
    });
    return res == null
        ? {'level': null, 'message': '无返回'}
        : Map<String, dynamic>.from(res);
  }
}
