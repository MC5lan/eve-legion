import 'dart:convert';
import 'dart:io';

import 'package:eve_core/eve_core.dart';

import 'authorizations.dart';
import 'database.dart';
import 'localized_catalog.dart';
import 'errors.dart';
import 'util.dart';

class SyncResourceResult {
  const SyncResourceResult({
    required this.resource,
    required this.status,
    this.records,
    this.errorCode,
    this.message,
  });

  final String resource;
  final String status;
  final int? records;
  final String? errorCode;
  final String? message;

  Map<String, Object?> toJson() => {
    'resource': resource,
    'status': status,
    if (records != null) 'records': records,
    if (errorCode != null) 'errorCode': errorCode,
    if (message != null) 'message': message,
  };
}

class SyncRunResult {
  const SyncRunResult({
    required this.workspaceId,
    required this.ranAt,
    required this.resources,
  });

  final String workspaceId;
  final DateTime ranAt;
  final List<SyncResourceResult> resources;

  Map<String, Object?> toJson() => {
    'workspaceId': workspaceId,
    'ranAt': ranAt.toIso8601String(),
    'resources': resources.map((r) => r.toJson()).toList(),
  };
}

/// Synchronizes ESI corporation data into the host database.
///
/// The sync engine uses one successful authorization with the needed scope per
/// resource. It validates per-page ETags and only replaces a snapshot after
/// every page was fetched successfully. Failures never delete the last good
/// snapshot.
class SyncService {
  SyncService(
    this.database, {
    required this.esi,
    required this.tokens,
    required this.prices,
    this.defaultCacheTtl = const Duration(minutes: 5),
    this.priceCacheTtl = const Duration(minutes: 30),
    this.errorBackoff = const Duration(minutes: 5),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final HostDatabase database;
  final EsiGateway esi;
  final EveAccessTokenProvider tokens;
  final MarketPriceSource prices;
  final Duration defaultCacheTtl;
  final Duration priceCacheTtl;
  final Duration errorBackoff;
  final DateTime Function() _now;

  Future<SyncRunResult> syncWorkspace(
    String workspaceId, {
    bool force = false,
  }) async {
    final ws = database.db.select(
      'SELECT corporation_id FROM workspaces WHERE id = ?',
      [workspaceId],
    );
    if (ws.isEmpty) {
      throw const HostError(404, 'workspace_not_found', 'Workspace not found');
    }
    final corporationId = ws.first['corporation_id'] as int;
    final results = <SyncResourceResult>[
      await _guard(
        workspaceId,
        'members',
        () => _syncMembers(workspaceId, corporationId, force),
      ),
      await _guard(
        workspaceId,
        'member_roles',
        () => _syncMemberRoles(workspaceId, corporationId, force),
      ),
      await _guard(
        workspaceId,
        'titles',
        () => _syncTitles(workspaceId, corporationId, force),
      ),
      await _guard(
        workspaceId,
        'member_titles',
        () => _syncMemberTitles(workspaceId, corporationId, force),
      ),
      await _guard(
        workspaceId,
        'divisions',
        () => _syncDivisions(workspaceId, corporationId, force),
      ),
      await _guard(
        workspaceId,
        'assets',
        () => _syncAssets(workspaceId, corporationId, force),
      ),
      await _guard(workspaceId, 'prices', () => _syncPrices(workspaceId)),
      await _guard(
        workspaceId,
        'wallet_balances',
        () => _syncWalletBalances(workspaceId, corporationId, force),
      ),
      await _guard(
        workspaceId,
        'wallet_journal',
        () => _syncWalletJournal(workspaceId, corporationId, force),
      ),
      await _guard(
        workspaceId,
        'wallet_transactions',
        () => _syncWalletTransactions(workspaceId, corporationId, force),
      ),
      await _guard(
        workspaceId,
        'structures',
        () => _syncStructures(workspaceId, corporationId, force),
      ),
    ];
    return SyncRunResult(
      workspaceId: workspaceId,
      ranAt: _now().toUtc(),
      resources: results,
    );
  }

  /// Syncs every workspace whose resources are due. Used by the host worker.
  Future<List<SyncRunResult>> syncAllDue({bool force = false}) async {
    final rows = database.db.select(
      'SELECT id FROM workspaces ORDER BY created_at ASC',
    );
    final results = <SyncRunResult>[];
    for (final row in rows) {
      results.add(await syncWorkspace(row['id'] as String, force: force));
    }
    return results;
  }

  Future<SyncResourceResult> _guard(
    String workspaceId,
    String resource,
    Future<SyncResourceResult> Function() action,
  ) async {
    try {
      return await action();
    } on _SyncFailure catch (error) {
      _markError(workspaceId, resource, error.code, error.message);
      return SyncResourceResult(
        resource: resource,
        status: 'error',
        errorCode: error.code,
        message: error.message,
      );
    } on HostError catch (error) {
      _markError(workspaceId, resource, error.code, error.message);
      return SyncResourceResult(
        resource: resource,
        status: 'error',
        errorCode: error.code,
        message: error.message,
      );
    } on Object catch (error) {
      final message = 'Unexpected sync error (${error.runtimeType})';
      _markError(workspaceId, resource, 'internal_error', message);
      return SyncResourceResult(
        resource: resource,
        status: 'error',
        errorCode: 'internal_error',
        message: message,
      );
    }
  }

  Future<SyncResourceResult> _syncMembers(
    String workspaceId,
    int corporationId,
    bool force,
  ) async {
    const resource = 'members';
    final state = _state(workspaceId, resource);
    if (!force && !_isDue(state)) {
      return const SyncResourceResult(resource: resource, status: 'skipped');
    }
    final fetched = await _fetchPaged(
      workspaceId: workspaceId,
      corporationId: corporationId,
      resource: resource,
      path: '/corporations/$corporationId/members/',
      scope: EveScopes.corporationMembership,
      state: state,
      force: force,
    );
    if (!fetched.changed) {
      return SyncResourceResult(
        resource: resource,
        status: 'not_modified',
        records: _memberCount(workspaceId),
      );
    }

    final ids = <int>[];
    for (final page in fetched.pages) {
      for (final value in page) {
        if (value is int) {
          ids.add(value);
        }
      }
    }
    final names = await _loadNames(ids);
    final firstSync = state?.lastSuccessAt == null;
    final now = _now().toUtc();
    final nowMs = epochMillis(now);
    final idsSet = ids.toSet();
    final oldRows = database.db.select(
      'SELECT character_id, is_active FROM members WHERE workspace_id = ?',
      [workspaceId],
    );
    final oldActive = {
      for (final row in oldRows)
        if ((row['is_active'] as int) == 1) row['character_id'] as int,
    };
    final joined = firstSync ? <int>{} : idsSet.difference(oldActive);
    final left = firstSync ? <int>{} : oldActive.difference(idsSet);

    database.db.execute('BEGIN IMMEDIATE');
    try {
      for (final id in idsSet) {
        final name = names[id];
        database.db.execute(
          '''
          INSERT INTO members (
            workspace_id, character_id, name, is_active, first_seen_at, last_seen_at
          ) VALUES (?, ?, ?, 1, ?, ?)
          ON CONFLICT(workspace_id, character_id) DO UPDATE SET
            name = COALESCE(excluded.name, members.name),
            is_active = 1,
            last_seen_at = excluded.last_seen_at
          ''',
          [workspaceId, id, name, nowMs, nowMs],
        );
      }
      for (final id in left) {
        database.db.execute(
          'UPDATE members SET is_active = 0 WHERE workspace_id = ? AND character_id = ?',
          [workspaceId, id],
        );
      }
      for (final id in joined) {
        _insertMemberEvent(workspaceId, id, 'joined', {
          'name': names[id],
        }, nowMs);
      }
      for (final id in left) {
        _insertMemberEvent(workspaceId, id, 'left', null, nowMs);
      }
      _markSuccess(
        workspaceId,
        resource,
        now,
        fetched.expiresAt,
        pagesJson: _encodeEtags(fetched.etags),
        status: 'synced',
      );
      database.db.execute('COMMIT');
    } catch (_) {
      database.db.execute('ROLLBACK');
      rethrow;
    }
    return SyncResourceResult(
      resource: resource,
      status: 'synced',
      records: idsSet.length,
    );
  }

  Future<SyncResourceResult> _syncAssets(
    String workspaceId,
    int corporationId,
    bool force,
  ) async {
    const resource = 'assets';
    final state = _state(workspaceId, resource);
    if (!force && !_isDue(state)) {
      return const SyncResourceResult(resource: resource, status: 'skipped');
    }
    final fetched = await _fetchPaged(
      workspaceId: workspaceId,
      corporationId: corporationId,
      resource: resource,
      path: '/corporations/$corporationId/assets/',
      scope: EveScopes.corporationAssets,
      state: state,
      force: force,
    );
    if (!fetched.changed) {
      await _enrichEntityNames(workspaceId);
      return SyncResourceResult(
        resource: resource,
        status: 'not_modified',
        records: _assetCount(workspaceId),
      );
    }

    final oldRows = database.db.select(
      '''
      SELECT item_id, type_id, location_id, location_flag, location_type,
             quantity, is_singleton, is_blueprint_copy
      FROM assets WHERE workspace_id = ?
      ''',
      [workspaceId],
    );
    final oldByItem = <int, Map<String, Object?>>{
      for (final row in oldRows)
        row['item_id'] as int: Map<String, Object?>.from(row),
    };
    final newByItem = <int, Map<String, Object?>>{};
    for (final page in fetched.pages) {
      for (final raw in page) {
        if (raw is! Map) continue;
        final itemId = raw['item_id'];
        final typeId = raw['type_id'];
        final locationId = raw['location_id'];
        final quantity = raw['quantity'];
        final flag = raw['location_flag'];
        final locationType = raw['location_type'];
        final isSingleton = raw['is_singleton'];
        if (itemId is! int ||
            typeId is! int ||
            locationId is! int ||
            quantity is! int ||
            flag is! String ||
            locationType is! String ||
            isSingleton is! bool) {
          throw const _SyncFailure(
            'invalid_esi_payload',
            'Asset page has an unexpected shape',
          );
        }
        newByItem[itemId] = {
          'item_id': itemId,
          'type_id': typeId,
          'location_id': locationId,
          'location_flag': flag,
          'location_type': locationType,
          'quantity': quantity,
          'is_singleton': isSingleton ? 1 : 0,
          'is_blueprint_copy': raw['is_blueprint_copy'] is bool
              ? ((raw['is_blueprint_copy'] as bool) ? 1 : 0)
              : null,
        };
      }
    }

    final firstSync = state?.lastSuccessAt == null;
    final now = _now().toUtc();
    final nowMs = epochMillis(now);
    database.db.execute('BEGIN IMMEDIATE');
    try {
      database.db.execute('DELETE FROM assets WHERE workspace_id = ?', [
        workspaceId,
      ]);
      final insert = database.db.prepare('''
        INSERT INTO assets (
          workspace_id, item_id, type_id, location_id, location_flag,
          location_type, quantity, is_singleton, is_blueprint_copy, synced_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''');
      try {
        for (final entry in newByItem.entries) {
          final row = entry.value;
          insert.execute([
            workspaceId,
            entry.key,
            row['type_id'],
            row['location_id'],
            row['location_flag'],
            row['location_type'],
            row['quantity'],
            row['is_singleton'],
            row['is_blueprint_copy'],
            nowMs,
          ]);
        }
      } finally {
        insert.dispose();
      }
      if (!firstSync) {
        final added = newByItem.keys.toSet().difference(oldByItem.keys.toSet());
        final removed = oldByItem.keys.toSet().difference(
          newByItem.keys.toSet(),
        );
        for (final itemId in added) {
          final row = newByItem[itemId]!;
          _insertAssetEvent(
            workspaceId,
            itemId,
            row['type_id'] as int,
            'added',
            row,
            nowMs,
          );
        }
        for (final itemId in removed) {
          final row = oldByItem[itemId]!;
          _insertAssetEvent(
            workspaceId,
            itemId,
            row['type_id'] as int?,
            'removed',
            row,
            nowMs,
          );
        }
        for (final itemId in newByItem.keys) {
          final oldRow = oldByItem[itemId];
          final newRow = newByItem[itemId]!;
          if (oldRow == null) continue;
          final changed =
              oldRow['type_id'] != newRow['type_id'] ||
              oldRow['location_id'] != newRow['location_id'] ||
              oldRow['location_flag'] != newRow['location_flag'] ||
              oldRow['quantity'] != newRow['quantity'] ||
              oldRow['is_singleton'] != newRow['is_singleton'] ||
              oldRow['is_blueprint_copy'] != newRow['is_blueprint_copy'];
          if (changed) {
            _insertAssetEvent(
              workspaceId,
              itemId,
              newRow['type_id'] as int,
              'changed',
              {'before': oldRow, 'after': newRow},
              nowMs,
            );
          }
        }
      }
      _markSuccess(
        workspaceId,
        resource,
        now,
        fetched.expiresAt,
        pagesJson: _encodeEtags(fetched.etags),
        status: 'synced',
      );
      database.db.execute('COMMIT');
    } catch (_) {
      database.db.execute('ROLLBACK');
      rethrow;
    }
    await _enrichEntityNames(workspaceId);
    return SyncResourceResult(
      resource: resource,
      status: 'synced',
      records: newByItem.length,
    );
  }

  Future<SyncResourceResult> _syncPrices(String workspaceId) async {
    const resource = 'prices';
    final now = _now().toUtc();
    final nowMs = epochMillis(now);
    final assetRows = database.db.select(
      'SELECT DISTINCT type_id FROM assets WHERE workspace_id = ?',
      [workspaceId],
    );
    final needed = {for (final row in assetRows) row['type_id'] as int};
    if (needed.isEmpty) {
      _markSuccess(
        workspaceId,
        resource,
        now,
        now.add(priceCacheTtl),
        pagesJson: null,
        status: 'synced',
      );
      return const SyncResourceResult(
        resource: resource,
        status: 'synced',
        records: 0,
      );
    }
    final cutoffMs = epochMillis(now.subtract(priceCacheTtl));
    final freshRows = database.db.select(
      'SELECT type_id FROM price_quotes WHERE fetched_at >= ?',
      [cutoffMs],
    );
    final fresh = {for (final row in freshRows) row['type_id'] as int};
    final missing = needed.difference(fresh).toList()..sort();
    if (missing.isEmpty) {
      _markSuccess(
        workspaceId,
        resource,
        now,
        now.add(priceCacheTtl),
        pagesJson: null,
        status: 'not_modified',
      );
      return const SyncResourceResult(
        resource: resource,
        status: 'not_modified',
      );
    }

    final Map<int, MarketPrice> quotes;
    try {
      quotes = await prices.fetchPrices(missing);
    } on MarketPriceException catch (error) {
      throw _SyncFailure('price_source_error', error.message);
    } on Object catch (error) {
      throw _SyncFailure(
        'price_source_error',
        'Price source failed (${error.runtimeType})',
      );
    }

    database.db.execute('BEGIN IMMEDIATE');
    try {
      final insert = database.db.prepare('''
        INSERT INTO price_quotes (
          type_id, buy_max, sell_min, buy_weighted_average,
          sell_weighted_average, source, fetched_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(type_id) DO UPDATE SET
          buy_max = excluded.buy_max,
          sell_min = excluded.sell_min,
          buy_weighted_average = excluded.buy_weighted_average,
          sell_weighted_average = excluded.sell_weighted_average,
          source = excluded.source,
          fetched_at = excluded.fetched_at
        ''');
      try {
        for (final typeId in missing) {
          final quote = quotes[typeId];
          insert.execute([
            typeId,
            quote?.buyMax,
            quote?.sellMin,
            quote?.buyWeightedAverage,
            quote?.sellWeightedAverage,
            'fuzzwork_jita',
            nowMs,
          ]);
        }
      } finally {
        insert.dispose();
      }
      _markSuccess(
        workspaceId,
        resource,
        now,
        now.add(priceCacheTtl),
        pagesJson: null,
        status: 'synced',
      );
      database.db.execute('COMMIT');
    } catch (_) {
      database.db.execute('ROLLBACK');
      rethrow;
    }
    return SyncResourceResult(
      resource: resource,
      status: 'synced',
      records: missing.length,
    );
  }

  Future<SyncResourceResult> _syncMemberRoles(
    String workspaceId,
    int corporationId,
    bool force,
  ) async {
    const resource = 'member_roles';
    final state = _state(workspaceId, resource);
    if (!force && !_isDue(state)) {
      return const SyncResourceResult(resource: resource, status: 'skipped');
    }
    final fetched = await _fetchPaged(
      workspaceId: workspaceId,
      corporationId: corporationId,
      resource: resource,
      path: '/corporations/$corporationId/roles/',
      scope: EveScopes.corporationMembership,
      state: state,
      force: force,
    );
    if (!fetched.changed) {
      return const SyncResourceResult(
        resource: resource,
        status: 'not_modified',
      );
    }

    final parsed = <int, _MemberRoleSnapshot>{};
    for (final page in fetched.pages) {
      for (final raw in page) {
        if (raw is! Map) continue;
        final characterId = raw['character_id'];
        if (characterId is! int) continue;
        parsed[characterId] = _MemberRoleSnapshot(
          roles: _roleFields(raw, grantable: false),
          grantableRoles: _roleFields(raw, grantable: true),
        );
      }
    }
    final now = _now().toUtc();
    final nowMs = epochMillis(now);
    final corpCharacters = database.db.select(
      'SELECT character_id FROM characters WHERE corporation_id = ?',
      [corporationId],
    );

    database.db.execute('BEGIN IMMEDIATE');
    try {
      database.db.execute('DELETE FROM member_roles WHERE workspace_id = ?', [
        workspaceId,
      ]);
      final insert = database.db.prepare('''
        INSERT INTO member_roles (
          workspace_id, character_id, roles_json, grantable_roles_json, synced_at
        ) VALUES (?, ?, ?, ?, ?)
        ''');
      try {
        for (final entry in parsed.entries) {
          insert.execute([
            workspaceId,
            entry.key,
            jsonEncode(entry.value.roles),
            jsonEncode(entry.value.grantableRoles),
            nowMs,
          ]);
        }
      } finally {
        insert.dispose();
      }
      for (final row in corpCharacters) {
        final characterId = row['character_id'] as int;
        final snapshot = parsed[characterId];
        database.db.execute(
          '''
          UPDATE characters
          SET roles_json = ?, roles_synced_at = ?, updated_at = ?
          WHERE character_id = ? AND corporation_id = ?
          ''',
          [
            jsonEncode(snapshot?.roles ?? const <String>[]),
            nowMs,
            nowMs,
            characterId,
            corporationId,
          ],
        );
      }
      _markSuccess(
        workspaceId,
        resource,
        now,
        fetched.expiresAt,
        pagesJson: _encodeEtags(fetched.etags),
        status: 'synced',
      );
      database.db.execute('COMMIT');
    } catch (_) {
      database.db.execute('ROLLBACK');
      rethrow;
    }
    return SyncResourceResult(
      resource: resource,
      status: 'synced',
      records: parsed.length,
    );
  }

  Future<SyncResourceResult> _syncTitles(
    String workspaceId,
    int corporationId,
    bool force,
  ) async {
    const resource = 'titles';
    final state = _state(workspaceId, resource);
    if (!force && !_isDue(state)) {
      return const SyncResourceResult(resource: resource, status: 'skipped');
    }
    final fetched = await _fetchPaged(
      workspaceId: workspaceId,
      corporationId: corporationId,
      resource: resource,
      path: '/corporations/$corporationId/titles/',
      scope: EveScopes.corporationTitles,
      state: state,
      force: force,
    );
    if (!fetched.changed) {
      return const SyncResourceResult(
        resource: resource,
        status: 'not_modified',
      );
    }
    final parsed = <int, _TitleSnapshot>{};
    for (final page in fetched.pages) {
      for (final raw in page) {
        if (raw is! Map) continue;
        final titleId = raw['title_id'];
        if (titleId is! int) continue;
        parsed[titleId] = _TitleSnapshot(
          name: raw['name'] is String ? raw['name'] as String : '',
          roles: _roleFields(raw, grantable: false),
          grantableRoles: _roleFields(raw, grantable: true),
        );
      }
    }
    final now = _now().toUtc();
    final nowMs = epochMillis(now);
    database.db.execute('BEGIN IMMEDIATE');
    try {
      database.db.execute(
        'DELETE FROM corporation_titles WHERE workspace_id = ?',
        [workspaceId],
      );
      final insert = database.db.prepare('''
        INSERT INTO corporation_titles (
          workspace_id, title_id, name, roles_json, grantable_roles_json,
          synced_at
        ) VALUES (?, ?, ?, ?, ?, ?)
        ''');
      try {
        for (final entry in parsed.entries) {
          insert.execute([
            workspaceId,
            entry.key,
            entry.value.name,
            jsonEncode(entry.value.roles),
            jsonEncode(entry.value.grantableRoles),
            nowMs,
          ]);
        }
      } finally {
        insert.dispose();
      }
      _markSuccess(
        workspaceId,
        resource,
        now,
        fetched.expiresAt,
        pagesJson: _encodeEtags(fetched.etags),
        status: 'synced',
      );
      database.db.execute('COMMIT');
    } catch (_) {
      database.db.execute('ROLLBACK');
      rethrow;
    }
    return SyncResourceResult(
      resource: resource,
      status: 'synced',
      records: parsed.length,
    );
  }

  Future<SyncResourceResult> _syncMemberTitles(
    String workspaceId,
    int corporationId,
    bool force,
  ) async {
    const resource = 'member_titles';
    final state = _state(workspaceId, resource);
    if (!force && !_isDue(state)) {
      return const SyncResourceResult(resource: resource, status: 'skipped');
    }
    final fetched = await _fetchPaged(
      workspaceId: workspaceId,
      corporationId: corporationId,
      resource: resource,
      path: '/corporations/$corporationId/members/titles/',
      scope: EveScopes.corporationTitles,
      state: state,
      force: force,
    );
    if (!fetched.changed) {
      return const SyncResourceResult(
        resource: resource,
        status: 'not_modified',
      );
    }
    final parsed = <int, List<int>>{};
    for (final page in fetched.pages) {
      for (final raw in page) {
        if (raw is! Map) continue;
        final characterId = raw['character_id'];
        if (characterId is! int) continue;
        final titles = raw['titles'];
        parsed[characterId] = titles is List
            ? (titles.whereType<int>().toList()..sort())
            : const <int>[];
      }
    }
    final now = _now().toUtc();
    final nowMs = epochMillis(now);
    database.db.execute('BEGIN IMMEDIATE');
    try {
      database.db.execute('DELETE FROM member_titles WHERE workspace_id = ?', [
        workspaceId,
      ]);
      final insert = database.db.prepare('''
        INSERT INTO member_titles (
          workspace_id, character_id, titles_json, synced_at
        ) VALUES (?, ?, ?, ?)
        ''');
      try {
        for (final entry in parsed.entries) {
          insert.execute([
            workspaceId,
            entry.key,
            jsonEncode(entry.value),
            nowMs,
          ]);
        }
      } finally {
        insert.dispose();
      }
      _markSuccess(
        workspaceId,
        resource,
        now,
        fetched.expiresAt,
        pagesJson: _encodeEtags(fetched.etags),
        status: 'synced',
      );
      database.db.execute('COMMIT');
    } catch (_) {
      database.db.execute('ROLLBACK');
      rethrow;
    }
    return SyncResourceResult(
      resource: resource,
      status: 'synced',
      records: parsed.length,
    );
  }

  Future<SyncResourceResult> _syncDivisions(
    String workspaceId,
    int corporationId,
    bool force,
  ) async {
    const resource = 'divisions';
    final state = _state(workspaceId, resource);
    if (!force && !_isDue(state)) {
      return const SyncResourceResult(resource: resource, status: 'skipped');
    }
    final fetched = await _fetchObject(
      workspaceId: workspaceId,
      resource: resource,
      path: '/corporations/$corporationId/divisions/',
      scope: EveScopes.corporationDivisions,
      state: state,
    );
    if (!fetched.changed) {
      return const SyncResourceResult(
        resource: resource,
        status: 'not_modified',
      );
    }
    final rows = <_DivisionSnapshot>[];
    for (final kind in const ['hangar', 'wallet']) {
      final rawList = fetched.body[kind];
      if (rawList is! List) continue;
      for (final raw in rawList) {
        if (raw is! Map) continue;
        final division = raw['division'];
        if (division is! int) continue;
        rows.add(
          _DivisionSnapshot(
            kind: kind,
            division: division,
            name: raw['name'] is String ? raw['name'] as String : '',
          ),
        );
      }
    }
    final now = _now().toUtc();
    final nowMs = epochMillis(now);
    database.db.execute('BEGIN IMMEDIATE');
    try {
      database.db.execute(
        'DELETE FROM corporation_divisions WHERE workspace_id = ?',
        [workspaceId],
      );
      final insert = database.db.prepare('''
        INSERT INTO corporation_divisions (
          workspace_id, kind, division, name, synced_at
        ) VALUES (?, ?, ?, ?, ?)
        ''');
      try {
        for (final row in rows) {
          insert.execute([
            workspaceId,
            row.kind,
            row.division,
            row.name,
            nowMs,
          ]);
        }
      } finally {
        insert.dispose();
      }
      _markSuccess(
        workspaceId,
        resource,
        now,
        fetched.expiresAt,
        pagesJson: _encodeEtags(fetched.etag == null ? null : [fetched.etag!]),
        status: 'synced',
      );
      database.db.execute('COMMIT');
    } catch (_) {
      database.db.execute('ROLLBACK');
      rethrow;
    }
    return SyncResourceResult(
      resource: resource,
      status: 'synced',
      records: rows.length,
    );
  }

  Future<SyncResourceResult> _syncWalletBalances(
    String workspaceId,
    int corporationId,
    bool force,
  ) async {
    const resource = 'wallet_balances';
    final state = _state(workspaceId, resource);
    if (!force && !_isDue(state)) {
      return const SyncResourceResult(resource: resource, status: 'skipped');
    }
    final fetched = await _fetchPaged(
      workspaceId: workspaceId,
      corporationId: corporationId,
      resource: resource,
      path: '/corporations/$corporationId/wallets/',
      scope: EveScopes.corporationWallets,
      state: state,
      force: force,
    );
    if (!fetched.changed) {
      return const SyncResourceResult(
        resource: resource,
        status: 'not_modified',
      );
    }
    final now = _now().toUtc();
    final nowMs = epochMillis(now);
    database.db.execute('BEGIN IMMEDIATE');
    try {
      database.db.execute(
        'DELETE FROM wallet_balances WHERE workspace_id = ?',
        [workspaceId],
      );
      final insert = database.db.prepare(
        'INSERT INTO wallet_balances (workspace_id, division, balance, synced_at) VALUES (?, ?, ?, ?)',
      );
      var count = 0;
      try {
        for (final page in fetched.pages) {
          for (final raw in page) {
            if (raw is! Map) continue;
            final division = raw['division'];
            final balance = raw['balance'];
            if (division is! int || balance is! num) continue;
            insert.execute([workspaceId, division, balance.toString(), nowMs]);
            count++;
          }
        }
      } finally {
        insert.dispose();
      }
      _markSuccess(
        workspaceId,
        resource,
        now,
        fetched.expiresAt,
        pagesJson: _encodeEtags(fetched.etags),
        status: 'synced',
      );
      database.db.execute('COMMIT');
      return SyncResourceResult(
        resource: resource,
        status: 'synced',
        records: count,
      );
    } catch (_) {
      database.db.execute('ROLLBACK');
      rethrow;
    }
  }

  Future<SyncResourceResult> _syncWalletJournal(
    String workspaceId,
    int corporationId,
    bool force,
  ) async {
    const resource = 'wallet_journal';
    var attempted = false;
    var changed = false;
    var records = 0;
    String? firstErrorCode;
    String? firstErrorMessage;

    for (var division = 1; division <= 7; division++) {
      final partResource = 'wallet_journal:$division';
      final state = _state(workspaceId, partResource);
      if (!force && !_isDue(state)) continue;
      attempted = true;
      try {
        final fetched = await _fetchPaged(
          workspaceId: workspaceId,
          corporationId: corporationId,
          resource: partResource,
          path: '/corporations/$corporationId/wallets/$division/journal/',
          scope: EveScopes.corporationWallets,
          state: state,
          force: force,
        );
        if (!fetched.changed) continue;

        final entries = <int, _WalletJournalEntry>{};
        for (final page in fetched.pages) {
          for (final raw in page) {
            if (raw is! Map) continue;
            final entryId = raw['id'];
            final dateRaw = raw['date'];
            final refType = raw['ref_type'];
            final description = raw['description'];
            if (entryId is! int ||
                dateRaw is! String ||
                refType is! String ||
                description is! String) {
              continue;
            }
            final date = DateTime.tryParse(dateRaw)?.toUtc();
            if (date == null) continue;
            entries[entryId] = _WalletJournalEntry(
              entryId: entryId,
              division: division,
              date: date,
              refType: refType,
              reason: raw['reason'] is String ? raw['reason'] as String : null,
              description: description,
              firstPartyId: raw['first_party_id'] is int
                  ? raw['first_party_id'] as int
                  : null,
              secondPartyId: raw['second_party_id'] is int
                  ? raw['second_party_id'] as int
                  : null,
              amount: raw['amount'] == null ? null : '${raw['amount']}',
              balance: raw['balance'] == null ? null : '${raw['balance']}',
              contextId: raw['context_id'] is int
                  ? raw['context_id'] as int
                  : null,
              contextIdType: raw['context_id_type'] is String
                  ? raw['context_id_type'] as String
                  : null,
              tax: raw['tax'] == null ? null : '${raw['tax']}',
              taxReceiverId: raw['tax_receiver_id'] is int
                  ? raw['tax_receiver_id'] as int
                  : null,
            );
          }
        }

        final now = _now().toUtc();
        final nowMs = epochMillis(now);
        database.db.execute('BEGIN IMMEDIATE');
        try {
          database.db.execute(
            'DELETE FROM wallet_journal_entries WHERE workspace_id = ? AND division = ?',
            [workspaceId, division],
          );
          final insert = database.db.prepare('''
            INSERT INTO wallet_journal_entries (
              workspace_id, division, entry_id, date, ref_type, reason,
              description, first_party_id, second_party_id, amount, balance,
              context_id, context_id_type, tax, tax_receiver_id, synced_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ''');
          try {
            for (final entry in entries.values) {
              insert.execute([
                workspaceId,
                division,
                entry.entryId,
                epochMillis(entry.date),
                entry.refType,
                entry.reason,
                entry.description,
                entry.firstPartyId,
                entry.secondPartyId,
                entry.amount,
                entry.balance,
                entry.contextId,
                entry.contextIdType,
                entry.tax,
                entry.taxReceiverId,
                nowMs,
              ]);
            }
          } finally {
            insert.dispose();
          }
          _markSuccess(
            workspaceId,
            partResource,
            now,
            fetched.expiresAt,
            pagesJson: _encodeEtags(fetched.etags),
            status: 'synced',
          );
          database.db.execute('COMMIT');
        } catch (_) {
          database.db.execute('ROLLBACK');
          rethrow;
        }
        changed = true;
        records += entries.length;
      } on _SyncFailure catch (error) {
        _markError(workspaceId, partResource, error.code, error.message);
        firstErrorCode ??= error.code;
        firstErrorMessage ??= error.message;
      } on HostError catch (error) {
        _markError(workspaceId, partResource, error.code, error.message);
        firstErrorCode ??= error.code;
        firstErrorMessage ??= error.message;
      } on Object catch (error) {
        final message =
            'Unexpected wallet journal sync error (${error.runtimeType})';
        _markError(workspaceId, partResource, 'internal_error', message);
        firstErrorCode ??= 'internal_error';
        firstErrorMessage ??= message;
      }
    }

    final now = _now().toUtc();
    if (firstErrorCode != null) {
      final message = firstErrorMessage ?? 'Wallet journal sync failed';
      _markError(workspaceId, resource, firstErrorCode, message);
      return SyncResourceResult(
        resource: resource,
        status: 'error',
        errorCode: firstErrorCode,
        message: message,
      );
    }
    if (changed) {
      final expiresAt = now.add(defaultCacheTtl);
      _markSuccess(workspaceId, resource, now, expiresAt, status: 'synced');
      return SyncResourceResult(
        resource: resource,
        status: 'synced',
        records: records,
      );
    }
    if (attempted) {
      final expiresAt = now.add(defaultCacheTtl);
      _markSuccess(
        workspaceId,
        resource,
        now,
        expiresAt,
        status: 'not_modified',
      );
      return const SyncResourceResult(
        resource: resource,
        status: 'not_modified',
      );
    }
    return const SyncResourceResult(resource: resource, status: 'skipped');
  }

  Future<SyncResourceResult> _syncWalletTransactions(
    String workspaceId,
    int corporationId,
    bool force,
  ) async {
    const resource = 'wallet_transactions';
    const pageSafetyLimit = 50;
    final now = _now().toUtc();
    final cutoff = now.subtract(const Duration(days: 30));
    final cutoffMs = epochMillis(cutoff);
    var attempted = false;
    var changed = false;
    var records = 0;
    String? firstErrorCode;
    String? firstErrorMessage;

    for (var division = 1; division <= 7; division++) {
      final partResource = 'wallet_transactions:$division';
      final state = _state(workspaceId, partResource);
      if (!force && !_isDue(state)) continue;
      attempted = true;
      try {
        final previousEtag = state?.etags.isNotEmpty == true
            ? state!.etags.first
            : null;
        final latest = await _fetchTransactionPage(
          workspaceId: workspaceId,
          resource: partResource,
          path: '/corporations/$corporationId/wallets/$division/transactions/',
          scope: EveScopes.corporationWallets,
          headers: previousEtag == null
              ? null
              : {'if-none-match': previousEtag},
        );
        if (latest.statusCode == 304) {
          final now = _now().toUtc();
          database.db.execute('BEGIN IMMEDIATE');
          try {
            database.db.execute(
              'DELETE FROM wallet_transactions WHERE workspace_id = ? AND division = ? AND date < ?',
              [workspaceId, division, cutoffMs],
            );
            _markSuccess(
              workspaceId,
              partResource,
              now,
              _expiryFor(latest),
              pagesJson: state?.pagesJson,
              status: 'not_modified',
            );
            database.db.execute('COMMIT');
          } catch (_) {
            database.db.execute('ROLLBACK');
            rethrow;
          }
          continue;
        }
        if (latest.statusCode != 200) _throwForStatus(latest, partResource);
        final latestBody = latest.body;
        if (latestBody is! List) {
          throw const _SyncFailure(
            'invalid_esi_payload',
            'ESI returned a non-list wallet transaction page',
          );
        }

        final existingRows = database.db.select(
          'SELECT transaction_id FROM wallet_transactions WHERE workspace_id = ? AND division = ?',
          [workspaceId, division],
        );
        final existingIds = {
          for (final row in existingRows) row['transaction_id'] as int,
        };
        final entries = <int, _WalletTransactionEntry>{};

        void addPage(List<dynamic> rawList) {
          for (final raw in rawList) {
            if (raw is! Map) continue;
            final transactionId = raw['transaction_id'];
            final dateRaw = raw['date'];
            final typeId = raw['type_id'];
            final quantity = raw['quantity'];
            final unitPrice = raw['unit_price'];
            final clientId = raw['client_id'];
            final locationId = raw['location_id'];
            final isBuy = raw['is_buy'];
            final journalRefId = raw['journal_ref_id'];
            if (transactionId is! int ||
                dateRaw is! String ||
                typeId is! int ||
                quantity is! int ||
                unitPrice is! num ||
                clientId is! int ||
                locationId is! int ||
                isBuy is! bool ||
                journalRefId is! int) {
              continue;
            }
            final date = DateTime.tryParse(dateRaw)?.toUtc();
            if (date == null || date.isBefore(cutoff)) continue;
            entries[transactionId] = _WalletTransactionEntry(
              transactionId: transactionId,
              division: division,
              date: date,
              typeId: typeId,
              quantity: quantity,
              unitPrice: unitPrice.toString(),
              clientId: clientId,
              locationId: locationId,
              isBuy: isBuy,
              journalRefId: journalRefId,
            );
          }
        }

        bool hasKnown(List<dynamic> rawList) {
          for (final raw in rawList) {
            if (raw is Map &&
                raw['transaction_id'] is int &&
                existingIds.contains(raw['transaction_id'] as int)) {
              return true;
            }
          }
          return false;
        }

        bool hasBeforeCutoff(List<dynamic> rawList) {
          for (final raw in rawList) {
            if (raw is! Map || raw['date'] is! String) continue;
            final date = DateTime.tryParse(raw['date'] as String)?.toUtc();
            if (date != null && date.isBefore(cutoff)) return true;
          }
          return false;
        }

        int? lastTransactionId(List<dynamic> rawList) {
          for (final raw in rawList.reversed) {
            if (raw is Map && raw['transaction_id'] is int) {
              return raw['transaction_id'] as int;
            }
          }
          return null;
        }

        addPage(latestBody);
        var stop = existingIds.isNotEmpty && hasKnown(latestBody);
        if (hasBeforeCutoff(latestBody)) stop = true;
        var fromId = lastTransactionId(latestBody);
        if (fromId == null) stop = true;

        var pages = 1;
        while (!stop && fromId != null && pages < pageSafetyLimit) {
          final response = await _fetchTransactionPage(
            workspaceId: workspaceId,
            resource: partResource,
            path:
                '/corporations/$corporationId/wallets/$division/transactions/',
            scope: EveScopes.corporationWallets,
            query: {'from_id': '$fromId'},
          );
          if (response.statusCode != 200) {
            _throwForStatus(response, partResource);
          }
          final body = response.body;
          if (body is! List) {
            throw const _SyncFailure(
              'invalid_esi_payload',
              'ESI returned a non-list wallet transaction page',
            );
          }
          if (body.isEmpty) break;
          addPage(body);
          pages++;
          if (body.length <= 1) stop = true;
          if (hasKnown(body)) stop = true;
          if (hasBeforeCutoff(body)) stop = true;
          final next = lastTransactionId(body);
          if (next == null || next == fromId) stop = true;
          fromId = next;
        }

        final syncedAt = _now().toUtc();
        final syncedAtMs = epochMillis(syncedAt);
        final etag = latest.headers['etag'];
        final pagesJson = etag == null || etag.isEmpty
            ? null
            : _encodeEtags([etag]);
        database.db.execute('BEGIN IMMEDIATE');
        try {
          final upsert = database.db.prepare('''
            INSERT INTO wallet_transactions (
              workspace_id, division, transaction_id, date, type_id, quantity,
              unit_price, client_id, location_id, is_buy, journal_ref_id, synced_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(workspace_id, division, transaction_id) DO UPDATE SET
              date = excluded.date,
              type_id = excluded.type_id,
              quantity = excluded.quantity,
              unit_price = excluded.unit_price,
              client_id = excluded.client_id,
              location_id = excluded.location_id,
              is_buy = excluded.is_buy,
              journal_ref_id = excluded.journal_ref_id,
              synced_at = excluded.synced_at
            ''');
          try {
            for (final entry in entries.values) {
              upsert.execute([
                workspaceId,
                division,
                entry.transactionId,
                epochMillis(entry.date),
                entry.typeId,
                entry.quantity,
                entry.unitPrice,
                entry.clientId,
                entry.locationId,
                entry.isBuy ? 1 : 0,
                entry.journalRefId,
                syncedAtMs,
              ]);
            }
          } finally {
            upsert.dispose();
          }
          database.db.execute(
            'DELETE FROM wallet_transactions WHERE workspace_id = ? AND division = ? AND date < ?',
            [workspaceId, division, cutoffMs],
          );
          _markSuccess(
            workspaceId,
            partResource,
            syncedAt,
            _expiryFor(latest),
            pagesJson: pagesJson,
            status: 'synced',
          );
          database.db.execute('COMMIT');
        } catch (_) {
          database.db.execute('ROLLBACK');
          rethrow;
        }
        changed = true;
        records += entries.length;
      } on _SyncFailure catch (error) {
        _markError(workspaceId, partResource, error.code, error.message);
        firstErrorCode ??= error.code;
        firstErrorMessage ??= error.message;
      } on HostError catch (error) {
        _markError(workspaceId, partResource, error.code, error.message);
        firstErrorCode ??= error.code;
        firstErrorMessage ??= error.message;
      } on Object catch (error) {
        final message =
            'Unexpected wallet transaction sync error (${error.runtimeType})';
        _markError(workspaceId, partResource, 'internal_error', message);
        firstErrorCode ??= 'internal_error';
        firstErrorMessage ??= message;
      }
    }

    final finishedAt = _now().toUtc();
    if (firstErrorCode != null) {
      final message = firstErrorMessage ?? 'Wallet transaction sync failed';
      _markError(workspaceId, resource, firstErrorCode, message);
      return SyncResourceResult(
        resource: resource,
        status: 'error',
        errorCode: firstErrorCode,
        message: message,
      );
    }
    if (changed) {
      await _enrichEntityNames(workspaceId);
      _markSuccess(
        workspaceId,
        resource,
        finishedAt,
        finishedAt.add(defaultCacheTtl),
        status: 'synced',
      );
      return SyncResourceResult(
        resource: resource,
        status: 'synced',
        records: records,
      );
    }
    if (attempted) {
      _markSuccess(
        workspaceId,
        resource,
        finishedAt,
        finishedAt.add(defaultCacheTtl),
        status: 'not_modified',
      );
      return const SyncResourceResult(
        resource: resource,
        status: 'not_modified',
      );
    }
    return const SyncResourceResult(resource: resource, status: 'skipped');
  }

  Future<SyncResourceResult> _syncStructures(
    String workspaceId,
    int corporationId,
    bool force,
  ) async {
    const resource = 'structures';
    final state = _state(workspaceId, resource);
    if (!force && !_isDue(state)) {
      return const SyncResourceResult(resource: resource, status: 'skipped');
    }
    final fetched = await _fetchPaged(
      workspaceId: workspaceId,
      corporationId: corporationId,
      resource: resource,
      path: '/corporations/$corporationId/structures/',
      scope: EveScopes.corporationStructures,
      state: state,
      force: force,
    );
    if (!fetched.changed) {
      await _enrichEntityNames(workspaceId);
      return const SyncResourceResult(
        resource: resource,
        status: 'not_modified',
      );
    }
    final now = _now().toUtc();
    final nowMs = epochMillis(now);
    database.db.execute('BEGIN IMMEDIATE');
    try {
      database.db.execute('DELETE FROM structures WHERE workspace_id = ?', [
        workspaceId,
      ]);
      final insert = database.db.prepare('''
        INSERT INTO structures (
          workspace_id, structure_id, type_id, system_id, name, state,
          fuel_expires, services_json, synced_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''');
      var count = 0;
      try {
        for (final page in fetched.pages) {
          for (final raw in page) {
            if (raw is! Map) continue;
            final structureId = raw['structure_id'];
            final typeId = raw['type_id'];
            final systemId = raw['system_id'];
            final stateValue = raw['state'];
            if (structureId is! int ||
                typeId is! int ||
                systemId is! int ||
                stateValue is! String) {
              continue;
            }
            final fuelExpires = raw['fuel_expires'];
            int? fuelMs;
            if (fuelExpires is String) {
              fuelMs = DateTime.tryParse(fuelExpires)
                  ?.toUtc()
                  .millisecondsSinceEpoch;
            }
            insert.execute([
              workspaceId,
              structureId,
              typeId,
              systemId,
              raw['name'],
              stateValue,
              fuelMs,
              raw['services'] == null ? null : jsonEncode(raw['services']),
              nowMs,
            ]);
            count++;
          }
        }
      } finally {
        insert.dispose();
      }
      _markSuccess(
        workspaceId,
        resource,
        now,
        fetched.expiresAt,
        pagesJson: _encodeEtags(fetched.etags),
        status: 'synced',
      );
      database.db.execute('COMMIT');
      await _enrichEntityNames(workspaceId);
      return SyncResourceResult(
        resource: resource,
        status: 'synced',
        records: count,
      );
    } catch (_) {
      database.db.execute('ROLLBACK');
      rethrow;
    }
  }

  Future<_FetchedObject> _fetchObject({
    required String workspaceId,
    required String resource,
    required String path,
    required String scope,
    required _SyncState? state,
  }) async {
    final authorizationIds = _authorizationIdsFor(workspaceId, scope);
    if (authorizationIds.isEmpty) {
      throw const _SyncFailure(
        'no_data_source',
        'No active EVE authorization has the scope required for this data',
      );
    }
    Object? lastError;
    for (final authorizationId in authorizationIds) {
      final String token;
      try {
        token = await tokens.accessTokenForAuthorization(authorizationId);
      } on Object catch (error) {
        lastError = error;
        continue;
      }
      try {
        return await _fetchObjectWithToken(
          workspaceId: workspaceId,
          resource: resource,
          path: path,
          state: state,
          token: token,
        );
      } on _SyncFailure catch (error) {
        if (!_isSourceAccessFailure(error)) rethrow;
        lastError = error;
      }
    }
    throw lastError ??
        const _SyncFailure(
          'no_data_source',
          'No active EVE authorization could read this data',
        );
  }

  Future<_FetchedObject> _fetchObjectWithToken({
    required String workspaceId,
    required String resource,
    required String path,
    required _SyncState? state,
    required String token,
  }) async {
    final previousEtag = state?.etags.isNotEmpty == true
        ? state!.etags.first
        : null;
    EsiResponse response;
    if (previousEtag != null) {
      response = await _raw(
        'GET',
        path,
        accessToken: token,
        headers: {'if-none-match': previousEtag},
      );
      if (response.statusCode == 304) {
        final expiresAt = _expiryFor(response);
        _markSuccess(
          workspaceId,
          resource,
          _now().toUtc(),
          expiresAt,
          pagesJson: state?.pagesJson,
          status: 'not_modified',
        );
        return _FetchedObject.notModified(expiresAt: expiresAt);
      }
      if (response.statusCode != 200) {
        _throwForStatus(response, resource);
      }
    } else {
      response = await _raw('GET', path, accessToken: token);
      if (response.statusCode != 200) {
        _throwForStatus(response, resource);
      }
    }
    final body = response.body;
    if (body is! Map) {
      throw const _SyncFailure(
        'invalid_esi_payload',
        'ESI returned a non-object response',
      );
    }
    return _FetchedObject.changed(
      body: Map<String, dynamic>.from(body),
      etag: response.headers['etag'],
      expiresAt: _expiryFor(response),
    );
  }

  Future<EsiResponse> _fetchTransactionPage({
    required String workspaceId,
    required String resource,
    required String path,
    required String scope,
    Map<String, String>? query,
    Map<String, String>? headers,
  }) async {
    final authorizationIds = _authorizationIdsFor(workspaceId, scope);
    if (authorizationIds.isEmpty) {
      throw const _SyncFailure(
        'no_data_source',
        'No active EVE authorization has the scope required for this data',
      );
    }
    Object? lastError;
    for (final authorizationId in authorizationIds) {
      final String token;
      try {
        token = await tokens.accessTokenForAuthorization(authorizationId);
      } on Object catch (error) {
        lastError = error;
        continue;
      }
      try {
        final response = await _raw(
          'GET',
          path,
          query: query,
          accessToken: token,
          headers: headers,
        );
        if (response.statusCode != 200 && response.statusCode != 304) {
          _throwForStatus(response, resource);
        }
        return response;
      } on _SyncFailure catch (error) {
        if (!_isSourceAccessFailure(error)) rethrow;
        lastError = error;
      }
    }
    throw lastError ??
        const _SyncFailure(
          'no_data_source',
          'No active EVE authorization could read this data',
        );
  }

  Future<_FetchedPages> _fetchPaged({
    required String workspaceId,
    required int corporationId,
    required String resource,
    required String path,
    required String scope,
    required _SyncState? state,
    required bool force,
  }) async {
    final authorizationIds = _authorizationIdsFor(workspaceId, scope);
    if (authorizationIds.isEmpty) {
      throw const _SyncFailure(
        'no_data_source',
        'No active EVE authorization has the scope required for this data',
      );
    }
    Object? lastError;
    for (final authorizationId in authorizationIds) {
      final String token;
      try {
        token = await tokens.accessTokenForAuthorization(authorizationId);
      } on Object catch (error) {
        lastError = error;
        continue;
      }
      try {
        return await _fetchPagedWithToken(
          workspaceId: workspaceId,
          resource: resource,
          path: path,
          state: state,
          token: token,
        );
      } on _SyncFailure catch (error) {
        if (!_isSourceAccessFailure(error)) rethrow;
        lastError = error;
      }
    }
    throw lastError ??
        const _SyncFailure(
          'no_data_source',
          'No active EVE authorization could read this data',
        );
  }

  Future<_FetchedPages> _fetchPagedWithToken({
    required String workspaceId,
    required String resource,
    required String path,
    required _SyncState? state,
    required String token,
  }) async {
    final previousEtags = state?.etags ?? const <String>[];
    if (previousEtags.isNotEmpty) {
      var allNotModified = true;
      DateTime? expiresAt;
      for (var i = 0; i < previousEtags.length; i++) {
        final response = await _raw(
          'GET',
          path,
          query: {'page': '${i + 1}'},
          accessToken: token,
          headers: {'if-none-match': previousEtags[i]},
        );
        if (response.statusCode == 304) {
          expiresAt = _maxDate(expiresAt, _expiryFor(response));
          if (response.pages != null &&
              response.pages != previousEtags.length) {
            allNotModified = false;
            break;
          }
          continue;
        }
        if (response.statusCode == 200) {
          allNotModified = false;
          break;
        }
        _throwForStatus(response, resource);
      }
      if (allNotModified) {
        _markSuccess(
          workspaceId,
          resource,
          _now().toUtc(),
          expiresAt ?? _now().toUtc().add(defaultCacheTtl),
          pagesJson: state?.pagesJson,
          status: 'not_modified',
        );
        return _FetchedPages.notModified(
          expiresAt: expiresAt ?? _now().toUtc().add(defaultCacheTtl),
        );
      }
    }

    final pages = <List<dynamic>>[];
    final etags = <String>[];
    DateTime? expiresAt;
    var page = 1;
    var totalPages = 1;
    while (true) {
      if (page > 500) {
        throw const _SyncFailure(
          'too_many_pages',
          'ESI response exceeded the page safety limit',
        );
      }
      final response = await _raw(
        'GET',
        path,
        query: {'page': '$page'},
        accessToken: token,
      );
      if (response.statusCode != 200) {
        _throwForStatus(response, resource);
      }
      final body = response.body;
      if (body is! List) {
        throw const _SyncFailure(
          'invalid_esi_payload',
          'ESI returned a non-list page',
        );
      }
      pages.add(body);
      final etag = response.headers['etag'];
      if (etag == null || etag.isEmpty) {
        // Without a per-page validator the next run can still use Expires,
        // but then it must perform a full fetch.
        etags.clear();
      } else if (etags.length == page - 1) {
        etags.add(etag);
      }
      expiresAt = _maxDate(expiresAt, _expiryFor(response));
      if (page == 1) totalPages = response.pages ?? 1;
      if (page >= totalPages) break;
      page++;
    }
    return _FetchedPages.changed(
      pages: pages,
      etags: etags.length == pages.length ? etags : null,
      expiresAt: expiresAt ?? _now().toUtc().add(defaultCacheTtl),
    );
  }

  Future<Map<int, String?>> _loadNames(Iterable<int> ids) async {
    final result = <int, String?>{};
    final list = ids.toList();
    for (var offset = 0; offset < list.length; offset += 500) {
      final chunk = list.sublist(
        offset,
        offset + 500 > list.length ? list.length : offset + 500,
      );
      try {
        final response = await _raw(
          'POST',
          '/universe/names/',
          jsonBody: chunk,
        );
        if (response.statusCode != 200 || response.body is! List) continue;
        for (final raw in response.body as List) {
          if (raw is Map && raw['id'] is int && raw['name'] is String) {
            result[raw['id'] as int] = raw['name'] as String;
          }
        }
      } on Object {
        // Names are enrichment. The member snapshot can still be valid while
        // retaining a previous name or showing the character id.
      }
    }
    return result;
  }

  /// Resolves and caches display names for assets and structures.
  ///
  /// ESI's names endpoint also omits some ids (for example player-owned
  /// structures or item locations). A successful response caches those misses
  /// so every sync does not keep asking for the same ids. Enrichment failures
  /// never invalidate an already committed snapshot.
  Future<void> _enrichEntityNames(String workspaceId) async {
    final typeIds = _typeNameIds(workspaceId);
    try {
      await _resolveMissingNames(_baseNameIds(workspaceId), typeIds: typeIds);
    } on Object {
      // Names are an enrichment. Keep the asset snapshot valid even if the
      // cache table or the public names endpoint is temporarily unavailable.
    }
    try {
      await _resolveStationSystems(workspaceId);
    } on Object {
      // Station metadata is an enrichment too.
    }
    try {
      final extra = <int>{};
      final rows = database.db.select(
        '''
        SELECT DISTINCT us.solar_system_id AS system_id, us.type_id AS type_id
        FROM assets a
        JOIN universe_stations us ON us.station_id = a.location_id
        WHERE a.workspace_id = ?
        ''',
        [workspaceId],
      );
      for (final row in rows) {
        final systemId = row['system_id'];
        if (systemId is int) extra.add(systemId);
        final typeId = row['type_id'];
        if (typeId is int) extra.add(typeId);
      }
      await _resolveMissingNames(
        extra,
        typeIds: {
          ...typeIds,
          for (final row in rows)
            if (row['type_id'] is int) row['type_id'] as int,
        },
      );
    } on Object {
      // System/station type names are optional UI labels.
    }
  }

  /// Ids that are known inventory type ids in this workspace. Localized type
  /// names may only be used for these ids; character/station ids must always
  /// be resolved through ESI even if their numeric value collides with a type.
  Set<int> _typeNameIds(String workspaceId) {
    final ids = <int>{};
    for (final table in const ['assets', 'structures', 'wallet_transactions']) {
      for (final row in database.db.select(
        'SELECT DISTINCT type_id FROM $table WHERE workspace_id = ?',
        [workspaceId],
      )) {
        final id = row['type_id'];
        if (id is int) ids.add(id);
      }
    }
    for (final row in database.db.select(
      '''
      SELECT DISTINCT us.type_id AS type_id
      FROM assets a
      JOIN universe_stations us ON us.station_id = a.location_id
      WHERE a.workspace_id = ?
      ''',
      [workspaceId],
    )) {
      final id = row['type_id'];
      if (id is int) ids.add(id);
    }
    return ids;
  }

  Set<int> _baseNameIds(String workspaceId) {
    final needed = <int>{};
    final rows = database.db.select(
      'SELECT DISTINCT type_id, location_id FROM assets WHERE workspace_id = ?',
      [workspaceId],
    );
    for (final row in rows) {
      needed.add(row['type_id'] as int);
      needed.add(row['location_id'] as int);
    }
    final structureRows = database.db.select(
      'SELECT DISTINCT type_id, system_id FROM structures WHERE workspace_id = ?',
      [workspaceId],
    );
    for (final row in structureRows) {
      needed.add(row['type_id'] as int);
      needed.add(row['system_id'] as int);
    }
    final transactionRows = database.db.select(
      'SELECT DISTINCT type_id, location_id, client_id FROM wallet_transactions WHERE workspace_id = ?',
      [workspaceId],
    );
    for (final row in transactionRows) {
      needed.add(row['type_id'] as int);
      needed.add(row['location_id'] as int);
      needed.add(row['client_id'] as int);
    }
    return needed;
  }

  Future<void> _resolveMissingNames(
    Set<int> needed, {
    Set<int> typeIds = const <int>{},
  }) async {
    if (needed.isEmpty) return;
    final cached = {
      for (final row in database.db.select('SELECT id FROM universe_names'))
        row['id'] as int,
    };
    final missing = needed.difference(cached).toList()..sort();
    if (missing.isEmpty) return;

    // The ESI names endpoint only accepts signed 32-bit integer ids. Asset
    // locations inside player-owned structures (and a few other ids) exceed
    // that range and make the whole batch fail with HTTP 400, which used to
    // discard the names of every valid id in the same sync. Resolve the valid
    // ids and cache out-of-range ids as unresolved misses instead.
    const maxNameId = 2147483647;
    final resolvable = [
      for (final id in missing)
        if (id > 0 && id <= maxNameId) id,
    ];
    final outOfRange = [
      for (final id in missing)
        if (id <= 0 || id > maxNameId) id,
    ];
    // Inventory type names are bundled in the app/host catalog, so resolve
    // them locally without depending on the public names endpoint.
    final localNames = typeIds.isEmpty
        ? const <int, String>{}
        : LocalizedCatalog.instance.englishNames(
            resolvable.where(typeIds.contains),
          );
    final remaining = [
      for (final id in resolvable)
        if (!localNames.containsKey(id)) id,
    ];
    final resolved = remaining.isEmpty
        ? <int, _NameEntry>{}
        : await _loadNameEntries(remaining);
    if (resolved == null && localNames.isEmpty && outOfRange.isEmpty) return;
    final nowMs = epochMillis(_now().toUtc());
    database.db.execute('BEGIN IMMEDIATE');
    try {
      final insert = database.db.prepare(
        'INSERT OR REPLACE INTO universe_names (id, name, category, resolved_at) VALUES (?, ?, ?, ?)',
      );
      try {
        for (final entry in localNames.entries) {
          insert.execute([entry.key, entry.value, 'type', nowMs]);
        }
        if (resolved != null) {
          for (final id in remaining) {
            final entry = resolved[id];
            insert.execute([id, entry?.name, entry?.category, nowMs]);
          }
        }
        for (final id in outOfRange) {
          insert.execute([id, null, null, nowMs]);
        }
      } finally {
        insert.dispose();
      }
      database.db.execute('COMMIT');
    } catch (_) {
      database.db.execute('ROLLBACK');
      rethrow;
    }
  }

  /// Resolves station solar systems and station type ids for asset locations
  /// whose ESI name is known to be a station. Public station metadata is
  /// cached once so every asset can be grouped by solar system and office.
  Future<void> _resolveStationSystems(String workspaceId) async {
    final rows = database.db.select(
      '''
      SELECT DISTINCT a.location_id AS id
      FROM assets a
      JOIN universe_names n
        ON n.id = a.location_id AND n.category = 'station'
      LEFT JOIN universe_stations us ON us.station_id = a.location_id
      WHERE a.workspace_id = ? AND us.station_id IS NULL
      ORDER BY a.location_id ASC
      LIMIT 200
      ''',
      [workspaceId],
    );
    if (rows.isEmpty) return;
    final nowMs = epochMillis(_now().toUtc());
    for (final row in rows) {
      final id = row['id'] as int;
      try {
        final response = await _raw('GET', '/universe/stations/$id/');
        if (response.statusCode != 200 || response.body is! Map) continue;
        final body = response.body as Map;
        final systemId = body['solar_system_id'];
        if (systemId is! int || systemId <= 0) continue;
        final typeId = body['type_id'];
        database.db.execute(
          'INSERT OR REPLACE INTO universe_stations (station_id, solar_system_id, type_id, resolved_at) VALUES (?, ?, ?, ?)',
          [id, systemId, typeId is int ? typeId : null, nowMs],
        );
      } on Object {
        // Leave the station uncached so a later sync retries it.
      }
    }
  }

  Future<Map<int, _NameEntry>?> _loadNameEntries(Iterable<int> ids) async {
    final list = ids.toList()..sort();
    final result = <int, _NameEntry>{};
    for (var offset = 0; offset < list.length; offset += 500) {
      final chunk = list.sublist(
        offset,
        offset + 500 > list.length ? list.length : offset + 500,
      );
      try {
        final response = await _raw(
          'POST',
          '/universe/names/',
          jsonBody: chunk,
        );
        if (response.statusCode != 200 || response.body is! List) return null;
        for (final raw in response.body as List) {
          if (raw is Map && raw['id'] is int && raw['name'] is String) {
            result[raw['id'] as int] = _NameEntry(
              name: raw['name'] as String,
              category: raw['category'] is String
                  ? raw['category'] as String
                  : null,
            );
          }
        }
      } on Object {
        return null;
      }
    }
    return result;
  }

  List<String> _roleFields(
    Map<dynamic, dynamic> raw, {
    required bool grantable,
  }) {
    final fields = grantable
        ? const [
            'grantable_roles',
            'grantable_roles_at_base',
            'grantable_roles_at_hq',
            'grantable_roles_at_other',
          ]
        : const ['roles', 'roles_at_base', 'roles_at_hq', 'roles_at_other'];
    final roles = <String>{};
    for (final field in fields) {
      final value = raw[field];
      if (value is List) roles.addAll(value.whereType<String>());
    }
    return roles.toList()..sort();
  }

  Future<EsiResponse> _raw(
    String method,
    String path, {
    Map<String, String>? query,
    String? accessToken,
    Map<String, String>? headers,
    Object? jsonBody,
  }) async {
    try {
      return await esi.request(
        method,
        path,
        query: query,
        accessToken: accessToken,
        headers: headers,
        jsonBody: jsonBody,
      );
    } on Object catch (error) {
      throw _SyncFailure(
        'network_error',
        'ESI request failed: ${error.runtimeType}',
      );
    }
  }

  void _throwForStatus(EsiResponse response, String resource) {
    final status = response.statusCode;
    if (status == 420 || status == 429) {
      throw _SyncFailure(
        'esi_rate_limited',
        'ESI rate limit reached for $resource',
      );
    }
    if (status == 403) {
      throw _SyncFailure(
        'esi_forbidden',
        'The selected EVE authorization lacks the game role for $resource',
      );
    }
    if (status == 401) {
      throw _SyncFailure(
        'esi_unauthorized',
        'ESI rejected the current EVE authorization',
      );
    }
    throw _SyncFailure(
      'esi_http_$status',
      'ESI returned HTTP $status for $resource',
    );
  }

  DateTime _expiryFor(EsiResponse response) {
    final now = _now().toUtc();
    final raw = response.headers['expires'];
    if (raw != null) {
      try {
        final parsed = HttpDate.parse(raw).toUtc();
        if (parsed.isAfter(now)) return parsed;
      } on Object {
        // Fall through to the conservative local TTL.
      }
    }
    final ttl = int.tryParse(response.headers['x-client-cache-ttl'] ?? '');
    if (ttl != null && ttl > 0) {
      return now.add(Duration(seconds: ttl));
    }
    return now.add(defaultCacheTtl);
  }

  DateTime? _maxDate(DateTime? a, DateTime b) =>
      a == null || b.isAfter(a) ? b : a;

  _SyncState? _state(String workspaceId, String resource) {
    final rows = database.db.select(
      '''
      SELECT pages_json, expires_at, last_success_at
      FROM esi_sync_state WHERE workspace_id = ? AND resource = ?
      ''',
      [workspaceId, resource],
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    return _SyncState(
      pagesJson: row['pages_json'] as String?,
      etags: _decodeEtags(row['pages_json'] as String?),
      expiresAt: row['expires_at'] == null
          ? null
          : fromEpochMillis(row['expires_at'] as int),
      lastSuccessAt: row['last_success_at'] == null
          ? null
          : fromEpochMillis(row['last_success_at'] as int),
    );
  }

  bool _isDue(_SyncState? state) {
    if (state == null || state.expiresAt == null) return true;
    return !_now().toUtc().isBefore(state.expiresAt!);
  }

  List<String> _authorizationIdsFor(String workspaceId, String scope) {
    final rows = database.db.select(
      '''
      SELECT id, scopes_json FROM eve_authorizations
      WHERE workspace_id = ? AND status = 'active'
      ORDER BY created_at ASC, rowid ASC
      ''',
      [workspaceId],
    );
    final ids = <String>[];
    for (final row in rows) {
      try {
        final decoded = jsonDecode(row['scopes_json'] as String);
        if (decoded is List && decoded.whereType<String>().contains(scope)) {
          ids.add(row['id'] as String);
        }
      } on Object {
        continue;
      }
    }
    return ids;
  }

  bool _isSourceAccessFailure(_SyncFailure error) =>
      error.code == 'esi_forbidden' || error.code == 'esi_unauthorized';

  int _memberCount(String workspaceId) =>
      (database.db.select(
            'SELECT COUNT(*) AS c FROM members WHERE workspace_id = ? AND is_active = 1',
            [workspaceId],
          ).first['c']
          as int);

  int _assetCount(String workspaceId) =>
      (database.db.select(
            'SELECT COUNT(*) AS c FROM assets WHERE workspace_id = ?',
            [workspaceId],
          ).first['c']
          as int);

  void _markSuccess(
    String workspaceId,
    String resource,
    DateTime now,
    DateTime expiresAt, {
    String? pagesJson,
    required String status,
  }) {
    database.db.execute(
      '''
      INSERT INTO esi_sync_state (
        workspace_id, resource, pages_json, expires_at, last_attempt_at,
        last_success_at, last_status
      ) VALUES (?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(workspace_id, resource) DO UPDATE SET
        pages_json = excluded.pages_json,
        expires_at = excluded.expires_at,
        last_attempt_at = excluded.last_attempt_at,
        last_success_at = excluded.last_success_at,
        last_status = excluded.last_status,
        last_error_code = NULL,
        last_error_at = NULL,
        last_error_message = NULL
      ''',
      [
        workspaceId,
        resource,
        pagesJson,
        epochMillis(expiresAt),
        epochMillis(now),
        epochMillis(now),
        status,
      ],
    );
  }

  void _markError(
    String workspaceId,
    String resource,
    String code,
    String message,
  ) {
    final now = _now().toUtc();
    final next = now.add(errorBackoff);
    database.db.execute(
      '''
      INSERT INTO esi_sync_state (
        workspace_id, resource, expires_at, last_attempt_at, last_status,
        last_error_code, last_error_at, last_error_message
      ) VALUES (?, ?, ?, ?, 'error', ?, ?, ?)
      ON CONFLICT(workspace_id, resource) DO UPDATE SET
        expires_at = excluded.expires_at,
        last_attempt_at = excluded.last_attempt_at,
        last_status = 'error',
        last_error_code = excluded.last_error_code,
        last_error_at = excluded.last_error_at,
        last_error_message = excluded.last_error_message
      ''',
      [
        workspaceId,
        resource,
        epochMillis(next),
        epochMillis(now),
        code,
        epochMillis(now),
        message,
      ],
    );
  }

  String? _encodeEtags(List<String>? etags) =>
      etags == null ? null : jsonEncode(etags);

  List<String> _decodeEtags(String? raw) {
    if (raw == null) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) return decoded.whereType<String>().toList();
    } on FormatException {
      // Treat corrupt cache metadata as no cache.
    }
    return const [];
  }

  void _insertMemberEvent(
    String workspaceId,
    int characterId,
    String type,
    Map<String, Object?>? metadata,
    int nowMs,
  ) {
    database.db.execute(
      '''
      INSERT INTO member_events (
        id, workspace_id, character_id, event_type, detected_at, metadata_json
      ) VALUES (?, ?, ?, ?, ?, ?)
      ''',
      [
        randomToken(bytes: 16),
        workspaceId,
        characterId,
        type,
        nowMs,
        metadata == null ? null : jsonEncode(metadata),
      ],
    );
  }

  void _insertAssetEvent(
    String workspaceId,
    int itemId,
    int? typeId,
    String type,
    Map<String, Object?>? metadata,
    int nowMs,
  ) {
    database.db.execute(
      '''
      INSERT INTO asset_events (
        id, workspace_id, item_id, type_id, event_type, detected_at, metadata_json
      ) VALUES (?, ?, ?, ?, ?, ?, ?)
      ''',
      [
        randomToken(bytes: 16),
        workspaceId,
        itemId,
        typeId,
        type,
        nowMs,
        metadata == null ? null : jsonEncode(metadata),
      ],
    );
  }
}

class _SyncState {
  const _SyncState({
    required this.pagesJson,
    required this.etags,
    required this.expiresAt,
    required this.lastSuccessAt,
  });

  final String? pagesJson;
  final List<String> etags;
  final DateTime? expiresAt;
  final DateTime? lastSuccessAt;
}

class _WalletJournalEntry {
  const _WalletJournalEntry({
    required this.entryId,
    required this.division,
    required this.date,
    required this.refType,
    required this.reason,
    required this.description,
    required this.firstPartyId,
    required this.secondPartyId,
    required this.amount,
    required this.balance,
    required this.contextId,
    required this.contextIdType,
    required this.tax,
    required this.taxReceiverId,
  });

  final int entryId;
  final int division;
  final DateTime date;
  final String refType;
  final String? reason;
  final String description;
  final int? firstPartyId;
  final int? secondPartyId;
  final String? amount;
  final String? balance;
  final int? contextId;
  final String? contextIdType;
  final String? tax;
  final int? taxReceiverId;
}

class _WalletTransactionEntry {
  const _WalletTransactionEntry({
    required this.transactionId,
    required this.division,
    required this.date,
    required this.typeId,
    required this.quantity,
    required this.unitPrice,
    required this.clientId,
    required this.locationId,
    required this.isBuy,
    required this.journalRefId,
  });

  final int transactionId;
  final int division;
  final DateTime date;
  final int typeId;
  final int quantity;
  final String unitPrice;
  final int clientId;
  final int locationId;
  final bool isBuy;
  final int journalRefId;
}

class _FetchedPages {
  const _FetchedPages.changed({
    required this.pages,
    required this.etags,
    required this.expiresAt,
  }) : changed = true,
       pagesJson = null;

  const _FetchedPages.notModified({required this.expiresAt})
    : changed = false,
      pages = const [],
      etags = null,
      pagesJson = null;

  final bool changed;
  final List<List<dynamic>> pages;
  final List<String>? etags;
  final String? pagesJson;
  final DateTime expiresAt;
}

class _FetchedObject {
  const _FetchedObject.changed({
    required this.body,
    required this.etag,
    required this.expiresAt,
  }) : changed = true;

  const _FetchedObject.notModified({required this.expiresAt})
    : changed = false,
      body = const <String, dynamic>{},
      etag = null;

  final bool changed;
  final Map<String, dynamic> body;
  final String? etag;
  final DateTime expiresAt;
}

class _SyncFailure implements Exception {
  const _SyncFailure(this.code, this.message);

  final String code;
  final String message;
}

class _NameEntry {
  const _NameEntry({required this.name, required this.category});

  final String name;
  final String? category;
}

class _MemberRoleSnapshot {
  const _MemberRoleSnapshot({
    required this.roles,
    required this.grantableRoles,
  });

  final List<String> roles;
  final List<String> grantableRoles;
}

class _TitleSnapshot {
  const _TitleSnapshot({
    required this.name,
    required this.roles,
    required this.grantableRoles,
  });

  final String name;
  final List<String> roles;
  final List<String> grantableRoles;
}

class _DivisionSnapshot {
  const _DivisionSnapshot({
    required this.kind,
    required this.division,
    required this.name,
  });

  final String kind;
  final int division;
  final String name;
}
