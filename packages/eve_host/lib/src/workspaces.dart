import 'dart:convert';
import 'dart:math';

import 'package:eve_core/eve_core.dart';

import 'auth.dart';
import 'database.dart';
import 'errors.dart';
import 'util.dart';

class HostWorkspaceAccess {
  const HostWorkspaceAccess({
    required this.workspaceId,
    required this.corporationId,
    required this.workspaceName,
    required this.corporationName,
    required this.ticker,
    required this.isAdmin,
    required this.activeCharacterId,
    required this.isCorpMember,
    required this.isCeo,
    required this.roles,
    required this.rolesSyncedAt,
    required this.effectiveModules,
    required this.overrides,
  });

  final String workspaceId;
  final int corporationId;
  final String workspaceName;
  final String corporationName;
  final String ticker;
  final bool isAdmin;
  final int activeCharacterId;
  final bool isCorpMember;
  final bool isCeo;
  final Set<String> roles;
  final DateTime rolesSyncedAt;
  final Set<EveDataModule> effectiveModules;
  final Map<EveDataModule, EvePermissionEffect> overrides;

  Map<String, Object?> toJson() => {
    'id': workspaceId,
    'corporationId': corporationId.toString(),
    'name': workspaceName,
    'corporationName': corporationName,
    'ticker': ticker,
    'isAdmin': isAdmin,
    'activeCharacterId': activeCharacterId.toString(),
    'isCorpMember': isCorpMember,
    'isCeo': isCeo,
    'gameRoles': roles.toList()..sort(),
    'rolesSyncedAt': rolesSyncedAt.toIso8601String(),
    'effectiveModules': effectiveModules.map((m) => m.name).toList()..sort(),
    'overrides': {
      for (final entry in overrides.entries) entry.key.name: entry.value.name,
    },
  };
}

class HostWorkspaceMember {
  const HostWorkspaceMember({
    required this.accountId,
    required this.characterId,
    required this.characterName,
    required this.isAdmin,
    required this.joinedAt,
    required this.isCorpMember,
    required this.roles,
    required this.effectiveModules,
    required this.overrides,
  });

  final String accountId;
  final int characterId;
  final String characterName;
  final bool isAdmin;
  final DateTime joinedAt;
  final bool isCorpMember;
  final Set<String> roles;
  final Set<EveDataModule> effectiveModules;
  final Map<EveDataModule, EvePermissionEffect> overrides;

  Map<String, Object?> toJson() => {
    'accountId': accountId,
    'characterId': characterId.toString(),
    'characterName': characterName,
    'isAdmin': isAdmin,
    'joinedAt': joinedAt.toIso8601String(),
    'isCorpMember': isCorpMember,
    'gameRoles': roles.toList()..sort(),
    'effectiveModules': effectiveModules.map((m) => m.name).toList()..sort(),
    'overrides': {
      for (final entry in overrides.entries) entry.key.name: entry.value.name,
    },
  };
}

class HostInvite {
  const HostInvite({
    required this.code,
    required this.workspaceId,
    required this.isAdmin,
    required this.expiresAt,
  });

  final String code;
  final String workspaceId;
  final bool isAdmin;
  final DateTime expiresAt;

  Map<String, Object?> toJson() => {
    'code': code,
    'workspaceId': workspaceId,
    'isAdmin': isAdmin,
    'expiresAt': expiresAt.toIso8601String(),
  };
}

class WorkspaceService {
  WorkspaceService(
    this.database, {
    required this.inviteTtl,
    Random? random,
    DateTime Function()? now,
  }) : _random = random ?? Random.secure(),
       _now = now ?? DateTime.now;

  final HostDatabase database;
  final Duration inviteTtl;
  final Random _random;
  final DateTime Function() _now;

  HostWorkspaceAccess getAccess({
    required String accountId,
    required int activeCharacterId,
    required String workspaceId,
  }) {
    final workspace = _requireWorkspace(workspaceId);
    final membership = _membership(workspaceId, accountId);
    if (membership == null) {
      throw const HostError(404, 'workspace_not_found', 'Workspace not found');
    }
    final character = _character(activeCharacterId);
    if (character == null) {
      throw const HostError(404, 'character_not_found', 'Character not found');
    }
    final isCorpMember = _isCorpMember(
      workspaceId: workspaceId,
      corporationId: workspace.corporationId,
      characterId: activeCharacterId,
      characterCorporationId: character.corporationId,
    );
    final isCeo = workspace.ceoId == activeCharacterId;
    final overrides = _overrides(workspaceId, accountId);
    final snapshot = EveGameRoleSnapshot(
      isCorpMember: isCorpMember,
      roles: character.roles,
      isCeo: isCeo,
    );
    final modules = EveDataPermissions.visibleModules(
      snapshot,
      overrides: overrides,
    );
    return HostWorkspaceAccess(
      workspaceId: workspace.id,
      corporationId: workspace.corporationId,
      workspaceName: workspace.name,
      corporationName: workspace.corporationName,
      ticker: workspace.ticker,
      isAdmin: membership.isAdmin,
      activeCharacterId: activeCharacterId,
      isCorpMember: isCorpMember,
      isCeo: isCeo,
      roles: character.roles,
      rolesSyncedAt: character.rolesSyncedAt,
      effectiveModules: modules,
      overrides: overrides,
    );
  }

  HostWorkspaceSummary createWorkspace({
    required String accountId,
    required int activeCharacterId,
  }) {
    final character = _character(activeCharacterId);
    if (character == null) {
      throw const HostError(404, 'character_not_found', 'Character not found');
    }
    final corporation = _corporation(character.corporationId);
    if (corporation == null) {
      throw const HostError(
        404,
        'corporation_not_found',
        'Corporation not found',
      );
    }
    final snapshot = EveGameRoleSnapshot(
      isCorpMember: true,
      roles: character.roles,
      isCeo: corporation.ceoId == activeCharacterId,
    );
    if (!snapshot.hasDirectorAuthority) {
      throw const HostError(
        403,
        'director_required',
        'Only a corporation Director or CEO can create a workspace',
      );
    }
    final existing = database.db.select(
      'SELECT id FROM workspaces WHERE corporation_id = ?',
      [corporation.id],
    );
    if (existing.isNotEmpty) {
      throw const HostError(
        409,
        'workspace_exists',
        'This corporation already has a workspace',
      );
    }

    final id = randomToken(bytes: 18, random: _random);
    final nowMs = epochMillis(_now());
    database.db.execute('BEGIN IMMEDIATE');
    try {
      database.db.execute(
        'INSERT INTO workspaces (id, corporation_id, name, created_at) VALUES (?, ?, ?, ?)',
        [id, corporation.id, corporation.name, nowMs],
      );
      database.db.execute(
        'INSERT INTO workspace_memberships (workspace_id, account_id, is_admin, joined_at) VALUES (?, ?, 1, ?)',
        [id, accountId, nowMs],
      );
      _audit(
        workspaceId: id,
        accountId: accountId,
        action: 'workspace.create',
        targetType: 'corporation',
        targetId: corporation.id.toString(),
      );
      database.db.execute('COMMIT');
    } catch (_) {
      database.db.execute('ROLLBACK');
      rethrow;
    }
    return HostWorkspaceSummary(
      id: id,
      corporationId: corporation.id,
      name: corporation.name,
      isAdmin: true,
    );
  }

  HostInvite createInvite({
    required String accountId,
    required int activeCharacterId,
    required String workspaceId,
    bool isAdmin = false,
  }) {
    _requireAdmin(workspaceId, accountId);
    final workspace = _requireWorkspace(workspaceId);
    final rawCode = randomToken(bytes: 18, random: _random);
    final now = _now().toUtc();
    final expiresAt = now.add(inviteTtl);
    final id = randomToken(bytes: 16, random: _random);
    database.db.execute(
      '''
      INSERT INTO workspace_invites (
        id, workspace_id, code_hash, is_admin, created_by, created_at, expires_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?)
      ''',
      [
        id,
        workspace.id,
        hashToken(rawCode),
        isAdmin ? 1 : 0,
        accountId,
        epochMillis(now),
        epochMillis(expiresAt),
      ],
    );
    _audit(
      workspaceId: workspaceId,
      accountId: accountId,
      action: 'invite.create',
      targetType: 'invite',
      targetId: id,
      metadata: {'isAdmin': isAdmin, 'expiresAt': expiresAt.toIso8601String()},
    );
    return HostInvite(
      code: rawCode,
      workspaceId: workspaceId,
      isAdmin: isAdmin,
      expiresAt: expiresAt,
    );
  }

  HostWorkspaceSummary redeemInvite({
    required String accountId,
    required int activeCharacterId,
    required String code,
  }) {
    final rows = database.db.select(
      '''
      SELECT i.id, i.workspace_id, i.is_admin, i.expires_at, i.redeemed_at,
             w.corporation_id, w.name
      FROM workspace_invites i
      JOIN workspaces w ON w.id = i.workspace_id
      WHERE i.code_hash = ?
      ''',
      [hashToken(code)],
    );
    if (rows.isEmpty) {
      throw const HostError(404, 'invite_not_found', 'Invite not found');
    }
    final invite = rows.first;
    final now = _now().toUtc();
    final expiresAt = fromEpochMillis(invite['expires_at'] as int);
    if (invite['redeemed_at'] != null) {
      throw const HostError(410, 'invite_used', 'Invite was already used');
    }
    if (!now.isBefore(expiresAt)) {
      throw const HostError(410, 'invite_expired', 'Invite has expired');
    }
    final workspaceId = invite['workspace_id'] as String;
    final corporationId = invite['corporation_id'] as int;
    final character = _character(activeCharacterId);
    if (character == null) {
      throw const HostError(404, 'character_not_found', 'Character not found');
    }
    if (character.corporationId != corporationId) {
      throw const HostError(
        403,
        'not_corporation_member',
        'This character is not a member of the workspace corporation',
      );
    }
    final existing = database.db.select(
      'SELECT 1 FROM workspace_memberships WHERE workspace_id = ? AND account_id = ?',
      [workspaceId, accountId],
    );
    if (existing.isNotEmpty) {
      throw const HostError(
        409,
        'already_member',
        'Already a workspace member',
      );
    }

    database.db.execute('BEGIN IMMEDIATE');
    try {
      database.db.execute(
        'INSERT INTO workspace_memberships (workspace_id, account_id, is_admin, joined_at) VALUES (?, ?, ?, ?)',
        [
          workspaceId,
          accountId,
          (invite['is_admin'] as int) == 1 ? 1 : 0,
          epochMillis(now),
        ],
      );
      database.db.execute(
        'UPDATE workspace_invites SET redeemed_by = ?, redeemed_at = ? WHERE id = ? AND redeemed_at IS NULL',
        [accountId, epochMillis(now), invite['id']],
      );
      _audit(
        workspaceId: workspaceId,
        accountId: accountId,
        action: 'invite.redeem',
        targetType: 'invite',
        targetId: invite['id'] as String,
      );
      database.db.execute('COMMIT');
    } catch (_) {
      database.db.execute('ROLLBACK');
      rethrow;
    }
    return HostWorkspaceSummary(
      id: workspaceId,
      corporationId: corporationId,
      name: invite['name'] as String,
      isAdmin: (invite['is_admin'] as int) == 1,
    );
  }

  List<HostWorkspaceMember> listMembers({
    required String accountId,
    required int activeCharacterId,
    required String workspaceId,
  }) {
    _requireAdmin(workspaceId, accountId);
    final workspace = _requireWorkspace(workspaceId);
    final rows = database.db.select(
      '''
      SELECT m.account_id, m.is_admin, m.joined_at,
             c.character_id, c.name, c.corporation_id, c.roles_json
      FROM workspace_memberships m
      JOIN account_characters ac ON ac.account_id = m.account_id
      JOIN characters c ON c.character_id = ac.character_id
      WHERE m.workspace_id = ?
      ORDER BY m.joined_at ASC
      ''',
      [workspaceId],
    );
    final members = <HostWorkspaceMember>[];
    for (final row in rows) {
      final charCorp = row['corporation_id'] as int;
      final characterId = row['character_id'] as int;
      final roles = _decodeRoles(row['roles_json'] as String);
      final memberAccount = row['account_id'] as String;
      final isCorpMember = _isCorpMember(
        workspaceId: workspaceId,
        corporationId: workspace.corporationId,
        characterId: characterId,
        characterCorporationId: charCorp,
      );
      final isCeo = workspace.ceoId == characterId;
      final overrides = _overrides(workspaceId, memberAccount);
      final snapshot = EveGameRoleSnapshot(
        isCorpMember: isCorpMember,
        roles: roles,
        isCeo: isCeo,
      );
      members.add(
        HostWorkspaceMember(
          accountId: memberAccount,
          characterId: characterId,
          characterName: row['name'] as String,
          isAdmin: (row['is_admin'] as int) == 1,
          joinedAt: fromEpochMillis(row['joined_at'] as int),
          isCorpMember: isCorpMember,
          roles: roles,
          effectiveModules: EveDataPermissions.visibleModules(
            snapshot,
            overrides: overrides,
          ),
          overrides: overrides,
        ),
      );
    }
    return members;
  }

  void setOverride({
    required String accountId,
    required int activeCharacterId,
    required String workspaceId,
    required String targetAccountId,
    required String moduleName,
    required String effectName,
    String? reason,
  }) {
    _requireAdmin(workspaceId, accountId);
    final module = _moduleByName(moduleName);
    final targetMembership = _membership(workspaceId, targetAccountId);
    if (targetMembership == null) {
      throw const HostError(
        404,
        'member_not_found',
        'Target account is not a workspace member',
      );
    }

    final nowMs = epochMillis(_now());
    if (effectName == 'auto') {
      database.db.execute(
        'DELETE FROM permission_overrides WHERE workspace_id = ? AND account_id = ? AND module = ?',
        [workspaceId, targetAccountId, module.name],
      );
    } else {
      final effect = switch (effectName) {
        'allow' => EvePermissionEffect.allow,
        'deny' => EvePermissionEffect.deny,
        _ => throw const HostError(
          400,
          'invalid_effect',
          'Effect must be allow, deny or auto',
        ),
      };
      database.db.execute(
        '''
        INSERT INTO permission_overrides (
          workspace_id, account_id, module, effect, reason, updated_by, updated_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(workspace_id, account_id, module) DO UPDATE SET
          effect = excluded.effect, reason = excluded.reason,
          updated_by = excluded.updated_by, updated_at = excluded.updated_at
        ''',
        [
          workspaceId,
          targetAccountId,
          module.name,
          effect.name,
          reason,
          accountId,
          nowMs,
        ],
      );
    }
    _audit(
      workspaceId: workspaceId,
      accountId: accountId,
      action: 'permission.override',
      targetType: 'account',
      targetId: targetAccountId,
      metadata: {
        'module': module.name,
        'effect': effectName,
        if (reason != null) 'reason': reason,
      },
    );
  }

  int? _activeCharacterForAccount(String accountId, int corporationId) {
    final rows = database.db.select(
      '''
      SELECT c.character_id
      FROM account_characters ac
      JOIN characters c ON c.character_id = ac.character_id
      WHERE ac.account_id = ?
      ORDER BY CASE WHEN c.corporation_id = ? THEN 0 ELSE 1 END, ac.linked_at ASC
      ''',
      [accountId, corporationId],
    );
    return rows.isEmpty ? null : rows.first['character_id'] as int;
  }

  HostWorkspaceAccess memberAccess(String workspaceId, String accountId) {
    final membership = _membership(workspaceId, accountId);
    if (membership == null) {
      throw const HostError(404, 'member_not_found', 'Member not found');
    }
    final workspace = _requireWorkspace(workspaceId);
    final characterId = _activeCharacterForAccount(
      accountId,
      workspace.corporationId,
    );
    if (characterId == null) {
      throw const HostError(404, 'character_not_found', 'Character not found');
    }
    return getAccess(
      accountId: accountId,
      activeCharacterId: characterId,
      workspaceId: workspaceId,
    );
  }

  _WorkspaceRow _requireWorkspace(String workspaceId) {
    final rows = database.db.select(
      '''
      SELECT w.id, w.name, w.corporation_id, c.name AS corp_name, c.ticker, c.ceo_id
      FROM workspaces w
      JOIN corporations c ON c.corporation_id = w.corporation_id
      WHERE w.id = ?
      ''',
      [workspaceId],
    );
    if (rows.isEmpty) {
      throw const HostError(404, 'workspace_not_found', 'Workspace not found');
    }
    final row = rows.first;
    return _WorkspaceRow(
      id: row['id'] as String,
      name: row['name'] as String,
      corporationId: row['corporation_id'] as int,
      corporationName: row['corp_name'] as String,
      ticker: row['ticker'] as String,
      ceoId: row['ceo_id'] as int,
    );
  }

  _MembershipRow? _membership(String workspaceId, String accountId) {
    final rows = database.db.select(
      'SELECT is_admin FROM workspace_memberships WHERE workspace_id = ? AND account_id = ?',
      [workspaceId, accountId],
    );
    if (rows.isEmpty) return null;
    return _MembershipRow(isAdmin: (rows.first['is_admin'] as int) == 1);
  }

  void _requireAdmin(String workspaceId, String accountId) {
    _requireWorkspace(workspaceId);
    final membership = _membership(workspaceId, accountId);
    if (membership == null) {
      throw const HostError(404, 'workspace_not_found', 'Workspace not found');
    }
    if (!membership.isAdmin) {
      throw const HostError(
        403,
        'workspace_admin_required',
        'Workspace administrator permission is required',
      );
    }
  }

  /// Uses the latest full corporation member snapshot when one exists.
  ///
  /// Login refreshes a character's corporation id, but an administrator may
  /// leave the corporation without logging in again. Once the host has a
  /// member snapshot for the workspace, a character missing from it is no
  /// longer treated as a current corporation member. Before the first member
  /// sync the last login snapshot remains the fallback.
  bool _isCorpMember({
    required String workspaceId,
    required int corporationId,
    required int characterId,
    required int characterCorporationId,
  }) {
    if (characterCorporationId != corporationId) return false;
    final snapshot = database.db.select(
      'SELECT 1 AS present FROM members WHERE workspace_id = ? LIMIT 1',
      [workspaceId],
    );
    if (snapshot.isEmpty) return true;
    final rows = database.db.select(
      'SELECT is_active FROM members WHERE workspace_id = ? AND character_id = ?',
      [workspaceId, characterId],
    );
    return rows.isNotEmpty && (rows.first['is_active'] as int) == 1;
  }

  _CharacterRow? _character(int characterId) {
    final rows = database.db.select(
      'SELECT name, corporation_id, roles_json, roles_synced_at FROM characters WHERE character_id = ?',
      [characterId],
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    return _CharacterRow(
      characterId: characterId,
      name: row['name'] as String,
      corporationId: row['corporation_id'] as int,
      roles: _decodeRoles(row['roles_json'] as String),
      rolesSyncedAt: fromEpochMillis(row['roles_synced_at'] as int),
    );
  }

  _CorporationRow? _corporation(int corporationId) {
    final rows = database.db.select(
      'SELECT name, ticker, ceo_id FROM corporations WHERE corporation_id = ?',
      [corporationId],
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    return _CorporationRow(
      id: corporationId,
      name: row['name'] as String,
      ticker: row['ticker'] as String,
      ceoId: row['ceo_id'] as int,
    );
  }

  Map<EveDataModule, EvePermissionEffect> _overrides(
    String workspaceId,
    String accountId,
  ) {
    final rows = database.db.select(
      'SELECT module, effect FROM permission_overrides WHERE workspace_id = ? AND account_id = ?',
      [workspaceId, accountId],
    );
    final result = <EveDataModule, EvePermissionEffect>{};
    for (final row in rows) {
      final module = _tryModule(row['module'] as String);
      final effect = switch (row['effect'] as String) {
        'allow' => EvePermissionEffect.allow,
        'deny' => EvePermissionEffect.deny,
        _ => null,
      };
      if (module != null && effect != null) result[module] = effect;
    }
    return result;
  }

  EveDataModule _moduleByName(String name) {
    final module = _tryModule(name);
    if (module == null) {
      throw const HostError(400, 'invalid_module', 'Unknown data module');
    }
    return module;
  }

  EveDataModule? _tryModule(String name) {
    for (final module in EveDataModule.values) {
      if (module.name == name) return module;
    }
    return null;
  }

  void _audit({
    String? workspaceId,
    String? accountId,
    required String action,
    String? targetType,
    String? targetId,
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

Set<String> _decodeRoles(String raw) {
  try {
    final decoded = jsonDecode(raw);
    return decoded is List ? decoded.whereType<String>().toSet() : {};
  } on FormatException {
    return {};
  }
}

class _WorkspaceRow {
  const _WorkspaceRow({
    required this.id,
    required this.name,
    required this.corporationId,
    required this.corporationName,
    required this.ticker,
    required this.ceoId,
  });

  final String id;
  final String name;
  final int corporationId;
  final String corporationName;
  final String ticker;
  final int ceoId;
}

class _MembershipRow {
  const _MembershipRow({required this.isAdmin});
  final bool isAdmin;
}

class _CharacterRow {
  const _CharacterRow({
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
}

class _CorporationRow {
  const _CorporationRow({
    required this.id,
    required this.name,
    required this.ticker,
    required this.ceoId,
  });

  final int id;
  final String name;
  final String ticker;
  final int ceoId;
}
