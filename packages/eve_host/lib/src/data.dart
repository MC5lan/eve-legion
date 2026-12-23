import 'dart:convert';

import 'database.dart';
import 'localized_catalog.dart';
import 'util.dart';

/// Type ids whose localized (Chinese/English) names, groups or categories match
/// [query]. English-only queries keep using the cached names in SQL; CJK
/// queries use the bundled catalog so players can search with Chinese names.
List<int> localizedTypeIdsForSearch(String query) {
  final catalog = LocalizedCatalog.instance;
  if (containsCjk(query)) return catalog.matchTypeIds(query);
  return catalog.matchGroupCategoryIds(query);
}

/// Read models for the host API. Permission checks stay in the API layer so
/// these methods are deterministic and easy to test.
class HostDataService {
  const HostDataService(this.database);

  final HostDatabase database;

  List<Map<String, Object?>> members(String workspaceId) {
    final rows = database.db.select(
      '''
      SELECT character_id, name, is_active, first_seen_at, last_seen_at
      FROM members WHERE workspace_id = ?
      ORDER BY is_active DESC, name IS NULL, name COLLATE NOCASE ASC, character_id ASC
      ''',
      [workspaceId],
    );
    return [
      for (final row in rows)
        {
          'characterId': (row['character_id'] as int).toString(),
          'name': row['name'],
          'isActive': (row['is_active'] as int) == 1,
          'firstSeenAt': _iso(row['first_seen_at'] as int),
          'lastSeenAt': _iso(row['last_seen_at'] as int),
        },
    ];
  }

  List<Map<String, Object?>> memberEvents(
    String workspaceId, {
    int limit = 100,
  }) {
    final safeLimit = limit.clamp(1, 500);
    final rows = database.db.select(
      '''
      SELECT e.id, e.character_id, e.event_type, e.detected_at, e.metadata_json, m.name
      FROM member_events e
      LEFT JOIN members m
        ON m.workspace_id = e.workspace_id AND m.character_id = e.character_id
      WHERE e.workspace_id = ?
      ORDER BY e.detected_at DESC, e.id DESC
      LIMIT ?
      ''',
      [workspaceId, safeLimit],
    );
    return [
      for (final row in rows)
        {
          'id': row['id'],
          'characterId': (row['character_id'] as int).toString(),
          'name': row['name'],
          'eventType': row['event_type'],
          'detectedAt': _iso(row['detected_at'] as int),
          'metadata': _jsonObject(row['metadata_json']),
        },
    ];
  }

  List<Map<String, Object?>> memberRoles(String workspaceId) {
    final rows = database.db.select(
      '''
      SELECT mr.character_id, mr.roles_json, mr.grantable_roles_json,
             mr.synced_at, m.name, m.is_active
      FROM member_roles mr
      LEFT JOIN members m
        ON m.workspace_id = mr.workspace_id
       AND m.character_id = mr.character_id
      WHERE mr.workspace_id = ?
      ORDER BY m.is_active DESC, m.name IS NULL,
               m.name COLLATE NOCASE ASC, mr.character_id ASC
      ''',
      [workspaceId],
    );
    return [
      for (final row in rows)
        {
          'characterId': (row['character_id'] as int).toString(),
          'name': row['name'],
          'isActive': (row['is_active'] as int? ?? 0) == 1,
          'roles': _stringList(row['roles_json']),
          'grantableRoles': _stringList(row['grantable_roles_json']),
          'syncedAt': _iso(row['synced_at'] as int),
        },
    ];
  }

  List<Map<String, Object?>> titles(String workspaceId) {
    final rows = database.db.select(
      '''
      SELECT title_id, name, roles_json, grantable_roles_json, synced_at
      FROM corporation_titles
      WHERE workspace_id = ?
      ORDER BY name COLLATE NOCASE ASC, title_id ASC
      ''',
      [workspaceId],
    );
    return [
      for (final row in rows)
        {
          'titleId': (row['title_id'] as int).toString(),
          'name': row['name'],
          'roles': _stringList(row['roles_json']),
          'grantableRoles': _stringList(row['grantable_roles_json']),
          'syncedAt': _iso(row['synced_at'] as int),
        },
    ];
  }

  List<Map<String, Object?>> memberTitles(String workspaceId) {
    final rows = database.db.select(
      '''
      SELECT mt.character_id, mt.titles_json, mt.synced_at,
             m.name, m.is_active
      FROM member_titles mt
      LEFT JOIN members m
        ON m.workspace_id = mt.workspace_id
       AND m.character_id = mt.character_id
      WHERE mt.workspace_id = ?
      ORDER BY m.is_active DESC, m.name IS NULL,
               m.name COLLATE NOCASE ASC, mt.character_id ASC
      ''',
      [workspaceId],
    );
    return [
      for (final row in rows)
        {
          'characterId': (row['character_id'] as int).toString(),
          'name': row['name'],
          'isActive': (row['is_active'] as int? ?? 0) == 1,
          'titleIds': [for (final id in _intList(row['titles_json'])) '$id'],
          'syncedAt': _iso(row['synced_at'] as int),
        },
    ];
  }

  List<Map<String, Object?>> divisions(String workspaceId) {
    final rows = database.db.select(
      '''
      SELECT kind, division, name, synced_at
      FROM corporation_divisions
      WHERE workspace_id = ?
      ORDER BY kind ASC, division ASC
      ''',
      [workspaceId],
    );
    return [
      for (final row in rows)
        {
          'kind': row['kind'],
          'division': row['division'],
          'name': row['name'],
          'syncedAt': _iso(row['synced_at'] as int),
        },
    ];
  }

  Map<String, Object?> assets(
    String workspaceId, {
    int limit = 50,
    int offset = 0,
    String? q,
    int? locationId,
  }) {
    final safeLimit = limit.clamp(1, 200);
    final safeOffset = offset < 0 ? 0 : offset;
    final query = q?.trim() ?? '';
    final where = StringBuffer('a.workspace_id = ?');
    final params = <Object?>[workspaceId];
    if (locationId != null) {
      where.write(' AND a.location_id = ?');
      params.add(locationId);
    }
    if (query.isNotEmpty) {
      final pattern = _likePattern(query);
      final localizedIds = localizedTypeIdsForSearch(query);
      final localizedClause = localizedIds.isEmpty
          ? ''
          : ' OR a.type_id IN (${List.filled(localizedIds.length, '?').join(',')})';
      where.write('''
        AND (
          tn.name LIKE ? ESCAPE '\\' COLLATE NOCASE
          OR ln.name LIKE ? ESCAPE '\\' COLLATE NOCASE
          OR s.name LIKE ? ESCAPE '\\' COLLATE NOCASE
          OR ptn.name LIKE ? ESCAPE '\\' COLLATE NOCASE
          OR sn.name LIKE ? ESCAPE '\\' COLLATE NOCASE
          OR CAST(a.type_id AS TEXT) LIKE ? ESCAPE '\\'
          OR CAST(a.item_id AS TEXT) LIKE ? ESCAPE '\\'
          OR CAST(a.location_id AS TEXT) LIKE ? ESCAPE '\\'
          $localizedClause
        )
      ''');
      params.addAll(List<Object?>.filled(8, pattern));
      params.addAll(localizedIds);
    }
    const from = '''
      FROM assets a
      LEFT JOIN price_quotes pq ON pq.type_id = a.type_id
      LEFT JOIN universe_names tn ON tn.id = a.type_id
      LEFT JOIN universe_names ln ON ln.id = a.location_id
      LEFT JOIN structures s
        ON s.workspace_id = a.workspace_id
       AND s.structure_id = a.location_id
      LEFT JOIN assets pa
        ON pa.workspace_id = a.workspace_id
       AND pa.item_id = a.location_id
      LEFT JOIN universe_names ptn ON ptn.id = pa.type_id
      LEFT JOIN universe_stations us ON us.station_id = a.location_id
      LEFT JOIN universe_names sn
        ON sn.id = COALESCE(
          s.system_id,
          us.solar_system_id,
          CASE WHEN ln.category = 'solar_system' THEN a.location_id END
        )
    ''';
    final summary = database.db.select('''
      SELECT COUNT(*) AS total,
             COUNT(DISTINCT a.type_id) AS distinct_types,
             COUNT(DISTINCT a.location_id) AS distinct_locations,
             COALESCE(SUM(
               CASE WHEN pq.sell_min IS NOT NULL THEN 1 ELSE 0 END
             ), 0) AS valued_items,
             COALESCE(SUM(
               CASE WHEN pq.sell_min IS NULL THEN 1 ELSE 0 END
             ), 0) AS unvalued_items,
             COALESCE(SUM(
               CASE WHEN pq.sell_min IS NOT NULL
                 THEN a.quantity * pq.sell_min
                 ELSE 0
               END
             ), 0.0) AS estimated_value,
             MAX(pq.fetched_at) AS prices_fetched_at
      $from
      WHERE $where
      ''', params).first;
    final rows = database.db.select(
      '''
      SELECT a.item_id, a.type_id, a.location_id, a.location_flag,
             a.location_type, a.quantity, a.is_singleton,
             a.is_blueprint_copy, a.synced_at,
             pq.sell_min AS unit_value,
             tn.name AS type_name, tn.category AS type_category,
             COALESCE(ln.name, s.name, ptn.name) AS location_name,
             CASE
               WHEN s.structure_id IS NOT NULL THEN 'structure'
               ELSE COALESCE(
                 ln.category,
                 CASE WHEN pa.item_id IS NOT NULL THEN 'item' END
               )
             END AS location_category,
             COALESCE(
               s.system_id,
               us.solar_system_id,
               CASE WHEN ln.category = 'solar_system' THEN a.location_id END
             ) AS system_id,
             sn.name AS system_name,
             COALESCE(s.type_id, us.type_id, pa.type_id) AS location_type_id
      $from
      WHERE $where
      ORDER BY a.type_id ASC, a.item_id ASC
      LIMIT ? OFFSET ?
      ''',
      [...params, safeLimit, safeOffset],
    );
    return {
      'summary': {
        'totalItems': summary['total'],
        'distinctTypes': summary['distinct_types'],
        'distinctLocations': summary['distinct_locations'],
        'valuedItems': summary['valued_items'],
        'unvaluedItems': summary['unvalued_items'],
        'estimatedValue':
            (summary['estimated_value'] as num?)?.toDouble() ?? 0.0,
        'pricesFetchedAt': summary['prices_fetched_at'] == null
            ? null
            : _iso(summary['prices_fetched_at'] as int),
        'priceSource': 'fuzzwork_jita',
        'priceMethod': 'jita_sell_min',
      },
      'limit': safeLimit,
      'offset': safeOffset,
      'items': [
        for (final row in rows)
          {
            'itemId': (row['item_id'] as int).toString(),
            'typeId': (row['type_id'] as int).toString(),
            'locationId': (row['location_id'] as int).toString(),
            'locationFlag': row['location_flag'],
            'locationType': row['location_type'],
            'quantity': row['quantity'],
            'isSingleton': (row['is_singleton'] as int) == 1,
            'isBlueprintCopy': row['is_blueprint_copy'] == null
                ? null
                : (row['is_blueprint_copy'] as int) == 1,
            'typeName': row['type_name'],
            'typeCategory': row['type_category'],
            'locationName': row['location_name'],
            'locationCategory': row['location_category'],
            'locationTypeId': row['location_type_id'] == null
                ? null
                : (row['location_type_id'] as int).toString(),
            'systemId': row['system_id'] == null
                ? null
                : (row['system_id'] as int).toString(),
            'systemName': row['system_name'],
            'unitValue': (row['unit_value'] as num?)?.toDouble(),
            'estimatedValue': row['unit_value'] == null
                ? null
                : (row['unit_value'] as num).toDouble() *
                      (row['quantity'] as int),
            'syncedAt': _iso(row['synced_at'] as int),
          },
      ],
    };
  }

  /// Assets aggregated by solar system and then by holding location so the
  /// client can present systems -> structures / offices / containers without
  /// downloading every asset row.
  List<Map<String, Object?>> assetGroups(String workspaceId) {
    final rows = database.db.select(
      '''
      SELECT
             COALESCE(
               s.system_id,
               us.solar_system_id,
               CASE WHEN ln.category = 'solar_system' THEN a.location_id END
             ) AS system_id,
             sn.name AS system_name,
             a.location_id AS location_id,
             COALESCE(ln.name, s.name, ptn.name) AS location_name,
             CASE
               WHEN s.structure_id IS NOT NULL THEN 'structure'
               ELSE COALESCE(
                 ln.category,
                 CASE WHEN pa.item_id IS NOT NULL THEN 'item' END
               )
             END AS location_category,
             COALESCE(s.type_id, us.type_id, pa.type_id) AS location_type_id,
             COUNT(*) AS item_count,
             COUNT(DISTINCT a.type_id) AS type_count,
             COALESCE(SUM(a.quantity), 0) AS quantity,
             COALESCE(SUM(
               CASE WHEN pq.sell_min IS NOT NULL
                 THEN a.quantity * pq.sell_min
                 ELSE 0
               END
             ), 0.0) AS estimated_value,
             COALESCE(SUM(
               CASE WHEN pq.sell_min IS NULL THEN 1 ELSE 0 END
             ), 0) AS unvalued_count
      FROM assets a
      LEFT JOIN price_quotes pq ON pq.type_id = a.type_id
      LEFT JOIN universe_names tn ON tn.id = a.type_id
      LEFT JOIN universe_names ln ON ln.id = a.location_id
      LEFT JOIN structures s
        ON s.workspace_id = a.workspace_id
       AND s.structure_id = a.location_id
      LEFT JOIN assets pa
        ON pa.workspace_id = a.workspace_id
       AND pa.item_id = a.location_id
      LEFT JOIN universe_names ptn ON ptn.id = pa.type_id
      LEFT JOIN universe_stations us ON us.station_id = a.location_id
      LEFT JOIN universe_names sn
        ON sn.id = COALESCE(
          s.system_id,
          us.solar_system_id,
          CASE WHEN ln.category = 'solar_system' THEN a.location_id END
        )
      WHERE a.workspace_id = ?
      GROUP BY system_id, a.location_id
      ORDER BY estimated_value DESC, item_count DESC, a.location_id ASC
      ''',
      [workspaceId],
    );
    final systems = <String, Map<String, Object?>>{};
    for (final row in rows) {
      final systemId = row['system_id'] as int?;
      final key = systemId?.toString() ?? 'unknown';
      final estimatedValue =
          (row['estimated_value'] as num?)?.toDouble() ?? 0.0;
      final itemCount = row['item_count'] as int;
      final quantity = (row['quantity'] as num?)?.toInt() ?? 0;
      final system = systems.putIfAbsent(
        key,
        () => <String, Object?>{
          'systemId': systemId?.toString(),
          'systemName': row['system_name'],
          'locationCount': 0,
          'itemCount': 0,
          'quantity': 0,
          'estimatedValue': 0.0,
          'locations': <Map<String, Object?>>[],
        },
      );
      system['locationCount'] = (system['locationCount'] as int) + 1;
      system['itemCount'] = (system['itemCount'] as int) + itemCount;
      system['quantity'] = (system['quantity'] as int) + quantity;
      system['estimatedValue'] =
          (system['estimatedValue'] as double) + estimatedValue;
      final locations = system['locations'] as List<Map<String, Object?>>;
      locations.add(<String, Object?>{
        'locationId': (row['location_id'] as int).toString(),
        'locationName': row['location_name'],
        'locationCategory': row['location_category'],
        'locationTypeId': row['location_type_id'] == null
            ? null
            : (row['location_type_id'] as int).toString(),
        'itemCount': itemCount,
        'typeCount': row['type_count'] as int,
        'quantity': quantity,
        'estimatedValue': estimatedValue,
        'unvaluedCount': row['unvalued_count'] as int,
      });
    }
    final result = systems.values.toList();
    result.sort((a, b) {
      final byValue = ((b['estimatedValue'] as num?) ?? 0).compareTo(
        (a['estimatedValue'] as num?) ?? 0,
      );
      if (byValue != 0) return byValue;
      final aName = (a['systemName'] as String?) ?? '';
      final bName = (b['systemName'] as String?) ?? '';
      final byName = aName.compareTo(bName);
      if (byName != 0) return byName;
      return ((a['systemId'] as String?) ?? '').compareTo(
        (b['systemId'] as String?) ?? '',
      );
    });
    return result.cast<Map<String, Object?>>();
  }

  List<Map<String, Object?>> assetEvents(
    String workspaceId, {
    int limit = 100,
  }) {
    final safeLimit = limit.clamp(1, 500);
    final rows = database.db.select(
      '''
      SELECT e.id, e.item_id, e.type_id, e.event_type, e.detected_at,
             e.metadata_json, tn.name AS type_name
      FROM asset_events e
      LEFT JOIN universe_names tn ON tn.id = e.type_id
      WHERE e.workspace_id = ?
      ORDER BY e.detected_at DESC, e.id DESC
      LIMIT ?
      ''',
      [workspaceId, safeLimit],
    );
    return [
      for (final row in rows)
        {
          'id': row['id'],
          'itemId': (row['item_id'] as int).toString(),
          'typeId': row['type_id'] == null
              ? null
              : (row['type_id'] as int).toString(),
          'typeName': row['type_name'],
          'eventType': row['event_type'],
          'detectedAt': _iso(row['detected_at'] as int),
          'metadata': _jsonObject(row['metadata_json']),
        },
    ];
  }

  List<Map<String, Object?>> wallets(String workspaceId) {
    final rows = database.db.select(
      'SELECT division, balance, synced_at FROM wallet_balances WHERE workspace_id = ? ORDER BY division',
      [workspaceId],
    );
    return [
      for (final row in rows)
        {
          'division': row['division'],
          'balance': row['balance'],
          'syncedAt': _iso(row['synced_at'] as int),
        },
    ];
  }

  Map<String, Object?> walletJournal(
    String workspaceId, {
    int? division,
    int limit = 100,
    int offset = 0,
    String? q,
  }) {
    final safeLimit = limit.clamp(1, 200);
    final safeOffset = offset < 0 ? 0 : offset;
    final query = q?.trim() ?? '';
    final where = StringBuffer('j.workspace_id = ?');
    final params = <Object?>[workspaceId];
    if (division != null) {
      where.write(' AND j.division = ?');
      params.add(division);
    }
    if (query.isNotEmpty) {
      final pattern = _likePattern(query);
      where.write('''
        AND (
          j.reason LIKE ? ESCAPE '\\' COLLATE NOCASE
          OR j.description LIKE ? ESCAPE '\\' COLLATE NOCASE
          OR j.ref_type LIKE ? ESCAPE '\\' COLLATE NOCASE
          OR fp.name LIKE ? ESCAPE '\\' COLLATE NOCASE
          OR sp.name LIKE ? ESCAPE '\\' COLLATE NOCASE
          OR CAST(j.amount AS TEXT) LIKE ? ESCAPE '\\'
          OR CAST(j.entry_id AS TEXT) LIKE ? ESCAPE '\\'
        )
      ''');
      params.addAll(List<Object?>.filled(7, pattern));
    }
    const from = '''
      FROM wallet_journal_entries j
      LEFT JOIN universe_names fp ON fp.id = j.first_party_id
      LEFT JOIN universe_names sp ON sp.id = j.second_party_id
    ''';
    final total =
        database.db
                .select('SELECT COUNT(*) AS c $from WHERE $where', params)
                .first['c']
            as int;
    final rows = database.db.select(
      '''
      SELECT j.division, j.entry_id, j.date, j.ref_type, j.reason,
             j.description, j.first_party_id, j.second_party_id, j.amount,
             j.balance, j.context_id, j.context_id_type, j.tax,
             j.tax_receiver_id, j.synced_at
      $from
      WHERE $where
      ORDER BY j.date DESC, j.entry_id DESC
      LIMIT ? OFFSET ?
      ''',
      [...params, safeLimit, safeOffset],
    );
    return {
      'division': division,
      'total': total,
      'limit': safeLimit,
      'offset': safeOffset,
      'items': [
        for (final row in rows)
          {
            'entryId': (row['entry_id'] as int).toString(),
            'division': row['division'],
            'date': _iso(row['date'] as int),
            'refType': row['ref_type'],
            'reason': row['reason'],
            'description': row['description'],
            'firstPartyId': row['first_party_id'] == null
                ? null
                : (row['first_party_id'] as int).toString(),
            'secondPartyId': row['second_party_id'] == null
                ? null
                : (row['second_party_id'] as int).toString(),
            'amount': row['amount'],
            'balance': row['balance'],
            'contextId': row['context_id'] == null
                ? null
                : (row['context_id'] as int).toString(),
            'contextIdType': row['context_id_type'],
            'tax': row['tax'],
            'taxReceiverId': row['tax_receiver_id'] == null
                ? null
                : (row['tax_receiver_id'] as int).toString(),
            'syncedAt': _iso(row['synced_at'] as int),
          },
      ],
    };
  }

  Map<String, Object?> walletTransactions(
    String workspaceId, {
    int? division,
    int limit = 100,
    int offset = 0,
    String? q,
  }) {
    final safeLimit = limit.clamp(1, 200);
    final safeOffset = offset < 0 ? 0 : offset;
    final query = q?.trim() ?? '';
    final where = StringBuffer('t.workspace_id = ?');
    final params = <Object?>[workspaceId];
    if (division != null) {
      where.write(' AND t.division = ?');
      params.add(division);
    }
    if (query.isNotEmpty) {
      final pattern = _likePattern(query);
      final localizedIds = localizedTypeIdsForSearch(query);
      final localizedClause = localizedIds.isEmpty
          ? ''
          : ' OR t.type_id IN (${List.filled(localizedIds.length, '?').join(',')})';
      where.write('''
        AND (
          tn.name LIKE ? ESCAPE '\\' COLLATE NOCASE
          OR cn.name LIKE ? ESCAPE '\\' COLLATE NOCASE
          OR ln.name LIKE ? ESCAPE '\\' COLLATE NOCASE
          OR CAST(t.transaction_id AS TEXT) LIKE ? ESCAPE '\\'
          OR CAST(t.type_id AS TEXT) LIKE ? ESCAPE '\\'
          OR CAST(t.client_id AS TEXT) LIKE ? ESCAPE '\\'
          $localizedClause
        )
      ''');
      params.addAll(List<Object?>.filled(6, pattern));
      params.addAll(localizedIds);
    }
    const from = '''
      FROM wallet_transactions t
      LEFT JOIN universe_names tn ON tn.id = t.type_id
      LEFT JOIN universe_names ln ON ln.id = t.location_id
      LEFT JOIN universe_names cn ON cn.id = t.client_id
    ''';
    final total =
        database.db
                .select('SELECT COUNT(*) AS c $from WHERE $where', params)
                .first['c']
            as int;
    final rows = database.db.select(
      '''
      SELECT t.division, t.transaction_id, t.date, t.type_id, t.quantity,
             t.unit_price, t.client_id, t.location_id, t.is_buy,
             t.journal_ref_id, t.synced_at,
             tn.name AS type_name, ln.name AS location_name,
             cn.name AS client_name
      $from
      WHERE $where
      ORDER BY t.date DESC, t.transaction_id DESC
      LIMIT ? OFFSET ?
      ''',
      [...params, safeLimit, safeOffset],
    );
    return {
      'division': division,
      'total': total,
      'limit': safeLimit,
      'offset': safeOffset,
      'items': [
        for (final row in rows)
          {
            'transactionId': (row['transaction_id'] as int).toString(),
            'division': row['division'],
            'date': _iso(row['date'] as int),
            'typeId': (row['type_id'] as int).toString(),
            'typeName': row['type_name'],
            'quantity': row['quantity'],
            'unitPrice': row['unit_price'],
            'totalValue': _transactionTotal(row['unit_price'], row['quantity']),
            'clientId': (row['client_id'] as int).toString(),
            'clientName': row['client_name'],
            'locationId': (row['location_id'] as int).toString(),
            'locationName': row['location_name'],
            'isBuy': (row['is_buy'] as int) == 1,
            'journalRefId': (row['journal_ref_id'] as int).toString(),
            'syncedAt': _iso(row['synced_at'] as int),
          },
      ],
    };
  }

  List<Map<String, Object?>> structures(String workspaceId) {
    final rows = database.db.select(
      '''
      SELECT s.structure_id, s.type_id, s.system_id, s.name, s.state,
             s.fuel_expires, s.services_json, s.synced_at,
             tn.name AS type_name, sn.name AS system_name
      FROM structures s
      LEFT JOIN universe_names tn ON tn.id = s.type_id
      LEFT JOIN universe_names sn ON sn.id = s.system_id
      WHERE s.workspace_id = ?
      ORDER BY s.name IS NULL, s.name COLLATE NOCASE ASC, s.structure_id ASC
      ''',
      [workspaceId],
    );
    return [
      for (final row in rows)
        {
          'structureId': (row['structure_id'] as int).toString(),
          'typeId': (row['type_id'] as int).toString(),
          'systemId': (row['system_id'] as int).toString(),
          'name': row['name'],
          'typeName': row['type_name'],
          'systemName': row['system_name'],
          'state': row['state'],
          'fuelExpires': row['fuel_expires'] == null
              ? null
              : DateTime.fromMillisecondsSinceEpoch(
                  row['fuel_expires'] as int,
                  isUtc: true,
                ).toIso8601String(),
          'services': _jsonObject(row['services_json']),
          'syncedAt': _iso(row['synced_at'] as int),
        },
    ];
  }

  Map<String, Object?> alerts(
    String workspaceId, {
    required Set<String> visibleModules,
    required bool isAdmin,
    DateTime? now,
  }) {
    final current = (now ?? DateTime.now()).toUtc();
    final alerts = <Map<String, Object?>>[];

    if (visibleModules.contains('structures')) {
      final rows = database.db.select(
        '''
        SELECT s.structure_id, s.name, s.type_id, s.system_id,
               s.fuel_expires, tn.name AS type_name, sn.name AS system_name
        FROM structures s
        LEFT JOIN universe_names tn ON tn.id = s.type_id
        LEFT JOIN universe_names sn ON sn.id = s.system_id
        WHERE s.workspace_id = ? AND s.fuel_expires IS NOT NULL
        ''',
        [workspaceId],
      );
      for (final row in rows) {
        final deadline = fromEpochMillis(row['fuel_expires'] as int);
        final critical = !deadline.isAfter(
          current.add(const Duration(hours: 24)),
        );
        final warning = !deadline.isAfter(current.add(const Duration(days: 7)));
        if (!warning) continue;
        alerts.add({
          'id': 'structure_fuel:${row['structure_id']}',
          'kind': 'structure_fuel',
          'severity': critical ? 'critical' : 'warning',
          'module': 'structures',
          'entityId': (row['structure_id'] as int).toString(),
          'entityName': row['name'],
          'typeName': row['type_name'],
          'systemName': row['system_name'],
          'fuelExpires': deadline.toIso8601String(),
        });
      }
    }

    for (final row in syncStatus(workspaceId)) {
      if (row['status'] != 'error') continue;
      final resource = row['resource'] as String;
      final module = _moduleForResource(resource);
      if (module == null) continue;
      if (!isAdmin && !visibleModules.contains(module)) continue;
      alerts.add({
        'id': 'sync_error:$resource',
        'kind': 'sync_error',
        'severity': 'warning',
        'module': module,
        'resource': resource,
        'errorCode': row['lastErrorCode'],
        'message': row['lastErrorMessage'],
        'occurredAt': row['lastErrorAt'],
      });
    }

    if (isAdmin) {
      final active =
          database.db.select(
                "SELECT COUNT(*) AS c FROM eve_authorizations WHERE workspace_id = ? AND status = 'active'",
                [workspaceId],
              ).first['c']
              as int;
      if (active == 0) {
        alerts.add({
          'id': 'authorization_missing',
          'kind': 'authorization_missing',
          'severity': 'warning',
        });
      }
    }

    alerts.sort((a, b) {
      final bySeverity = _alertRank(a['severity'])
          .compareTo(_alertRank(b['severity']));
      if (bySeverity != 0) return bySeverity;
      final aTime = a['fuelExpires'] ?? a['occurredAt'];
      final bTime = b['fuelExpires'] ?? b['occurredAt'];
      if (aTime is String && bTime is String) return aTime.compareTo(bTime);
      if (aTime is String) return -1;
      if (bTime is String) return 1;
      return (a['id'] as String).compareTo(b['id'] as String);
    });
    return {
      'generatedAt': current.toIso8601String(),
      'alerts': alerts.take(50).toList(),
    };
  }

  List<Map<String, Object?>> syncStatus(String workspaceId) {
    final rows = database.db.select(
      '''
      SELECT resource, expires_at, last_attempt_at, last_success_at,
             last_status, last_error_code, last_error_at, last_error_message
      FROM esi_sync_state
      WHERE workspace_id = ?
        AND resource NOT LIKE 'wallet_journal:%'
        AND resource NOT LIKE 'wallet_transactions:%'
      ORDER BY resource ASC
      ''',
      [workspaceId],
    );
    return [
      for (final row in rows)
        {
          'resource': row['resource'],
          'status': row['last_status'],
          'lastAttemptAt': _isoOrNull(row['last_attempt_at'] as int?),
          'lastSuccessAt': _isoOrNull(row['last_success_at'] as int?),
          'expiresAt': _isoOrNull(row['expires_at'] as int?),
          'lastErrorCode': row['last_error_code'],
          'lastErrorAt': _isoOrNull(row['last_error_at'] as int?),
          'lastErrorMessage': row['last_error_message'],
        },
    ];
  }
}

String _iso(int value) => fromEpochMillis(value).toIso8601String();

String? _isoOrNull(int? value) =>
    value == null ? null : fromEpochMillis(value).toIso8601String();

Object? _jsonObject(Object? raw) {
  if (raw is! String || raw.isEmpty) return null;
  try {
    return jsonDecode(raw);
  } on FormatException {
    return null;
  }
}

List<String> _stringList(Object? raw) {
  if (raw is! String || raw.isEmpty) return const [];
  try {
    final decoded = jsonDecode(raw);
    if (decoded is List) return decoded.whereType<String>().toList();
  } on FormatException {
    // Treat malformed cached role data as no roles.
  }
  return const [];
}

List<int> _intList(Object? raw) {
  if (raw is! String || raw.isEmpty) return const [];
  try {
    final decoded = jsonDecode(raw);
    if (decoded is List) return decoded.whereType<int>().toList();
  } on FormatException {
    // Treat malformed cached title assignments as no titles.
  }
  return const [];
}

String? _transactionTotal(Object? rawUnitPrice, Object? quantity) {
  if (rawUnitPrice is! String || quantity is! int) return null;
  final unitPrice = double.tryParse(rawUnitPrice);
  return unitPrice == null ? null : (unitPrice * quantity).toString();
}

int _alertRank(Object? severity) => severity == 'critical' ? 0 : 1;

String? _moduleForResource(String resource) => switch (resource) {
  'members' => 'members',
  'member_roles' => 'memberRoles',
  'member_titles' => 'memberTitles',
  'titles' => 'titles',
  'divisions' => 'divisions',
  'assets' || 'prices' => 'assets',
  'wallet_balances' || 'wallet_journal' || 'wallet_transactions' => 'wallets',
  'structures' => 'structures',
  _ => null,
};

String _likePattern(String query) {
  final escaped = query
      .replaceAll('\\', '\\\\')
      .replaceAll('%', '\\%')
      .replaceAll('_', '\\_');
  return '%$escaped%';
}
