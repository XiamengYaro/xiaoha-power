import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/battery_models.dart';

class ApiException implements Exception {
  final int code;
  final String message;
  ApiException(this.code, this.message);
  bool get isAuthExpired => code == 103;
  @override
  String toString() => message;
}

class ApiClient {
  static const String _gateway = 'https://switchpowerapi.hellobike.com/api';
  static const String _version = '6.50.14';
  static const String amapKey = '6f5d688f376bd39e3f4196a595077098';
  final http.Client _client = http.Client();
  BatteryAuth auth;
  ApiClient(this.auth);
  void updateAuth(BatteryAuth next) {
    auth = next;
  }

  void dispose() => _client.close();
  Future<dynamic> postRaw(
    String action, [
    Map<String, dynamic> params = const {},
    Set<int> allowCodes = const {0},
  ]) async {
    final body = <String, dynamic>{
      'action': action,
      'systemCode': '62',
      'version': _version,
      'appVersion': '7.1.0',
      'token': auth.token,
      'ticket': auth.ticket,
      'chaosChangeBattery': true,
      'os': 'android',
      'appName': 'AppHelloPowerAliMP',
    };
    params.forEach((k, v) {
      body[k] = v ?? '';
    });
    http.Response resp;
    try {
      resp = await _client
          .post(
            Uri.parse('$_gateway?action=${Uri.encodeComponent(action)}'),
            headers: {
              'Content-Type': 'application/json; charset=utf-8',
              'Accept': 'application/json',
              'Origin': 'https://m.hellobike.com',
              'Referer': 'https://m.hellobike.com/AppHelloPowerSaaSH5/latest/index.html',
              'User-Agent': 'Mozilla/5.0 (Linux; Android 17) AppleWebKit/537.36 Mobile Safari/537.36 XiaoHaPower/1.0',
            },
            body: json.encode(body),
          )
          .timeout(const Duration(seconds: 15));
    } catch (e) {
      throw ApiException(-1, '网络连接失败：$e');
    }
    final raw = utf8.decode(resp.bodyBytes);
    dynamic decoded;
    try {
      decoded = json.decode(raw);
    } catch (e) {
      throw ApiException(
        resp.statusCode,
        '网关响应非 JSON：${raw.substring(0, raw.length > 80 ? 80 : raw.length)}',
      );
    }
    if (decoded is! Map) throw ApiException(-1, '网关响应格式异常');
    final map = Map<String, dynamic>.from(decoded);
    final code = map['code'] is int
        ? map['code'] as int
        : int.tryParse('${map['code']}') ?? -999;
    if (!allowCodes.contains(code)) {
      final msg = (map['msg'] ?? map['message'] ?? '业务错误 $code').toString();
      throw ApiException(code, msg);
    }
    return map;
  }

  Future<dynamic> postData(
    String action, [
    Map<String, dynamic> params = const {},
  ]) async {
    final map = await postRaw(action, params) as Map<String, dynamic>;
    return map['data'];
  }

  Future<List<Map<String, dynamic>>> getBatteryList() async {
    final data = await postData('switchpower.order.query.sell.batteryList', {
      'userId': auth.effectiveGuid,
    });
    if (data is List)
      return data.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    if (data is Map) {
      for (final key in [
        'list',
        'records',
        'batteryList',
        'rows',
        'batteries',
      ]) {
        final v = data[key];
        if (v is List)
          return v.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
    }
    return [];
  }

  Future<Map<String, dynamic>> getUserInfo() async {
    final data = await postData('switchpower.user.info');
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> getBatteryLife(
    String batteryNo, {
    int? btLevel,
    int chargeStatus = 0,
  }) async {
    final item = <String, dynamic>{
      'batteryNo': batteryNo,
      'chargeStatus': chargeStatus,
      'batteryLife': btLevel,
    };
    final data = await postData('switchpower.user.getBatteryLifeInfo', {
      'batteries': [item],
      if (auth.cityCode.isNotEmpty) 'cityCode': auth.cityCode,
      'sellType': 1,
      'waitBatteryLifeCmdResultFlag': true,
    });
    if (data is Map) {
      final list = data['bindBatteries'];
      if (list is List && list.isNotEmpty) {
        for (final e in list) {
          if (e is Map && e['batteryNo']?.toString() == batteryNo)
            return Map<String, dynamic>.from(e);
        }
        return Map<String, dynamic>.from(list.first as Map);
      }
    }
    return {};
  }

  Future<BatteryDetail> getDetail(
    String batteryNo, {
    int batteryLife = -1,
  }) async {
    final data = await postData('switchpower.sell.batteryInfo.detail', {
      'batteryNo': batteryNo,
      if (auth.cityCode.isNotEmpty) 'cityCode': auth.cityCode,
      'userId': auth.effectiveGuid,
    });
    return BatteryDetail.fromJson(
      data is Map ? Map<String, dynamic>.from(data) : {},
      batteryNo: batteryNo,
      batteryLife: batteryLife,
    );
  }

  Future<BatteryStatusInfo> getStatus(String batteryNo) async {
    final data = await postData('switchpower.sell.batteryInfo.status', {
      'batteryNo': batteryNo,
      'userId': auth.effectiveGuid,
    });
    return BatteryStatusInfo.fromJson(
      data is Map ? Map<String, dynamic>.from(data) : {},
    );
  }

  Future<List<ParamItem>> getParams(String batteryNo) async {
    final data = await postData('switchpower.sell.bms.param.config', {
      'batteryNo': batteryNo,
      'userId': auth.effectiveGuid,
    });
    final list = <ParamItem>[];
    if (data is Map && data['parameterList'] is List) {
      for (final e in (data['parameterList'] as List)) {
        if (e is Map)
          list.add(
            ParamItem(
              '${e['parameteryName'] ?? ''}',
              '${e['parameteryValue'] ?? ''}',
            ),
          );
      }
    }
    return list;
  }

  Future<Map<String, dynamic>> getMosStatus(
    String batteryNo, {
    bool afterOperate = false,
  }) async {
    final data = await postData('switchpower.sell.batteryInfo.mosStatus', {
      'batteryNo': batteryNo,
      'userId': auth.effectiveGuid,
      if (afterOperate) 'afterOperate': true,
    });
    return data is Map ? Map<String, dynamic>.from(data) : {};
  }

  Future<void> mosControl(String batteryNo, int operate) async {
    await postData('switchpower.sell.batteryInfo.mosControl', {
      'batteryNo': batteryNo,
      'operate': operate,
      'userId': auth.effectiveGuid,
    });
  }

  Future<Map<String, dynamic>> getMaxChargeCurrent(String batteryNo) async {
    final data = await postData(
      'switchpower.sell.batteryInfo.getMaxChargeCurrent',
      {'batteryNo': batteryNo, 'userId': auth.effectiveGuid},
    );
    return data is Map ? Map<String, dynamic>.from(data) : {};
  }

  Future<String> setMaxChargeCurrentAsync(String batteryNo, int current) async {
    final map = await postRaw(
      'switchpower.sell.batteryInfo.setMaxChargeCurrentAsync',
      {'batteryNo': batteryNo, 'current': current},
    ) as Map<String, dynamic>;
    final data = map['data'];
    final optId = data is Map ? (data['optId'] ?? '').toString() : '';
    if (optId.isEmpty) throw ApiException(-1, '充电限流指令下发失败');
    return optId;
  }

  Future<Map<String, dynamic>> checkMaxChargeCurrentReply(String optId) async {
    final data = await postData(
      'switchpower.sell.batteryInfo.checkMaxChargeCurrentReply',
      {'optId': optId},
    );
    return data is Map ? Map<String, dynamic>.from(data) : {};
  }

  Future<TrackResult> getTrackPoints({
    required String batteryNo,
    int lastMinute = 120,
    int scene = 1,
    bool supportBell = false,
  }) async {
    final map = await postRaw(
      'switchpower.track.uniform.getDeviceTrackPoints',
      {
        'deviceId': batteryNo,
        'scene': scene,
        'correctionType': '0',
        'lastMinute': lastMinute,
        'supportBell': supportBell,
        'userNewId': auth.effectiveGuid,
      },
      {0, 30101},
    ) as Map<String, dynamic>;
    final data = map['data'];
    if (data is! Map) return const TrackResult();
    final cityCode = (data['location'] is Map)
        ? '${data['location']['cityCode'] ?? ''}'
        : '';
    TrackPoint? loc;
    final l = data['location'];
    if (l is Map && l['lat'] != null && l['lng'] != null) {
      final lat = double.tryParse('${l['lat']}') ?? 0;
      final lng = double.tryParse('${l['lng']}') ?? 0;
      if (lat != 0 || lng != 0) {
        loc = TrackPoint(
          lat: lat,
          lng: lng,
          locateTime: l['locateTime'],
          address: (l['address'] ?? '').toString(),
        );
      }
    }
    final tracks = <TrackPoint>[];
    final t = data['tracks'];
    if (t is List) {
      for (final p in t) {
        if (p is Map && p['lat'] != null && p['lng'] != null) {
          final lat = double.tryParse('${p['lat']}') ?? 0;
          final lng = double.tryParse('${p['lng']}') ?? 0;
          if (lat != 0 || lng != 0)
            tracks.add(
              TrackPoint(lat: lat, lng: lng, locateTime: p['locateTime']),
            );
        }
      }
    }
    return TrackResult(location: loc, tracks: tracks, cityCode: cityCode);
  }

  Future<List<Map<String, dynamic>>> getTimeLimits({int scene = 1}) async {
    try {
      final data = await postData('switchpower.track.query.timeLimit', {
        'scene': scene,
        'userNewId': auth.effectiveGuid,
      });
      if (data is List && data.isNotEmpty)
        return data.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {}
    return const [
      {'name': '2小时', 'code': 120},
      {'name': '4小时', 'code': 240},
      {'name': '8小时', 'code': 480},
    ];
  }

  Future<String> ringBell(String batteryNo) async {
    final map = await postRaw('switchpower.sell.batteryInfo.bell', {
      'batteryNo': batteryNo,
    }) as Map<String, dynamic>;
    final data = map['data'];
    final reqId = data is Map ? (data['reqId'] ?? '').toString() : '';
    if (reqId.isEmpty) throw ApiException(-1, '未获取到响铃任务ID');
    return reqId;
  }

  Future<int> pollBellResult(String batteryNo, String reqId) async {
    final data = await postData('switchpower.sell.batteryInfo.bell.resut', {
      'batteryNo': batteryNo,
      'reqId': reqId,
    });
    if (data is Map) return int.tryParse('${data['bellResult']}') ?? -1;
    return -1;
  }

  Future<Map<String, dynamic>> getValuation(
    String batteryNo, {
    String cityCode = '',
    String grayFlag = '',
    String? addressId,
  }) async {
    final data = await postData('switchpower.sell.batteryInfo.valuation', {
      'batteryNo': batteryNo,
      if (cityCode.isNotEmpty) 'cityCode': cityCode,
      if (grayFlag.isNotEmpty) 'grayFlag': grayFlag,
      if (addressId != null) 'addressId': addressId,
    });
    return data is Map ? Map<String, dynamic>.from(data) : {'raw': data};
  }

  Future<Map<String, dynamic>> getReportDetail(String reportNo) async {
    final data = await postData('switchpower.user.report.detail', {
      'reportNo': reportNo,
    });
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  Future<List<Map<String, dynamic>>> getRecycleHistory() async {
    try {
      final data = await postData('switch.battery.queryHistoryTicektList', {
        'userNewId': auth.effectiveGuid,
      });
      if (data is List)
        return data.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {}
    return [];
  }

  Future<Map<String, dynamic>?> queryLatestTicket(String batteryNo) async {
    try {
      final data = await postData('switch.battery.queryLatestTicekt', {
        'batteryNo': batteryNo,
        'userNewId': auth.effectiveGuid,
      });
      if (data is Map) return Map<String, dynamic>.from(data);
    } catch (_) {}
    return null;
  }

  Future<bool> canRecycle(String batteryNo, {String cityCode = ''}) async {
    try {
      final data = await postData('switch.battery.canRecycle', {
        'batteryNo': batteryNo,
        'cityCode': cityCode,
      });
      if (data is Map) return data['result'] == true;
    } catch (_) {}
    return false;
  }

  Future<List<Map<String, dynamic>>> getHistoryReports(String batteryNo) async {
    final data = await postData('switchpower.user.query.report.list', {
      'batteryNo': batteryNo,
      'userNewId': auth.effectiveGuid,
    });
    if (data is List)
      return data.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    if (data is Map) {
      for (final k in ['list', 'records', 'rows', 'content']) {
        if (data[k] is List)
          return (data[k] as List)
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
      }
    }
    return [];
  }

  Future<String> generateReport(String batteryNo) async {
    final data = await postData('switchpower.user.generate.report', {
      'batteryNo': batteryNo,
      'userNewId': auth.effectiveGuid,
    });
    if (data is Map && data['reportNo'] != null)
      return data['reportNo'].toString();
    throw ApiException(-1, '报告生成失败');
  }

  Future<String> regeoAddress(double lng, double lat) async {
    try {
      final uri = Uri.parse(
        'https://restapi.amap.com/v3/geocode/regeo?key=$amapKey&location=$lng,$lat&extensions=base',
      );
      final resp = await _client.get(uri).timeout(const Duration(seconds: 8));
      final j = json.decode(utf8.decode(resp.bodyBytes));
      if (j is Map && j['status'] == '1')
        return (j['regeocode']?['formatted_address'] ?? '').toString();
    } catch (_) {}
    return '';
  }

  Future<Map<String, dynamic>?> regeoFull(double lng, double lat) async {
    try {
      final uri = Uri.parse(
        'https://restapi.amap.com/v3/geocode/regeo?key=$amapKey&location=$lng,$lat&extensions=base',
      );
      final resp = await _client.get(uri).timeout(const Duration(seconds: 8));
      final j = json.decode(utf8.decode(resp.bodyBytes));
      if (j is Map && j['status'] == '1')
        return Map<String, dynamic>.from(j['regeocode'] as Map);
    } catch (_) {}
    return null;
  }

  Future<bool> checkTokenValid(String token) async {
    try {
      final uri = Uri.parse(
        'https://api.hellobike.com/api?action=user.auth.checkToken',
      );
      final resp = await _client
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: json.encode({
              'action': 'user.auth.checkToken',
              'token': token,
              'oldToken': token,
              'systemCode': '63',
            }),
          )
          .timeout(const Duration(seconds: 10));
      final j = json.decode(utf8.decode(resp.bodyBytes));
      return j is Map && j['code'] == 0 && j['data'] == true;
    } catch (_) {
      return true;
    }
  }
}
