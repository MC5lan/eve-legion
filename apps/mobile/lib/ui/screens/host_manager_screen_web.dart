import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';
import '../../state/session_controller.dart';
import '../widgets/atoms.dart';
import '../widgets/ios_widgets.dart';
import '../widgets/space_backdrop.dart';

/// Web build: SSH host management is a native-app feature. The server
/// connection is configured by the deployment, so this window only shows the
/// current server address.
class HostManagerScreen extends ConsumerWidget {
  const HostManagerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final services = ref.watch(appServicesProvider);
    return SpaceBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
            child: Column(
              children: [
                SecondaryHeader(
                  title: tr('主机管理'),
                  subtitle: services.hostModeLabel,
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: GlassPanel(
                    child: EmptyState(
                      icon: Icons.dns_outlined,
                      title: tr('服务器连接由部署配置决定'),
                      message: services.footerHostLabel,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
