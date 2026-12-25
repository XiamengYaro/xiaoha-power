import 'package:flutter_test/flutter_test.dart';
import 'package:xiaoha_power/models/battery_models.dart';
import 'package:xiaoha_power/services/auth_service.dart';

void main() {
  test('BatteryDetail parses real API response fields', () {
    final j = {
      'batteryNo': '8912002747',
      'batteryType': 'T72G',
      'hasMaxChargeCurrent': true,
      'batteryTypeInfo': 'T72G/72V40AH',
      'batteryLife': 45,
      'reportTime': '1798205055993',
      'activeStatus': 1,
      'volt': 72,
      'ah': 40,
      'chargeStatus': 0,
      'endurance': '46km',
      'energyConsumption': '28wh/km',
      'soh': 100,
      'sohText': '健康',
      'remainCapacity': '18.00Ah',
      'failureMessage': [],
      'chargeCount': '126次',
      'totalMileages': '12701km',
      'showBatteryReport': true,
      'supportBell': true,
      'showValuation': true,
    };
    final d = BatteryDetail.fromJson(j);
    expect(d.batteryNo, '8912002747');
    expect(d.model, 'T72G/72V40AH');
    expect(d.batteryLife, 45);
    expect(d.reportTimeMs, 1798205055993);
    expect(d.endurance, '46km');
    expect(d.totalMileages, '12701km');
    expect(d.soh, '100');
    expect(d.sohText, '健康');
    expect(d.isAwake, isTrue);
    expect(d.isCharging, isFalse);
  });
  test('BatteryStatusInfo parses voltage/temp and cell list', () {
    final j = {
      'voltage': '78.77',
      'current': '0.0',
      'envTemperature': '5',
      'mosTemperature': '7',
      'batteryTemperatureOne': '3',
      'batteryTemperatureTwo': '3',
      'batteryTemperatureThree': '3',
      'batteryTemperatureFour': '4',
      'cellVoltageList': [3.28, 3.281, 3.286],
      'maxCellVoltageNo': 3,
      'minCellVoltageNo': 1,
    };
    final s = BatteryStatusInfo.fromJson(j);
    expect(s.voltage, closeTo(78.77, 0.001));
    expect(s.current, 0.0);
    expect(s.cellVoltages.length, 3);
    expect(s.minCellNo, 1);
    expect(s.maxCellNo, 3);
    expect(s.extraTemps, [3.0, 4.0]);
  });
  test('AuthService.parseCredentialBlob extracts cookie auth correctly', () {
    final raw =
        'foo=1; h5_auth_userInfo_pro=%7B%22token%22%3A%22abc123%22%2C%22ticket%22%3A%22tkt%22%2C%22guid%22%3A%22g123%22%2C%22userNewId%22%3A%22456%22%7D; bar=2';
    final auth = AuthService.parseCredentialBlob(raw);
    expect(auth, isNotNull);
    expect(auth!.token, 'abc123');
    expect(auth.ticket, 'tkt');
    expect(auth.guid, 'g123');
    expect(auth.userNewId, '456');
  });
  test('TrackPoint formats epoch millis locateTime', () {
    final p = TrackPoint(lat: 35.064, lng: 118.358, locateTime: 1798205058954);
    expect(p.timeText.length, greaterThanOrEqualTo(19));
    expect(p.timeText, contains('-'));
  });
}
