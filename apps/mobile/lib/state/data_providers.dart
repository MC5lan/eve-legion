import 'package:eve_client/eve_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'session_controller.dart';

HostApiClient _host(Ref ref) => ref.watch(appServicesProvider).host;

final syncStatusProvider = FutureProvider.autoDispose<List<SyncResourceStatus>>(
  (ref) async {
    final workspace = ref.watch(
      sessionControllerProvider.select((state) => state.workspace),
    );
    if (workspace == null) return const [];
    return _host(ref).syncStatus(workspace.id);
  },
);

final authorizationsProvider =
    FutureProvider.autoDispose<List<HostAuthorization>>((ref) async {
      final workspace = ref.watch(
        sessionControllerProvider.select((state) => state.workspace),
      );
      if (workspace == null || !workspace.isAdmin) return const [];
      return _host(ref).listAuthorizations(workspace.id);
    });

final workspaceMembersProvider =
    FutureProvider.autoDispose<List<WorkspaceMember>>((ref) async {
      final workspace = ref.watch(
        sessionControllerProvider.select((state) => state.workspace),
      );
      if (workspace == null || !workspace.isAdmin) return const [];
      return _host(ref).listWorkspaceUsers(workspace.id);
    });

final membersProvider = FutureProvider.autoDispose<List<HostMember>>((
  ref,
) async {
  final workspace = ref.watch(
    sessionControllerProvider.select((state) => state.workspace),
  );
  if (workspace == null || !workspace.canView('members')) return const [];
  return _host(ref).members(workspace.id);
});

final memberEventsProvider = FutureProvider.autoDispose<List<HostMemberEvent>>((
  ref,
) async {
  final workspace = ref.watch(
    sessionControllerProvider.select((state) => state.workspace),
  );
  if (workspace == null || !workspace.canView('members')) return const [];
  return _host(ref).memberEvents(workspace.id);
});

final memberRolesProvider = FutureProvider.autoDispose<List<HostMemberRole>>((
  ref,
) async {
  final workspace = ref.watch(
    sessionControllerProvider.select((state) => state.workspace),
  );
  if (workspace == null || !workspace.canView('memberRoles')) {
    return const [];
  }
  return _host(ref).memberRoles(workspace.id);
});

final memberTitlesProvider = FutureProvider.autoDispose<List<HostMemberTitle>>((
  ref,
) async {
  final workspace = ref.watch(
    sessionControllerProvider.select((state) => state.workspace),
  );
  if (workspace == null || !workspace.canView('memberTitles')) {
    return const [];
  }
  return _host(ref).memberTitles(workspace.id);
});

final titlesProvider = FutureProvider.autoDispose<List<HostCorpTitle>>((
  ref,
) async {
  final workspace = ref.watch(
    sessionControllerProvider.select((state) => state.workspace),
  );
  if (workspace == null || !workspace.canView('titles')) return const [];
  return _host(ref).titles(workspace.id);
});

final divisionsProvider = FutureProvider.autoDispose<List<HostDivision>>((
  ref,
) async {
  final workspace = ref.watch(
    sessionControllerProvider.select((state) => state.workspace),
  );
  if (workspace == null || !workspace.canView('divisions')) return const [];
  return _host(ref).divisions(workspace.id);
});

final structuresProvider = FutureProvider.autoDispose<List<HostStructure>>((
  ref,
) async {
  final workspace = ref.watch(
    sessionControllerProvider.select((state) => state.workspace),
  );
  if (workspace == null || !workspace.canView('structures')) return const [];
  return _host(ref).structures(workspace.id);
});

final walletsProvider = FutureProvider.autoDispose<List<HostWallet>>((
  ref,
) async {
  final workspace = ref.watch(
    sessionControllerProvider.select((state) => state.workspace),
  );
  if (workspace == null || !workspace.canView('wallets')) return const [];
  return _host(ref).wallets(workspace.id);
});

final alertsProvider = FutureProvider.autoDispose<HostAlertFeed>((ref) async {
  final workspace = ref.watch(
    sessionControllerProvider.select((state) => state.workspace),
  );
  if (workspace == null) {
    return HostAlertFeed(generatedAt: DateTime.now().toUtc(), alerts: const []);
  }
  return _host(ref).alerts(workspace.id);
});

final assetEventsProvider = FutureProvider.autoDispose<List<HostAssetEvent>>((
  ref,
) async {
  final workspace = ref.watch(
    sessionControllerProvider.select((state) => state.workspace),
  );
  if (workspace == null || !workspace.canView('assets')) return const [];
  return _host(ref).assetEvents(workspace.id);
});

/// Minimal asset page used for dashboard/finance summary numbers. The item
/// list itself stays unloaded.
final assetSummaryProvider = FutureProvider.autoDispose<HostAssetPage?>((
  ref,
) async {
  final workspace = ref.watch(
    sessionControllerProvider.select((state) => state.workspace),
  );
  if (workspace == null || !workspace.canView('assets')) return null;
  return _host(ref).assets(workspace.id, limit: 1);
});

/// Assets aggregated by solar system and holding location (office, structure,
/// space, ship/container), used by the fixed one-screen assets overview and
/// its drill-down system/location windows.
final assetGroupsProvider = FutureProvider.autoDispose<HostAssetGroups?>((
  ref,
) async {
  final workspace = ref.watch(
    sessionControllerProvider.select((state) => state.workspace),
  );
  if (workspace == null || !workspace.canView('assets')) return null;
  return _host(ref).assetGroups(workspace.id);
});
