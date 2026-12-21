import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../state/data_providers.dart';
import '../state/session_controller.dart';
import '../l10n/l10n.dart';

void invalidateWorkspaceData(WidgetRef ref) {
  ref.invalidate(syncStatusProvider);
  ref.invalidate(authorizationsProvider);
  ref.invalidate(workspaceMembersProvider);
  ref.invalidate(membersProvider);
  ref.invalidate(memberEventsProvider);
  ref.invalidate(memberRolesProvider);
  ref.invalidate(memberTitlesProvider);
  ref.invalidate(titlesProvider);
  ref.invalidate(divisionsProvider);
  ref.invalidate(structuresProvider);
  ref.invalidate(walletsProvider);
  ref.invalidate(assetEventsProvider);
  ref.invalidate(alertsProvider);
}

Future<void> authorizeWorkspaceData(BuildContext context, WidgetRef ref) async {
  final ok = await ref.read(sessionControllerProvider.notifier).authorizeData();
  if (!context.mounted) return;
  final error = ref.read(sessionControllerProvider).error;
  if (ok) {
    invalidateWorkspaceData(ref);
    _notify(context, tr('EVE 数据授权已保存，主机将按权限开始同步。'));
  } else if (error != null) {
    _notify(context, error, error: true);
  }
}

Future<void> syncWorkspaceNow(BuildContext context, WidgetRef ref) async {
  final ok = await ref.read(sessionControllerProvider.notifier).triggerSync();
  if (!context.mounted) return;
  final error = ref.read(sessionControllerProvider).error;
  if (ok) {
    invalidateWorkspaceData(ref);
    _notify(context, tr('同步任务已完成。'));
  } else if (error != null) {
    _notify(context, error, error: true);
  }
}

Future<void> refreshSessionAndWorkspace(
  BuildContext context,
  WidgetRef ref,
) async {
  final ok = await ref
      .read(sessionControllerProvider.notifier)
      .refreshWorkspace();
  if (!ok && context.mounted) {
    final error = ref.read(sessionControllerProvider).error;
    if (error != null) _notify(context, error, error: true);
    return;
  }
  invalidateWorkspaceData(ref);
}

void _notify(BuildContext context, String message, {bool error = false}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? const Color(0xFF3A1620) : null,
      ),
    );
}
