class BatteryAuth {
  final String token;
  final String ticket;
  final String guid;
  final String userNewId;
  final String mobile;
  final String cityCode;

  const BatteryAuth({
    required this.token,
    this.ticket = '',
    this.guid = '',
    this.userNewId = '',
    this.mobile = '',
    this.cityCode = '',
  });

  String get effectiveGuid => guid.isNotEmpty ? guid : userNewId;
  String get effectiveUserNewId => userNewId.isNotEmpty ? userNewId : guid;

  Map<String, dynamic> toJson() => {
    'token': token,
    'ticket': ticket,
    'guid': guid,
    'userNewId': userNewId,
    'mobile': mobile,
    'cityCode': cityCode,
  };

  factory BatteryAuth.fromJson(Map<String, dynamic> j) => BatteryAuth(
    token: (j['token'] ?? '').toString(),
    ticket: (j['ticket'] ?? '').toString(),
    guid: (j['guid'] ?? j['userGuid'] ?? '').toString(),
    userNewId: (j['userNewId'] ?? j['guid'] ?? '').toString(),
    mobile: (j['mobile'] ?? '').toString(),
    cityCode: (j['cityCode'] ?? '').toString(),
  );

  BatteryAuth copyWith({
    String? token,
    String? ticket,
    String? guid,
    String? userNewId,
    String? mobile,
    String? cityCode,
  }) => BatteryAuth(
    token: token ?? this.token,
    ticket: ticket ?? this.ticket,
    guid: guid ?? this.guid,
    userNewId: userNewId ?? this.userNewId,
    mobile: mobile ?? this.mobile,
    cityCode: cityCode ?? this.cityCode,
  );
}

String _s(dynamic v, [String def = '']) => v == null ? def : v.toString();
int _i(dynamic v, [int def = -1]) {
  if (v == null) return def;
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v.toString()) ?? def;
}

double _d(dynamic v, [double def = 0]) {
  if (v == null) return def;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString()) ?? def;
}

class BatteryDetail {
  final String batteryNo;
  final String model;
  final int chargeStatus;
  final String chargingPower;
  final String chargeTime;
  final String soh;
  final String sohText;
  final String remainCapacity;
  final String chargeCount;
  final int activeStatus;
  final bool hasMaxChargeCurrent;
  final bool showValuation;
  final bool showBatteryReport;
  final bool supportBell;
  final List<String> failureMessages;
  final int reportTimeMs;
  final int batteryLife;
  final String rawReportTime;
  final String endurance;
  final String energyConsumption;
  final String totalMileages;
  final int volt;
  final int ah;

  const BatteryDetail({
    required this.batteryNo,
    this.model = '',
    this.chargeStatus = 0,
    this.chargingPower = '',
    this.chargeTime = '',
    this.soh = '',
    this.sohText = '',
    this.remainCapacity = '',
    this.chargeCount = '',
    this.activeStatus = -1,
    this.hasMaxChargeCurrent = false,
    this.showValuation = true,
    this.showBatteryReport = true,
    this.supportBell = false,
    this.failureMessages = const [],
    this.reportTimeMs = 0,
    this.batteryLife = -1,
    this.rawReportTime = '',
    this.endurance = '',
    this.energyConsumption = '',
    this.totalMileages = '',
    this.volt = 0,
    this.ah = 0,
  });

  bool get isCharging => chargeStatus == 1 || chargeStatus == 4;
  bool get isAwake => activeStatus == 1;

  String get chargeStatusLabel {
    switch (chargeStatus) {
      case 1:
        return '充电中';
      case 4:
        return '充电中';
      case 0:
        return '未充电';
      default:
        return chargeStatus < 0 ? '状态未知' : '状态 $chargeStatus';
    }
  }

  String get activeStatusLabel {
    if (activeStatus == 1) return '已唤醒';
    if (activeStatus == 0) return '休眠中';
    return '';
  }

  factory BatteryDetail.fromJson(
    Map<String, dynamic> j, {
    String batteryNo = '',
    int batteryLife = -1,
  }) {
    final fmRaw = j['failureMessage'];
    final fm = <String>[];
    if (fmRaw is List) {
      for (final e in fmRaw) {
        if (e == null) continue;
        if (e is String) {
          if (e.trim().isNotEmpty) fm.add(e);
        } else if (e is Map) {
          final txt =
              (e['message'] ?? e['msg'] ?? e['title'] ?? e['name'] ?? e['desc'])
                  .toString();
          if (txt != 'null' && txt.trim().isNotEmpty) fm.add(txt);
        } else {
          fm.add(e.toString());
        }
      }
    } else if (fmRaw is String && fmRaw.trim().isNotEmpty) {
      fm.add(fmRaw.trim());
    }
    int rtMs = 0;
    final rt = j['reportTime'];
    if (rt is num) {
      rtMs = rt.toInt();
      if (rtMs > 0 && rtMs < 10000000000) rtMs *= 1000;
    } else if (rt is String) {
      rtMs = int.tryParse(rt) ?? 0;
      if (rtMs > 0 && rtMs < 10000000000) rtMs *= 1000;
    }
    final parsedLife = int.tryParse(_s(j['batteryLife'])) ?? batteryLife;
    return BatteryDetail(
      batteryNo: _s(j['batteryNo'], batteryNo),
      model: _s(j['batteryTypeInfo']),
      chargeStatus: _i(j['chargeStatus'], 0),
      chargingPower: _s(j['chargingPower']),
      chargeTime: _s(j['chargeTime']),
      soh: _s(j['soh']),
      sohText: _s(j['sohText']),
      remainCapacity: _s(j['remainCapacity']),
      chargeCount: _s(j['chargeCount']),
      activeStatus: _i(j['activeStatus'], -1),
      hasMaxChargeCurrent: j['hasMaxChargeCurrent'] == true,
      showValuation: j['showValuation'] != false,
      showBatteryReport: j['showBatteryReport'] != false,
      supportBell: j['supportBell'] == true,
      failureMessages: fm,
      reportTimeMs: rtMs,
      batteryLife: parsedLife >= 0 ? parsedLife : batteryLife,
      rawReportTime: _s(j['rawReportTime']),
      endurance: _s(j['endurance']),
      energyConsumption: _s(j['energyConsumption']),
      totalMileages: _s(j['totalMileages']),
      volt: _i(j['volt'], 0),
      ah: _i(j['ah'], 0),
    );
  }

  Map<String, dynamic> toSnapshotJson(String updatedAtText) => {
    'batteryNo': batteryNo,
    'model': model,
    'chargeStatus': chargeStatus,
    'chargingPower': chargingPower,
    'chargeTime': chargeTime,
    'soh': soh,
    'remainCapacity': remainCapacity,
    'chargeCount': chargeCount,
    'activeStatus': activeStatus,
    'supportBell': supportBell,
    'showValuation': showValuation,
    'showBatteryReport': showBatteryReport,
    'hasMaxChargeCurrent': hasMaxChargeCurrent,
    'failureMessage': failureMessages,
    'batteryLife': batteryLife,
    'reportTimeMs': reportTimeMs,
    'rawReportTime': rawReportTime,
    'updatedAtText': updatedAtText,
    'updatedAtMs': DateTime.now().millisecondsSinceEpoch,
  };

  factory BatteryDetail.fromSnapshot(Map<String, dynamic> j) => BatteryDetail(
    batteryNo: _s(j['batteryNo']),
    model: _s(j['model']),
    chargeStatus: _i(j['chargeStatus'], 0),
    chargingPower: _s(j['chargingPower']),
    chargeTime: _s(j['chargeTime']),
    soh: _s(j['soh']),
    sohText: _s(j['sohText']),
    remainCapacity: _s(j['remainCapacity']),
    chargeCount: _s(j['chargeCount']),
    activeStatus: _i(j['activeStatus'], -1),
    hasMaxChargeCurrent: j['hasMaxChargeCurrent'] == true,
    showValuation: j['showValuation'] != false,
    showBatteryReport: j['showBatteryReport'] != false,
    supportBell: j['supportBell'] == true,
    failureMessages: (j['failureMessage'] as List? ?? const [])
        .map((e) => e.toString())
        .toList(),
    reportTimeMs: _i(j['reportTimeMs'], 0),
    batteryLife: _i(j['batteryLife'], -1),
    rawReportTime: _s(j['rawReportTime']),
    endurance: _s(j['endurance']),
    energyConsumption: _s(j['energyConsumption']),
    totalMileages: _s(j['totalMileages']),
    volt: _i(j['volt'], 0),
    ah: _i(j['ah'], 0),
  );
}

class BatteryStatusInfo {
  final double voltage;
  final double current;
  final double mosTemp;
  final double envTemp;
  final double t1;
  final double t2;
  final List<double> cellVoltages;
  final int minCellNo;
  final int maxCellNo;
  final dynamic balanceInfo;
  final String cellMaxVoltageText;
  final String cellMinVoltageText;
  final List<double> extraTemps;

  const BatteryStatusInfo({
    this.voltage = 0,
    this.current = 0,
    this.mosTemp = 0,
    this.envTemp = 0,
    this.t1 = 0,
    this.t2 = 0,
    this.cellVoltages = const [],
    this.minCellNo = 0,
    this.maxCellNo = 0,
    this.balanceInfo,
    this.cellMaxVoltageText = '',
    this.cellMinVoltageText = '',
    this.extraTemps = const [],
  });

  factory BatteryStatusInfo.fromJson(Map<String, dynamic> j) {
    final cells = <double>[];
    final list = j['cellVoltageList'];
    if (list is List) {
      for (final e in list) {
        cells.add(_d(e));
      }
    }
    double pickNum(List<String> keys) {
      for (final k in keys) {
        if (j.containsKey(k) && j[k] != null) {
          final v = j[k];
          if (v is num) return v.toDouble();
          final s = v.toString().replaceAll(RegExp(r'[^0-9.\-]'), '');
          final parsed = double.tryParse(s);
          if (parsed != null) return parsed;
        }
      }
      return 0;
    }

    final minV = cells.isEmpty ? 0.0 : cells.reduce((a, b) => a < b ? a : b);
    final maxV = cells.isEmpty ? 0.0 : cells.reduce((a, b) => a > b ? a : b);
    int minNo = _i(j['minCellVoltageNo'], 0);
    int maxNo = _i(j['maxCellVoltageNo'], 0);
    if (minNo == 0 && cells.isNotEmpty) minNo = cells.indexOf(minV) + 1;
    if (maxNo == 0 && cells.isNotEmpty) maxNo = cells.indexOf(maxV) + 1;

    return BatteryStatusInfo(
      voltage: pickNum(['voltage', 'totalVoltage']),
      current: pickNum(['current', 'totalCurrent']),
      mosTemp: pickNum(['mosTemperature', 'mosTemp']),
      envTemp: pickNum(['envTemperature', 'envTemp']),
      t1: pickNum(['batteryTemperatureOne', 't1', 'temp1']),
      t2: pickNum(['batteryTemperatureTwo', 't2', 'temp2']),
      cellVoltages: cells,
      minCellNo: minNo,
      maxCellNo: maxNo,
      balanceInfo: j['balance'] ?? j['isBalance'] ?? j['balanceStatus'],
      cellMaxVoltageText: (j['cellMaxVoltage'] ?? '').toString().replaceAll(
        '/V',
        '',
      ),
      cellMinVoltageText: (j['cellMinVoltage'] ?? '').toString().replaceAll(
        '/V',
        '',
      ),
      extraTemps: [
        if (j['batteryTemperatureThree'] != null)
          _d(j['batteryTemperatureThree']),
        if (j['batteryTemperatureFour'] != null)
          _d(j['batteryTemperatureFour']),
      ],
    );
  }
}

class ParamItem {
  final String name;
  final String value;
  const ParamItem(this.name, this.value);
}

class TrackPoint {
  final double lat;
  final double lng;
  final dynamic locateTime;
  final String address;

  const TrackPoint({
    required this.lat,
    required this.lng,
    this.locateTime,
    this.address = '',
  });

  String get timeText {
    if (locateTime == null) return '';
    if (locateTime is String && (locateTime as String).contains('-'))
      return locateTime as String;
    final n = int.tryParse(locateTime.toString()) ?? 0;
    if (n <= 0) return locateTime.toString();
    final ms = n < 10000000000 ? n * 1000 : n;
    final dt = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}:${dt.second.toString().padLeft(2, '0')}';
  }
}

class TrackResult {
  final TrackPoint? location;
  final List<TrackPoint> tracks;

  final String cityCode;
  const TrackResult({
    this.location,
    this.tracks = const [],
    this.cityCode = '',
  });
}
