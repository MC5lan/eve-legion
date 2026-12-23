import 'package:eve_host/eve_host.dart';
import 'package:test/test.dart';

int _assetTotal(HostDataService data, String query) {
  final result = data.assets('w1', q: query);
  return (result['summary'] as Map<String, Object?>)['totalItems'] as int;
}

void main() {
  late HostDatabase database;
  late HostDataService data;

  setUp(() {
    database = HostDatabase.inMemory();
    data = HostDataService(database);
    final db = database.db;
    db.execute(
      'INSERT INTO corporations (corporation_id, name, ticker, ceo_id, created_at) '
      "VALUES (500, 'Test Corp', 'TEST', 1001, 0)",
    );
    db.execute(
      'INSERT INTO workspaces (id, corporation_id, name, created_at) '
      "VALUES ('w1', 500, 'Test Corp', 0)",
    );
    db.execute(
      'INSERT INTO universe_names (id, name, category, resolved_at) VALUES '
      "(34, 'Tritanium', 'inventory_type', 0),"
      "(587, 'Rifter', 'inventory_type', 0)",
    );
    db.execute(
      'INSERT INTO assets (workspace_id, item_id, type_id, location_id, location_flag, '
      "location_type, quantity, is_singleton, is_blueprint_copy, synced_at) VALUES "
      "('w1', 1, 34, 60003760, 'Hangar', 'station', 1000, 0, 0, 0),"
      "('w1', 2, 587, 60003760, 'Hangar', 'station', 1, 1, 0, 0)",
    );
    db.execute(
      'INSERT INTO wallet_transactions (workspace_id, division, transaction_id, date, '
      'type_id, quantity, unit_price, client_id, location_id, is_buy, journal_ref_id, '
      "synced_at) VALUES ('w1', 1, 77, 0, 34, 100, '5.00', 90000001, 60003760, 1, 0, 0)",
    );
  });

  tearDown(() => database.db.dispose());

  test('asset search accepts Chinese item names and groups', () {
    expect(_assetTotal(data, '三钛合金'), 1);
    expect(_assetTotal(data, '护卫舰'), 1);
    expect(_assetTotal(data, '不存在的物品'), 0);
    // Existing English search still works, including exact group/category
    // names through the bundled catalog.
    expect(_assetTotal(data, 'Tritanium'), 1);
    expect(_assetTotal(data, 'Frigate'), 1);
    expect(_assetTotal(data, 'Mineral'), 1);
  });

  test('market transaction search accepts Chinese item names', () {
    expect((data.walletTransactions('w1', q: '三钛合金')['total'] as int), 1);
    expect((data.walletTransactions('w1', q: '裂谷')['total'] as int), 0);
    expect((data.walletTransactions('w1', q: 'Rifter')['total'] as int), 0);
  });
}
