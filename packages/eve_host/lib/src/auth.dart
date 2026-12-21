import 'dart:convert';
import 'dart:math';

import 'package:eve_core/eve_core.dart';

import 'database.dart';
import 'errors.dart';
import 'sessions.dart';
import 'util.dart';

class HostCharacterSummary {
  const HostCharacterSummary({
    required this.characterId,
    required this.name,
    required this.corporationId,
    required this.roles,
    required this.rolesSyncedAt,
  });

  final int characterId;
  final String name;
  final int corporationId;
  final Set<String> roles;
  final DateTime rolesSyncedAt;

  Map<String, Object?> toJson() => {
    'characterId': characterId.toString(),
    'name': name,
    'corporationId': corporationId.toString(),
    'roles': roles.toList()..sort(),
    'rolesSyncedAt': rolesSyncedAt.toIso8601String(),
  };
}

class HostWorkspaceSummary {
  const HostWorkspaceSummary({
    required this.id,
    required this.corporationId,
    required this.name,
    required this.isAdmin,
  });

  final String id;
  final int corporationId;
  final String name;
  final bool isAdmin;

  Map<String, Object?> toJson() => {
    'id': id,
    'corporationId': corporationId.toString(),
    'name': name,
    'isAdmin': isAdmin,
  };
}

class HostProfile {
  const HostProfile({
    required this.accountId,
    required this.activeCharacterId,
    required this.characters,
    required this.workspaces,
  });

  final String accountId;
  final int activeCharacterId;
  final List<HostCharacterSummary> characters;
  final List<HostWorkspaceSummary> workspaces;

  Map<String, Object?> toJson() => {
    'accountId': accountId,
    'activeCharacterId': activeCharacterId.toString(),
    'characters': characters.map((c) => c.toJson()).toList(),
    'workspaces': workspaces.map((w) => w.toJson()).toList(),
  };
}

class HostLoginResult {
  const HostLoginResult({required this.tokens, required this.profile});

  final HostSessionTokens tokens;
  final HostProfile profile;
}

/// EVE login proof -> account -> host session.
///
/// EVE access tokens are accepted only after JWT validation and are never
/// stored. The host creates an account per EVE character for the first version;
/// workspace access is granted separately through invitations.
class AuthService {
  AuthService(
    this.database, {
    required this.verifier,
    required this.esi,
    required this.sessions,
    Random? random,
    DateTime Function()? now,
  }) : _random = random ?? Random.secure(),
       _now = now ?? DateTime.now;

  final HostDatabase database;
  final EveTokenVerifier verifier;
  final EsiGateway esi;
  final SessionService sessions;
  final Random _random;
  final DateTime Function() _now;

  Future<HostLoginResult> loginWithEve(
    String eveAccessToken, {
    String? deviceName,
  }) async {
    final EveTokenClaims claims;
    try {
      claims = await verifier.validate(eveAccessToken);
    } on EveTokenException catch (error) {
      throw HostError(401, error.code, 'EVE login proof is invalid');
    } on Object {
      throw const HostError(
        401,
        'invalid_eve_token',
        'EVE login proof is invalid',
      );
    }

    if (!claims.hasScope(EveScopes.corporationRoles)) {
      throw const HostError(
        403,
        'missing_role_scope',
        'EVE login must include the corporation role scope',
      );
    }

    final EveCharacterDetails character;
    final EveCorporationDetails corporation;
    try {
      character = await esi.getCharacter(claims.characterId);
      corporation = await esi.getCorporation(character.corporationId);
    } on EsiApiException catch (error) {
      throw HostError(502, 'esi_unavailable', error.message);
    }

    EveCharacterRoles roles;
    try {
      roles = await esi.getCharacterRoles(
        claims.characterId,
        accessToken: eveAccessToken,
      );
    } on EsiApiException catch (error) {
      if (error.statusCode == 403 || error.statusCode == 404) {
        roles = EveCharacterRoles(
          roles: const [],
          rolesAtBase: const [],
          rolesAtHq: const [],
          rolesAtOther: const [],
        );
      } else {
        throw HostError(502, 'esi_unavailable', error.message);
      }
    }

    final now = _now().toUtc();
    final nowMs = epochMillis(now);
    final rolesJson = jsonEncode(roles.allRoles.toList()..sort());

    late String accountId;
    database.db.execute('BEGIN IMMEDIATE');
    try {
      database.db.execute(
        '''
        INSERT INTO characters (
          character_id, name, corporation_id, roles_json, roles_synced_at, updated_at
        ) VALUES (?, ?, ?, ?, ?, ?)
        ON CONFLICT(character_id) DO UPDATE SET
          name = excluded.name,
          corporation_id = excluded.corporation_id,
          roles_json = excluded.roles_json,
          roles_synced_at = excluded.roles_synced_at,
          updated_at = excluded.updated_at
        ''',
        [
          character.id,
          character.name,
          character.corporationId,
          rolesJson,
          nowMs,
          nowMs,
        ],
      );
      database.db.execute(
        '''
        INSERT INTO corporations (corporation_id, name, ticker, ceo_id, created_at)
        VALUES (?, ?, ?, ?, ?)
        ON CONFLICT(corporation_id) DO UPDATE SET
          name = excluded.name, ticker = excluded.ticker, ceo_id = excluded.ceo_id
        ''',
        [
          corporation.id,
          corporation.name,
          corporation.ticker,
          corporation.ceoId,
          nowMs,
        ],
      );

      final existing = database.db.select(
        'SELECT account_id FROM account_characters WHERE character_id = ?',
        [character.id],
      );
      if (existing.isEmpty) {
        accountId = randomToken(bytes: 18, random: _random);
        database.db.execute(
          'INSERT INTO accounts (id, created_at) VALUES (?, ?)',
          [accountId, nowMs],
        );
        database.db.execute(
          'INSERT INTO account_characters (account_id, character_id, linked_at) VALUES (?, ?, ?)',
          [accountId, character.id, nowMs],
        );
      } else {
        accountId = existing.first['account_id'] as String;
      }
      database.db.execute('COMMIT');
    } catch (_) {
      database.db.execute('ROLLBACK');
      rethrow;
    }

    final tokens = sessions.create(
      accountId: accountId,
      activeCharacterId: character.id,
      deviceName: deviceName,
    );
    final profile = this.profile(accountId, character.id);
    return HostLoginResult(tokens: tokens, profile: profile);
  }

  HostProfile profile(String accountId, int activeCharacterId) {
    final accountRows = database.db.select(
      'SELECT id FROM accounts WHERE id = ?',
      [accountId],
    );
    if (accountRows.isEmpty) {
      throw const HostError(404, 'account_not_found', 'Account not found');
    }

    final characterRows = database.db.select(
      '''
      SELECT c.character_id, c.name, c.corporation_id, c.roles_json, c.roles_synced_at
      FROM characters c
      JOIN account_characters ac ON ac.character_id = c.character_id
      WHERE ac.account_id = ?
      ORDER BY ac.linked_at ASC
      ''',
      [accountId],
    );
    final characters = [
      for (final row in characterRows)
        HostCharacterSummary(
          characterId: row['character_id'] as int,
          name: row['name'] as String,
          corporationId: row['corporation_id'] as int,
          roles: _decodeRoles(row['roles_json'] as String),
          rolesSyncedAt: fromEpochMillis(row['roles_synced_at'] as int),
        ),
    ];

    final workspaceRows = database.db.select(
      '''
      SELECT w.id, w.corporation_id, w.name, m.is_admin
      FROM workspace_memberships m
      JOIN workspaces w ON w.id = m.workspace_id
      WHERE m.account_id = ?
      ORDER BY w.created_at ASC
      ''',
      [accountId],
    );
    final workspaces = [
      for (final row in workspaceRows)
        HostWorkspaceSummary(
          id: row['id'] as String,
          corporationId: row['corporation_id'] as int,
          name: row['name'] as String,
          isAdmin: (row['is_admin'] as int) == 1,
        ),
    ];

    return HostProfile(
      accountId: accountId,
      activeCharacterId: activeCharacterId,
      characters: characters,
      workspaces: workspaces,
    );
  }
}

Set<String> _decodeRoles(String raw) {
  try {
    final decoded = jsonDecode(raw);
    return decoded is List ? decoded.whereType<String>().toSet() : {};
  } on FormatException {
    return {};
  }
}
