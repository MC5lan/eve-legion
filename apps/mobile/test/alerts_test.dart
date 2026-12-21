import 'package:eve_client/eve_client.dart';
import 'package:eve_legion_app/core/utils/alerts.dart';
import 'package:test/test.dart';

void main() {
  test('fuel alerts use fuel text and structure identity', () {
    final alert = HostAlert(
      id: 'structure_fuel:9001',
      kind: 'structure_fuel',
      severity: 'critical',
      module: 'structures',
      entityId: '9001',
      entityName: 'Test Citadel',
      typeName: 'Fortizar',
      systemName: 'Jita',
      fuelExpires: DateTime.now().toUtc().add(const Duration(hours: 2)),
    );
    expect(alertTitle(alert), '建筑燃料告急');
    expect(alertMessage(alert), contains('Test Citadel'));
    expect(alertMessage(alert), contains('Fortizar · Jita'));
    expect(alertMessage(alert), contains('耗尽'));
    expect(alertTimestampLabel(alert), startsWith('燃料到期 '));
  });

  test('sync failures and missing authorizations have readable labels', () {
    const sync = HostAlert(
      id: 'sync_error:assets',
      kind: 'sync_error',
      severity: 'warning',
      module: 'assets',
      resource: 'assets',
      message: 'The selected EVE authorization lacks the game role',
    );
    expect(alertTitle(sync), '数据同步失败：资产');
    expect(
      alertMessage(sync),
      'The selected EVE authorization lacks the game role',
    );

    const auth = HostAlert(
      id: 'authorization_missing',
      kind: 'authorization_missing',
      severity: 'warning',
    );
    expect(alertTitle(auth), '尚未授权军团数据');
    expect(alertMessage(auth), contains('管理员需要授权'));
    expect(alertTimestampLabel(auth), isNull);
  });
}
