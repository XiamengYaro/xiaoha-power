import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/battery_models.dart';
import 'api_client.dart';
import 'native_bridge.dart';

class AuthService {
  static const _storageKey = 'xiaoha_auth_v1';
  final ApiClient api;
  BatteryAuth auth = const BatteryAuth(token: '');
  AuthService(this.api);
  Future<BatteryAuth?> loadSaved() async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString(_storageKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final j = json.decode(raw) as Map<String, dynamic>;
        auth = BatteryAuth.fromJson(j);
        if (auth.token.isNotEmpty) {
          api.updateAuth(auth);
          await _syncNative();
          return auth;
        }
      } catch (_) {}
    }
    return null;
  }

  Future<void> saveAuth(BatteryAuth next) async {
    auth = next;
    api.updateAuth(next);
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_storageKey, json.encode(next.toJson()));
    await _syncNative();
  }

  Future<void> clearAuth() async {
    auth = const BatteryAuth(token: '');
    api.updateAuth(auth);
    final sp = await SharedPreferences.getInstance();
    await sp.remove(_storageKey);
    await NativeBridge().syncToken(
      token: '',
      ticket: '',
      guid: '',
      userNewId: '',
      mobile: '',
    );
  }

  Future<void> setCityCode(String cityCode) async {
    if (cityCode.isEmpty) return;
    auth = auth.copyWith(cityCode: cityCode);
    api.updateAuth(auth);
    await _syncNative();
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_storageKey, json.encode(auth.toJson()));
  }

  Future<void> _syncNative() async {
    await NativeBridge().syncToken(
      token: auth.token,
      ticket: auth.ticket,
      guid: auth.effectiveGuid,
      userNewId: auth.effectiveUserNewId,
      mobile: auth.mobile,
    );
    if (auth.cityCode.isNotEmpty) {
      await NativeBridge().setCityCode(auth.cityCode);
    }
  }

  static BatteryAuth? parseCredentialBlob(String raw) {
    raw = raw.trim();
    if (raw.isEmpty) return null;
    if (raw.contains('h5_auth_userInfo_pro=')) {
      final idx =
          raw.indexOf('h5_auth_userInfo_pro=') + 'h5_auth_userInfo_pro='.length;
      var val = raw.substring(idx);
      final semi = val.indexOf(';');
      if (semi >= 0) val = val.substring(0, semi);
      try {
        val = Uri.decodeComponent(val);
        final j = json.decode(val);
        if (j is Map) return _fromMap(Map<String, dynamic>.from(j));
      } catch (_) {}
    }
    try {
      final j = json.decode(raw);
      if (j is Map) {
        if (j['data'] is Map)
          return _fromMap(Map<String, dynamic>.from(j['data'] as Map));
        return _fromMap(Map<String, dynamic>.from(j));
      }
    } catch (_) {}
    final map = <String, dynamic>{};
    for (final part in raw.split(RegExp(r'[&;]'))) {
      final eq = part.indexOf('=');
      if (eq > 0) {
        final k = part.substring(0, eq).trim();
        var v = part.substring(eq + 1).trim();
        try {
          v = Uri.decodeComponent(v);
        } catch (_) {}
        map[k] = v;
      }
    }
    if (map.containsKey('token')) return _fromMap(map);
    return null;
  }

  static BatteryAuth? _fromMap(Map<String, dynamic> j) {
    final token = (j['token'] ?? '').toString();
    if (token.isEmpty) return null;
    return BatteryAuth(
      token: token,
      ticket: (j['ticket'] ?? '').toString(),
      guid: (j['guid'] ?? j['userGuid'] ?? j['userNewId'] ?? '').toString(),
      userNewId: (j['userNewId'] ?? j['guid'] ?? '').toString(),
      mobile: (j['mobile'] ?? '').toString(),
    );
  }

  static String buildAuthJs(BatteryAuth auth) {
    final cookieObj = json.encode({
      'token': auth.token,
      'ticket': auth.ticket,
      'guid': auth.effectiveGuid,
      'userNewId': auth.effectiveUserNewId,
      'mobile': auth.mobile,
    });
    final lsLoginInfo = json.encode({
      'val': {
        'token': auth.token,
        'ticket': auth.ticket,
        'guid': auth.effectiveGuid,
        'userNewId': auth.effectiveUserNewId,
        'mobile': auth.mobile,
      },
    });
    final lsUserInfo = json.encode({
      'val': {
        'userGuid': auth.effectiveGuid,
        'mobile': auth.mobile,
        'nickName': '',
        'headPortrait': '',
      },
    });
    final lsLocation = json.encode({
      'val': {
        'longitude': 118.35,
        'latitude': 35.05,
        'adCode': '371300',
        'cityCode': auth.cityCode.isEmpty ? '0539' : auth.cityCode,
        'formattedAdress': '',
      },
    });
    return '''
(function() {
  try {
    var obj = $cookieObj;
    document.cookie = "h5_auth_userInfo_pro=" + encodeURIComponent(JSON.stringify(obj)) + "; path=/; domain=.hellobike.com";
    localStorage.setItem("login-info_power_pile_mp_pro", '$lsLoginInfo');
    localStorage.setItem("user-info_power_pile_mp_pro", '$lsUserInfo');
    if (!localStorage.getItem("location_power_pile_mp_pro")) {
      localStorage.setItem("location_power_pile_mp_pro", '$lsLocation');
    }
    window.__XIAOHA_AUTH__ = obj;
    return "ok";
  } catch (e) { return String(e); }
})();
''';
  }

  static Uri appendAuthQuery(Uri uri, BatteryAuth auth) {
    final params = Map<String, String>.from(uri.queryParameters);
    params['token'] = auth.token;
    if (auth.ticket.isNotEmpty) params['ticket'] = auth.ticket;
    params['guid'] = auth.effectiveGuid;
    params['userNewId'] = auth.effectiveUserNewId;
    if (auth.mobile.isNotEmpty) params['mobile'] = auth.mobile;
    return uri.replace(queryParameters: params);
  }
}
