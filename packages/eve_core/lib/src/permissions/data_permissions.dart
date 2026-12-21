/// Data modules exposed by EVE Legion.
///
/// The mapping to EVE corporation roles follows the requirements declared by
/// the current ESI routes. The `Director` role includes all other roles, so it
/// satisfies every role requirement here; the CEO is treated the same way.
enum EveDataModule {
  members,
  memberRoles,
  memberTitles,
  titles,
  divisions,
  assets,
  wallets,
  structures,
}

/// ESI role names that matter for the first version's visibility rules.
abstract final class EveCorpRoleNames {
  static const director = 'Director';
  static const accountant = 'Accountant';
  static const juniorAccountant = 'Junior_Accountant';
  static const stationManager = 'Station_Manager';
  static const personnelManager = 'Personnel_Manager';
}

/// A point-in-time view of a character's effective corporation roles.
///
/// `roles` may be the union of the HQ/base/other role lists returned by ESI.
/// `isCeo` is optional and comes from the corporation's public CEO id; a CEO
/// is treated like a Director for visibility. No app role is consulted here.
class EveGameRoleSnapshot {
  EveGameRoleSnapshot({
    required this.isCorpMember,
    Iterable<String> roles = const [],
    this.isCeo = false,
  }) : roles = Set.unmodifiable(roles);

  final bool isCorpMember;
  final Set<String> roles;
  final bool isCeo;

  bool get hasDirectorAuthority =>
      isCeo || roles.contains(EveCorpRoleNames.director);

  bool hasRole(String role) {
    if (hasDirectorAuthority) return true;
    return roles.contains(role);
  }
}

/// Explicit per-module permission override managed in the App.
enum EvePermissionEffect { allow, deny }

/// Resolves data visibility for a workspace member.
///
/// Precedence:
/// 1. an explicit app override for that module (allow/deny),
/// 2. the game-role mapping,
/// 3. no access.
///
/// Data visibility still requires EVE corporation membership. App workspace
/// administration is a separate capability and is not part of this resolver.
class EveDataPermissions {
  const EveDataPermissions._();

  static bool canView(
    EveDataModule module,
    EveGameRoleSnapshot snapshot, {
    Map<EveDataModule, EvePermissionEffect> overrides = const {},
  }) {
    if (!snapshot.isCorpMember) return false;
    final override = overrides[module];
    if (override != null) return override == EvePermissionEffect.allow;
    return _gameRoleCanView(module, snapshot);
  }

  static Set<EveDataModule> visibleModules(
    EveGameRoleSnapshot snapshot, {
    Map<EveDataModule, EvePermissionEffect> overrides = const {},
  }) {
    return {
      for (final module in EveDataModule.values)
        if (canView(module, snapshot, overrides: overrides)) module,
    };
  }

  static bool _gameRoleCanView(
    EveDataModule module,
    EveGameRoleSnapshot snapshot,
  ) {
    if (!snapshot.isCorpMember) return false;

    // Any corporation member can resolve corporation membership.
    if (module == EveDataModule.members) return true;

    // ESI's Director role includes every other corporation role.
    if (snapshot.hasDirectorAuthority) return true;

    return switch (module) {
      EveDataModule.members => true,
      EveDataModule.memberRoles => snapshot.hasRole(
        EveCorpRoleNames.personnelManager,
      ),
      EveDataModule.memberTitles ||
      EveDataModule.titles ||
      EveDataModule.divisions ||
      EveDataModule.assets => false,
      EveDataModule.wallets =>
        snapshot.roles.contains(EveCorpRoleNames.accountant) ||
            snapshot.roles.contains(EveCorpRoleNames.juniorAccountant),
      EveDataModule.structures => snapshot.hasRole(
        EveCorpRoleNames.stationManager,
      ),
    };
  }
}
