import 'dart:convert';
import 'dart:math';

import 'package:eve_core/eve_core.dart';

import 'database.dart';
import 'errors.dart';
import 'token_cipher.dart';
import 'util.dart';

class HostAuthorizationSummary {
  const HostAuthorizationSummary({
    required this.id,
    required this.workspaceId,
    required this.accountId,
    required this.characterId,
    required this.scopes,
    required this.status,
    required this.accessExpiresAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String workspaceId;
  final String accountId;
  final int characterId;
  final Set<String> scopes;
  final String status;
  final DateTime? accessExpiresAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  Map<String, Object?> toJson() => {
    'id': id,
    'workspaceId': workspaceId,
    'accountId': accountId,
    'characterId': characterId.toString(),
    'scopes': scopes.toList()..sort(),
    'status': status,
    'accessExpiresAt': accessExpiresAt?.toIso8601String(),
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
  };
}

/// Resolves an authorization id to a valid ESI access token, refreshing it if
/// necessary. Implementations must never hand refresh tokens to callers.
abstract interface class EveAccessTokenProvider {
  Future<String> accessTokenForAuthorization(String authorizationId);
}

/// Stores an EVE character's data-scope grant for a workspace.
///
/// The host never gives these tokens to clients. The access and refresh tokens
/// are encrypted at rest, and a character can be a data source for a workspace
/// only while belonging to that workspace's corporation.
class AuthorizationService implements EveAccessTokenProvider {
  AuthorizationService(
    this.database, {
    required this.clientId,
    required this.verifier,
    required EveOAuthClient oauth,
    required TokenCipher cipher,
    Random? random,
    DateTime Function()? now,
  }) : _oauth = oauth,
       _cipher = cipher,
       _random = random ?? Random.secure(),
       _now = now ?? DateTime.now;

  final HostDatabase database;
  final String clientId;
  final EveTokenVerifier verifier;
  final EveOAuthClient _oauth;
  final TokenCipher _cipher;
  final Random _random;
  final DateTime Function() _now;

  static final Set<String> _dataScopes = {
    EveScopes.corporationMembership,
    EveScopes.corporationTitles,
    EveScopes.corporationDivisions,
    EveScopes.corporationAssets,
    EveScopes.corporationWallets,
    EveScopes.corporationStructures,
  };

  Future<HostAuthorizationSummary> authorize({
    required String accountId,
    required int activeCharacterId,
    required String workspaceId,
    required String eveAccessToken,
    required String eveRefreshToken,
  }) async {
    final EveTokenClaims claims;
    try {
      claims = await verifier.validate(eveAccessToken);
    } on EveTokenException catch (error) {
      throw HostError(401, error.code, 'EVE data authorization is invalid');
    } on Object {
      throw const HostError(
        401,
        'invalid_eve_token',
        'EVE data authorization is invalid',
      );
    }

    if (claims.characterId != activeCharacterId) {
      throw const HostError(
        400,
        'character_mismatch',
        'The EVE authorization does not belong to the active character',
      );
    }
    if (!claims.scopes.any(_dataScopes.contains)) {
      throw const HostError(
        403,
        'missing_data_scope',
        'The EVE authorization has no data scopes',
      );
    }
    if (eveRefreshToken.isEmpty) {
      throw const HostError(
        400,
        'missing_refresh_token',
        'A refresh token is required for a data source',
      );
    }

    final workspaceRows = database.db.select(
      'SELECT corporation_id FROM workspaces WHERE id = ?',
      [workspaceId],
    );
    if (workspaceRows.isEmpty) {
      throw const HostError(404, 'workspace_not_found', 'Workspace not found');
    }
    final corporationId = workspaceRows.first['corporation_id'] as int;
    final membershipRows = database.db.select(
      'SELECT 1 FROM workspace_memberships WHERE workspace_id = ? AND account_id = ?',
      [workspaceId, accountId],
    );
    if (membershipRows.isEmpty) {
      throw const HostError(404, 'workspace_not_found', 'Workspace not found');
    }
    final characterRows = database.db.select(
      'SELECT corporation_id FROM characters WHERE character_id = ?',
      [activeCharacterId],
    );
    if (characterRows.isEmpty) {
      throw const HostError(404, 'character_not_found', 'Character not found');
    }
    if ((characterRows.first['corporation_id'] as int) != corporationId) {
      throw const HostError(
        403,
        'not_corporation_member',
        'This character is not a member of the workspace corporation',
      );
    }

    final now = _now().toUtc();
    final refreshCiphertext = await _cipher.encrypt(eveRefreshToken);
    final accessCiphertext = await _cipher.encrypt(eveAccessToken);
    final existing = database.db.select(
      'SELECT id FROM eve_authorizations WHERE workspace_id = ? AND character_id = ?',
      [workspaceId, activeCharacterId],
    );
    final id = existing.isEmpty
        ? randomToken(bytes: 18, random: _random)
        : existing.first['id'] as String;
    database.db.execute(
      '''
      INSERT INTO eve_authorizations (
        id, workspace_id, account_id, character_id, scopes_json,
        refresh_token_ciphertext, access_token_ciphertext, access_expires_at,
        status, created_at, updated_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, 'active', ?, ?)
      ON CONFLICT(workspace_id, character_id) DO UPDATE SET
        scopes_json = excluded.scopes_json,
        refresh_token_ciphertext = excluded.refresh_token_ciphertext,
        access_token_ciphertext = excluded.access_token_ciphertext,
        access_expires_at = excluded.access_expires_at,
        status = 'active',
        updated_at = excluded.updated_at
      ''',
      [
        id,
        workspaceId,
        accountId,
        activeCharacterId,
        jsonEncode(claims.scopes.toList()..sort()),
        refreshCiphertext,
        accessCiphertext,
        epochMillis(claims.expiresAt),
        epochMillis(now),
        epochMillis(now),
      ],
    );
    _audit(
      workspaceId: workspaceId,
      accountId: accountId,
      action: 'authorization.upsert',
      targetType: 'character',
      targetId: activeCharacterId.toString(),
      metadata: {'scopes': claims.scopes.toList()..sort()},
    );
    return HostAuthorizationSummary(
      id: id,
      workspaceId: workspaceId,
      accountId: accountId,
      characterId: activeCharacterId,
      scopes: claims.scopes,
      status: 'active',
      accessExpiresAt: claims.expiresAt,
      createdAt: now,
      updatedAt: now,
    );
  }

  List<HostAuthorizationSummary> list({
    required String accountId,
    required int activeCharacterId,
    required String workspaceId,
  }) {
    _requireAdmin(workspaceId, accountId);
    final rows = database.db.select(
      '''
      SELECT id, workspace_id, account_id, character_id, scopes_json, status,
             access_expires_at, created_at, updated_at
      FROM eve_authorizations
      WHERE workspace_id = ?
      ORDER BY created_at ASC
      ''',
      [workspaceId],
    );
    return [
      for (final row in rows)
        HostAuthorizationSummary(
          id: row['id'] as String,
          workspaceId: row['workspace_id'] as String,
          accountId: row['account_id'] as String,
          characterId: row['character_id'] as int,
          scopes: _decodeScopes(row['scopes_json'] as String),
          status: row['status'] as String,
          accessExpiresAt: row['access_expires_at'] == null
              ? null
              : fromEpochMillis(row['access_expires_at'] as int),
          createdAt: fromEpochMillis(row['created_at'] as int),
          updatedAt: fromEpochMillis(row['updated_at'] as int),
        ),
    ];
  }

  void revoke({
    required String accountId,
    required int activeCharacterId,
    required String workspaceId,
    required String authorizationId,
  }) {
    _requireAdmin(workspaceId, accountId);
    final rows = database.db.select(
      'SELECT character_id FROM eve_authorizations WHERE id = ? AND workspace_id = ?',
      [authorizationId, workspaceId],
    );
    if (rows.isEmpty) {
      throw const HostError(
        404,
        'authorization_not_found',
        'Authorization not found',
      );
    }
    database.db.execute(
      'DELETE FROM eve_authorizations WHERE id = ? AND workspace_id = ?',
      [authorizationId, workspaceId],
    );
    _audit(
      workspaceId: workspaceId,
      accountId: accountId,
      action: 'authorization.revoke',
      targetType: 'character',
      targetId: rows.first['character_id'].toString(),
    );
  }

  @override
  Future<String> accessTokenForAuthorization(String authorizationId) async {
    final rows = database.db.select(
      '''
      SELECT refresh_token_ciphertext, access_token_ciphertext, access_expires_at, status
      FROM eve_authorizations WHERE id = ?
      ''',
      [authorizationId],
    );
    if (rows.isEmpty) {
      throw const HostError(
        404,
        'authorization_not_found',
        'Authorization not found',
      );
    }
    final row = rows.first;
    if (row['status'] != 'active') {
      throw const HostError(
        401,
        'authorization_revoked',
        'The data authorization is no longer active',
      );
    }
    final now = _now().toUtc();
    final expiresAt = row['access_expires_at'] == null
        ? null
        : fromEpochMillis(row['access_expires_at'] as int);
    final accessCiphertext = row['access_token_ciphertext'] as String?;
    if (accessCiphertext != null &&
        expiresAt != null &&
        now.add(const Duration(seconds: 30)).isBefore(expiresAt)) {
      return _cipher.decrypt(accessCiphertext);
    }

    final refreshToken = await _cipher.decrypt(
      row['refresh_token_ciphertext'] as String,
    );
    final EveTokenResponse refreshed;
    try {
      refreshed = await _oauth.refresh(
        clientId: clientId,
        refreshToken: refreshToken,
      );
    } on EveSsoException catch (error) {
      throw HostError(
        401,
        'authorization_refresh_failed',
        'EVE authorization could not be refreshed: ${error.code}',
      );
    }
    final newAccess = await _cipher.encrypt(refreshed.accessToken);
    final newRefresh = await _cipher.encrypt(refreshed.refreshToken);
    database.db.execute(
      '''
      UPDATE eve_authorizations
      SET access_token_ciphertext = ?, refresh_token_ciphertext = ?,
          access_expires_at = ?, last_refresh_at = ?, updated_at = ?
      WHERE id = ? AND status = 'active'
      ''',
      [
        newAccess,
        newRefresh,
        epochMillis(refreshed.expiresAt),
        epochMillis(now),
        epochMillis(now),
        authorizationId,
      ],
    );
    return refreshed.accessToken;
  }

  void _requireAdmin(String workspaceId, String accountId) {
    final rows = database.db.select(
      'SELECT is_admin FROM workspace_memberships WHERE workspace_id = ? AND account_id = ?',
      [workspaceId, accountId],
    );
    if (rows.isEmpty) {
      throw const HostError(404, 'workspace_not_found', 'Workspace not found');
    }
    if ((rows.first['is_admin'] as int) != 1) {
      throw const HostError(
        403,
        'workspace_admin_required',
        'Workspace administrator permission is required',
      );
    }
  }

  Set<String> _decodeScopes(String raw) {
    try {
      final decoded = jsonDecode(raw);
      return decoded is List ? decoded.whereType<String>().toSet() : {};
    } on FormatException {
      return {};
    }
  }

  void _audit({
    required String workspaceId,
    required String accountId,
    required String action,
    required String targetType,
    required String targetId,
    Map<String, Object?>? metadata,
  }) {
    database.db.execute(
      '''
      INSERT INTO audit_logs (
        id, workspace_id, account_id, action, target_type, target_id, metadata_json, created_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
      ''',
      [
        randomToken(bytes: 16, random: _random),
        workspaceId,
        accountId,
        action,
        targetType,
        targetId,
        metadata == null ? null : jsonEncode(metadata),
        epochMillis(_now()),
      ],
    );
  }
}
