import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/battery_models.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../services/native_bridge.dart';

class AppState extends ChangeNotifier {
  final ApiClient api = ApiClient(const BatteryAuth(token: ''));
  late final AuthService authService = AuthService(api);
  final NativeBridge native = NativeBridge();

  bool initializing = true;
  bool loggedIn = false;
  bool loading = false;
  String? errorMessage;
  String? lastUpdatedText;
  String? lastAddress;

  List<Map<String, dynamic>> batteryList = [];
  String currentBatteryNo = '';
  int batteryLife = -1;
  int btBatteryLife = -1;
  String btMessage = '';
  BatteryDetail detail = const BatteryDetail(batteryNo: '');
  BatteryStatusInfo statusInfo = const BatteryStatusInfo();
  List<ParamItem> paramList = [];

  bool loadingStatus = false;
  bool loadingParams = false;
  String? statusError;
  String? paramsError;

  TrackResult trackResult = const TrackResult();
  List<Map<String, dynamic>> timeLimits = const [
    {'name': '4小时', 'code': 240},
    {'name': '2小时', 'code': 120},
    {'name': '8小时', 'code': 480},
  ];
  int selectedMinutes = 240;
  bool loadingTrack = false;
  int _trackRequestSeq = 0;

  Map<String, dynamic> capabilities = {};
  bool islandEnabled = false;
  int islandNormalMinutes = 5;
  int islandChargeMinutes = 2;
  bool lowAlertEnabled = true;
  int lowThreshold = 20;
  bool lowPerformanceMode = false;

  Timer? _timer;
  StreamSubscription<Map<String, dynamic>>? _nativeSub;
  String cityCode = '';
  bool cityResolved = false;

  Future<void> init() async {
    native.init();
    final sp = await SharedPreferences.getInstance();
    final cap = await native.getCapabilityStatus();
    islandEnabled = (cap['islandEnabled'] is bool)
        ? cap['islandEnabled'] as bool
        : (sp.getBool('island_enabled') ?? false);
    islandNormalMinutes = await native.getNativeConfigInt(
      'island_normal_minutes',
      5,
    );
    islandChargeMinutes = await native.getNativeConfigInt(
      'island_charge_minutes',
      2,
    );
    lowAlertEnabled = sp.getBool('low_battery_alert_enabled') ?? true;
    lowThreshold = sp.getInt('low_battery_threshold') ?? 20;
    lowPerformanceMode = sp.getBool('low_performance_mode') ?? false;
    currentBatteryNo = sp.getString('battery_no') ?? '';
    cityCode = sp.getString('city_code') ?? '';
    if (cityCode.length == 4 && cityCode.endsWith('00')) {
      cityCode = '';
    }
    lastAddress = sp.getString('last_address') ?? '';

    _nativeSub = native.events.listen((m) {
      final decoded = m['decoded'];
      if (decoded is Map) {
        _applyNativeSnapshot(Map<String, dynamic>.from(decoded));
      }
      if (m['authExpired'] == true) {
        loggedIn = false;
        notifyListeners();
      }
    });

    final cached = sp.getString('last_battery_snapshot');
    if (cached != null && cached.isNotEmpty) {
      try {
        _applyNativeSnapshot(
          Map<String, dynamic>.from(json.decode(cached) as Map),
          persist: false,
        );
      } catch (_) {}
    }

    final saved = await authService.loadSaved();
    if (cityCode.isNotEmpty) await authService.setCityCode(cityCode);
    await refreshCapabilities();

    if (saved != null) loggedIn = true;
    initializing = false;
    notifyListeners();

    // Load fresh data in background without blocking first paint
    if (saved != null) {
      refreshAll(initial: true)
          .then((_) {
            if (loggedIn) loadTrack();
          })
          .catchError((e) {
            if (e is ApiException && e.isAuthExpired) {
              loggedIn = false;
              notifyListeners();
            }
          });
    }
    _restartForegroundTimer();
    if (islandEnabled && loggedIn) {
      await native.setIslandEnabled(true);
      await native.startService();
      native.updateIslandNow(_islandPayload());
    }
  }

  void _restartForegroundTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(minutes: 2), (_) {
      if (loggedIn && currentBatteryNo.isNotEmpty) {
        refreshBatteryLight();
      }
    });
  }

  Future<void> refreshCapabilities() async {
    try {
      capabilities = await native.getCapabilityStatus();
      notifyListeners();
    } catch (_) {}
  }

  void _applyNativeSnapshot(Map<String, dynamic> j, {bool persist = true}) {
    final nativeDetail = BatteryDetail.fromSnapshot(j);
    final nonEmptyStr = (String a, String b) => a.isNotEmpty ? a : b;
    final nonNegInt = (int a, int b) => a >= 0 ? a : b;
    detail = BatteryDetail(
      batteryNo: nonEmptyStr(nativeDetail.batteryNo, detail.batteryNo),
      model: nonEmptyStr(nativeDetail.model, detail.model),
      chargeStatus: j.containsKey('chargeStatus')
          ? nativeDetail.chargeStatus
          : detail.chargeStatus,
      chargingPower: nonEmptyStr(
        nativeDetail.chargingPower,
        detail.chargingPower,
      ),
      chargeTime: nonEmptyStr(nativeDetail.chargeTime, detail.chargeTime),
      soh: nonEmptyStr(nativeDetail.soh, detail.soh),
      sohText: nonEmptyStr(nativeDetail.sohText, detail.sohText),
      remainCapacity: nonEmptyStr(
        nativeDetail.remainCapacity,
        detail.remainCapacity,
      ),
      chargeCount: nonEmptyStr(nativeDetail.chargeCount, detail.chargeCount),
      activeStatus: j.containsKey('activeStatus')
          ? nativeDetail.activeStatus
          : detail.activeStatus,
      hasMaxChargeCurrent:
          j['hasMaxChargeCurrent'] == true || detail.hasMaxChargeCurrent,
      showValuation: j.containsKey('showValuation')
          ? nativeDetail.showValuation
          : detail.showValuation,
      showBatteryReport: j.containsKey('showBatteryReport')
          ? nativeDetail.showBatteryReport
          : detail.showBatteryReport,
      supportBell: j['supportBell'] == true || detail.supportBell,
      failureMessages: j.containsKey('failureMessage')
          ? nativeDetail.failureMessages
          : detail.failureMessages,
      reportTimeMs: nonNegInt(nativeDetail.reportTimeMs, detail.reportTimeMs),
      batteryLife: nonNegInt(nativeDetail.batteryLife, batteryLife),
      rawReportTime: nonEmptyStr(
        nativeDetail.rawReportTime,
        detail.rawReportTime,
      ),
      endurance: nonEmptyStr(nativeDetail.endurance, detail.endurance),
      energyConsumption: nonEmptyStr(
        nativeDetail.energyConsumption,
        detail.energyConsumption,
      ),
      totalMileages: nonEmptyStr(
        nativeDetail.totalMileages,
        detail.totalMileages,
      ),
      volt: nativeDetail.volt > 0 ? nativeDetail.volt : detail.volt,
      ah: nativeDetail.ah > 0 ? nativeDetail.ah : detail.ah,
    );
    batteryLife = detail.batteryLife;
    lastUpdatedText = (j['updatedAtText'] ?? lastUpdatedText ?? '').toString();
    final err = (j['lastError'] ?? '').toString();
    errorMessage = err.isEmpty ? null : err;
    if (persist) {
      SharedPreferences.getInstance().then(
        (sp) => sp.setString('last_battery_snapshot', json.encode(j)),
      );
    }
    notifyListeners();
  }

  Future<void> onCredentialsObtained(BatteryAuth newAuth) async {
    await authService.saveAuth(newAuth);
    try {
      final info = await api.getUserInfo();
      final ug = (info['userGuid'] ?? info['guid'] ?? info['userNewId'] ?? '')
          .toString();
      final un = (info['userNewId'] ?? ug).toString();
      final mob = (info['mobile'] ?? newAuth.mobile).toString();
      if (ug.isNotEmpty) {
        await authService.saveAuth(
          newAuth.copyWith(
            guid: ug,
            userNewId: un.isNotEmpty ? un : ug,
            mobile: mob,
          ),
        );
      }
    } catch (e) {
      if (kDebugMode) debugPrint('getUserInfo after login failed: $e');
    }
    loggedIn = true;
    await refreshAll(initial: true);
    errorMessage = null;
    notifyListeners();
    if (islandEnabled) {
      await native.setIslandEnabled(true);
      await native.startService();
      await pushToIsland();
    }
    _restartForegroundTimer();
  }

  Future<void> refreshAll({
    bool initial = false,
    bool withBluetooth = false,
  }) async {
    if (loading && !initial) return;
    loading = true;
    if (initial) errorMessage = null;
    notifyListeners();
    try {
      int? btLevel;
      if (withBluetooth && currentBatteryNo.isNotEmpty) {
        btMessage = '正在搜索附近电池蓝牙...';
        notifyListeners();
        final res = await native.scanBtLevel(currentBatteryNo);
        btLevel = res['level'] as int?;
        btBatteryLife = btLevel ?? -1;
        btMessage = (res['message'] ?? '').toString();
      }

      if (!cityResolved && cityCode.isEmpty) {
        await _resolveCityCodeByIp();
      }

      if (currentBatteryNo.isEmpty || batteryList.isEmpty) {
        final list = await api.getBatteryList();
        batteryList = list;
        if (currentBatteryNo.isEmpty && list.isNotEmpty) {
          currentBatteryNo = _extractBatteryNo(list.first);
          final sp = await SharedPreferences.getInstance();
          await sp.setString('battery_no', currentBatteryNo);
        }
      }

      if (currentBatteryNo.isEmpty) {
        errorMessage = '未查询到已购买电池，可在设置中手动输入电池编号';
      } else {
        int life = btLevel ?? batteryLife;
        final results = await Future.wait([
          api
              .getBatteryLife(
                currentBatteryNo,
                btLevel: btLevel,
                chargeStatus: detail.chargeStatus,
              )
              .catchError((_) => <String, dynamic>{}),
          api.getDetail(currentBatteryNo, batteryLife: life),
        ]);
        final lifeMap = results[0] as Map<String, dynamic>;
        final detailObj = results[1] as BatteryDetail;
        final lifeVal = lifeMap['batteryLife'];
        if (btLevel != null) {
          batteryLife = btLevel;
        } else if (lifeVal != null && lifeVal.toString().isNotEmpty) {
          batteryLife =
              int.tryParse(lifeVal.toString()) ?? detailObj.batteryLife;
        }
        final cs = lifeMap['chargeStatus'];
        detail = BatteryDetail(
          batteryNo: detailObj.batteryNo.isEmpty
              ? currentBatteryNo
              : detailObj.batteryNo,
          model: detailObj.model,
          chargeStatus: cs != null
              ? (int.tryParse(cs.toString()) ?? detailObj.chargeStatus)
              : detailObj.chargeStatus,
          chargingPower: detailObj.chargingPower,
          chargeTime: detailObj.chargeTime,
          soh: detailObj.soh,
          sohText: detailObj.sohText,
          remainCapacity: detailObj.remainCapacity,
          chargeCount: detailObj.chargeCount,
          activeStatus: detailObj.activeStatus,
          hasMaxChargeCurrent: detailObj.hasMaxChargeCurrent,
          showValuation: detailObj.showValuation,
          showBatteryReport: detailObj.showBatteryReport,
          supportBell: detailObj.supportBell,
          failureMessages: detailObj.failureMessages,
          reportTimeMs: detailObj.reportTimeMs,
          batteryLife: batteryLife,
          rawReportTime:
              lifeMap['reportTime']?.toString() ?? detailObj.rawReportTime,
          endurance: detailObj.endurance,
          energyConsumption: detailObj.energyConsumption,
          totalMileages: detailObj.totalMileages,
          volt: detailObj.volt,
          ah: detailObj.ah,
        );
        lastUpdatedText = _timeNow();
        await _persistSnapshot();
        await pushToIsland();
        if (trackResult.location == null || cityCode.isEmpty) {
          loadTrack();
        }
      }
      errorMessage = null;
    } on ApiException catch (e) {
      if (e.isAuthExpired) {
        loggedIn = false;
        notifyListeners();
      } else {
        errorMessage = e.message;
      }
    } catch (e) {
      errorMessage = '刷新异常：$e';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> refreshBatteryLight() async {
    if (currentBatteryNo.isEmpty || loading) return;
    try {
      final lifeMap = await api.getBatteryLife(
        currentBatteryNo,
        chargeStatus: detail.chargeStatus,
      );
      final lifeVal = lifeMap['batteryLife'];
      if (lifeVal != null && lifeVal.toString().isNotEmpty) {
        batteryLife = int.tryParse(lifeVal.toString()) ?? batteryLife;
      }
      final cs = lifeMap['chargeStatus'];
      if (cs != null)
        detail = _copyDetailWithStatus(
          int.tryParse(cs.toString()) ?? detail.chargeStatus,
        );
      lastUpdatedText = _timeNow();
      await _persistSnapshot();
      await pushToIsland();
      notifyListeners();
    } catch (_) {}
  }

  BatteryDetail _copyDetailWithStatus(int cs) => BatteryDetail(
    batteryNo: detail.batteryNo,
    model: detail.model,
    chargeStatus: cs,
    chargingPower: detail.chargingPower,
    chargeTime: detail.chargeTime,
    soh: detail.soh,
    sohText: detail.sohText,
    remainCapacity: detail.remainCapacity,
    chargeCount: detail.chargeCount,
    activeStatus: detail.activeStatus,
    hasMaxChargeCurrent: detail.hasMaxChargeCurrent,
    showValuation: detail.showValuation,
    showBatteryReport: detail.showBatteryReport,
    supportBell: detail.supportBell,
    failureMessages: detail.failureMessages,
    reportTimeMs: detail.reportTimeMs,
    batteryLife: batteryLife,
    rawReportTime: detail.rawReportTime,
    endurance: detail.endurance,
    energyConsumption: detail.energyConsumption,
    totalMileages: detail.totalMileages,
    volt: detail.volt,
    ah: detail.ah,
  );

  Future<void> loadStatus() async {
    if (currentBatteryNo.isEmpty || loadingStatus) return;
    loadingStatus = true;
    statusError = null;
    notifyListeners();
    try {
      statusInfo = await api.getStatus(currentBatteryNo);
    } on ApiException catch (e) {
      statusError = e.message;
    } catch (e) {
      statusError = '获取状态失败：$e';
    } finally {
      loadingStatus = false;
      notifyListeners();
    }
  }

  Future<void> loadParams() async {
    if (currentBatteryNo.isEmpty || loadingParams) return;
    loadingParams = true;
    paramsError = null;
    notifyListeners();
    try {
      paramList = await api.getParams(currentBatteryNo);
    } on ApiException catch (e) {
      paramsError = e.message;
    } catch (e) {
      paramsError = '获取参数失败：$e';
    } finally {
      loadingParams = false;
      notifyListeners();
    }
  }

  Future<void> loadTrack({int? minutes}) async {
    if (currentBatteryNo.isEmpty) return;
    if (minutes != null) selectedMinutes = minutes;
    final reqId = ++_trackRequestSeq;
    final requestedMinutes = selectedMinutes;
    loadingTrack = true;
    notifyListeners();
    try {
      timeLimits = await api.getTimeLimits(scene: 1);
      final res = await api.getTrackPoints(
        batteryNo: currentBatteryNo,
        lastMinute: requestedMinutes,
        scene: 1,
        supportBell: detail.supportBell,
      );
      if (reqId != _trackRequestSeq) return;
      trackResult = res;
      if (cityCode.isEmpty && res.cityCode.isNotEmpty) {
        cityCode = res.cityCode;
        await authService.setCityCode(cityCode);
        final sp = await SharedPreferences.getInstance();
        await sp.setString('city_code', cityCode);
      }
      final loc = res.location;
      if (loc != null && loc.address.isNotEmpty) {
        lastAddress = loc.address;
        final sp = await SharedPreferences.getInstance();
        await sp.setString('last_address', loc.address);
      }
      if (cityCode.isEmpty) _maybeResolveCityFromTrack();
    } catch (e) {
      if (kDebugMode) debugPrint('loadTrack error: $e');
    } finally {
      loadingTrack = false;
      notifyListeners();
    }
  }

  Future<void> _maybeResolveCityFromTrack() async {
    if (cityCode.isNotEmpty) return;
    try {
      final loc =
          trackResult.location ??
          (await api.getTrackPoints(
            batteryNo: currentBatteryNo,
            lastMinute: 120,
            scene: 1,
            supportBell: detail.supportBell,
          )).location;
      if (loc != null) {
        if (trackResult.cityCode.isNotEmpty && cityCode.isEmpty) {
          cityCode = trackResult.cityCode;
          await authService.setCityCode(cityCode);
        }
        trackResult = TrackResult(
          location: loc,
          tracks: trackResult.tracks.isEmpty ? [loc] : trackResult.tracks,
          cityCode: trackResult.cityCode,
        );
        if (cityCode.isEmpty) {
          final full = await api.regeoFull(loc.lng, loc.lat);
          final comp = full?['addressComponent'];
          if (comp is Map) {
            final cc = (comp['citycode'] ?? '').toString();
            if (cc.isNotEmpty) {
              cityCode = cc;
              await authService.setCityCode(cc);
              final sp = await SharedPreferences.getInstance();
              await sp.setString('city_code', cc);
            }
          }
        }
        if (loc.address.isNotEmpty) {
          lastAddress = loc.address;
          final sp = await SharedPreferences.getInstance();
          await sp.setString('last_address', loc.address);
        }
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> _resolveCityCodeByIp() async {
    try {
      final uri = Uri.parse(
        'https://restapi.amap.com/v3/ip?key=${ApiClient.amapKey}',
      );
      final httpClient = HttpClient();
      final req = await httpClient.getUrl(uri);
      final resp = await req.close().timeout(const Duration(seconds: 6));
      final str = await resp.transform(utf8.decoder).join();
      httpClient.close();
      final j = json.decode(str);
      if (j is Map && j['status'] == '1') {
        final adcode = (j['adcode'] ?? '').toString();
        if (adcode.length >= 6) {
          cityCode = adcode.substring(0, 4);
          cityResolved = true;
          await authService.setCityCode(cityCode);
          final sp = await SharedPreferences.getInstance();
          await sp.setString('city_code', cityCode);
        }
      }
    } catch (_) {}
  }

  String _extractBatteryNo(Map<String, dynamic> item) {
    for (final k in [
      'batteryNo',
      'batteryCode',
      'deviceNo',
      'batterySn',
      'sn',
    ]) {
      final v = item[k];
      if (v != null && v.toString().isNotEmpty) return v.toString();
    }
    return '';
  }

  Future<void> _persistSnapshot() async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(
      'last_battery_snapshot',
      json.encode(detail.toSnapshotJson(lastUpdatedText ?? '')),
    );
  }

  Map<String, dynamic> _islandPayload() => {
    'batteryNo': detail.batteryNo.isEmpty ? currentBatteryNo : detail.batteryNo,
    'batteryLife': batteryLife,
    'chargeStatus': detail.chargeStatus,
    'model': detail.model,
    'soh': detail.soh,
    'remainCapacity': detail.remainCapacity,
    'chargingPower': detail.chargingPower,
    'chargeTime': detail.chargeTime,
    'activeStatus': detail.activeStatus,
    'chargeCount': detail.chargeCount,
    'supportBell': detail.supportBell,
    'address': trackResult.location?.address ?? lastAddress ?? '',
    'updatedAtText': lastUpdatedText ?? _timeNow(),
  };

  Future<void> pushToIsland() async {
    if (!islandEnabled) return;
    await native.updateIslandNow(_islandPayload());
  }

  Future<void> setIslandEnabled(bool value) async {
    islandEnabled = value;
    notifyListeners();
    final sp = await SharedPreferences.getInstance();
    await sp.setBool('island_enabled', value);
    await native.saveNativeConfig({
      'island_normal_minutes': islandNormalMinutes,
      'island_charge_minutes': islandChargeMinutes,
      'low_battery_alert_enabled': lowAlertEnabled,
      'low_battery_threshold': lowThreshold,
    });
    await native.setIslandEnabled(value);
    if (!value) {
      await native.stopService();
    } else {
      await refreshCapabilities();
      await pushToIsland();
      await native.startService();
    }
  }

  Future<void> updateIslandIntervals({int? normalMin, int? chargeMin}) async {
    final updateNormal = normalMin != null && normalMin != islandNormalMinutes;
    final updateCharge = chargeMin != null && chargeMin != islandChargeMinutes;
    if (!updateNormal && !updateCharge) return;

    final config = <String, dynamic>{};
    if (updateNormal) {
      islandNormalMinutes = normalMin;
      config['island_normal_minutes'] = normalMin;
    }
    if (updateCharge) {
      islandChargeMinutes = chargeMin;
      config['island_charge_minutes'] = chargeMin;
    }
    notifyListeners();

    final sp = await SharedPreferences.getInstance();
    if (updateNormal) {
      await sp.setInt('island_normal_minutes', normalMin);
    }
    if (updateCharge) {
      await sp.setInt('island_charge_minutes', chargeMin);
    }
    try {
      await native.saveNativeConfig(config);
    } catch (_) {}
  }

  Future<void> setLowAlert(bool enabled, {int? threshold}) async {
    lowAlertEnabled = enabled;
    if (threshold != null) lowThreshold = threshold;
    notifyListeners();
    final sp = await SharedPreferences.getInstance();
    await sp.setBool('low_battery_alert_enabled', enabled);
    await sp.setInt('low_battery_threshold', lowThreshold);
    try {
      await native.saveNativeConfig({
        'low_battery_alert_enabled': enabled,
        'low_battery_threshold': lowThreshold,
      });
    } catch (_) {}
  }

  Future<void> setLowPerformanceMode(bool enabled) async {
    if (lowPerformanceMode == enabled) return;
    lowPerformanceMode = enabled;
    notifyListeners();
    final sp = await SharedPreferences.getInstance();
    await sp.setBool('low_performance_mode', enabled);
  }

  Future<void> manualSetBatteryNo(String no) async {
    currentBatteryNo = no.trim();
    final sp = await SharedPreferences.getInstance();
    await sp.setString('battery_no', currentBatteryNo);
    await refreshAll(initial: true);
  }

  Future<void> logout() async {
    await setIslandEnabled(false);
    await authService.clearAuth();
    loggedIn = false;
    batteryList = [];
    trackResult = const TrackResult();
    detail = BatteryDetail(batteryNo: currentBatteryNo);
    notifyListeners();
  }

  String _timeNow() {
    final now = DateTime.now();
    return '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _timer?.cancel();
    _nativeSub?.cancel();
    api.dispose();
    super.dispose();
  }
}
