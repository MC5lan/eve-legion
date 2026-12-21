import 'package:eve_client/eve_client.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../data/remote_host_profile.dart';
import '../../data/ssh_host_connection.dart';
import '../../state/session_controller.dart';
import '../widgets/atoms.dart';
import '../widgets/space_backdrop.dart';
import '../../l10n/l10n.dart';

class HostManagerScreen extends ConsumerStatefulWidget {
  const HostManagerScreen({super.key});

  @override
  ConsumerState<HostManagerScreen> createState() => _HostManagerScreenState();
}

class _HostManagerScreenState extends ConsumerState<HostManagerScreen> {
  String? _busyId;

  @override
  Widget build(BuildContext context) {
    final services = ref.watch(appServicesProvider);
    final activeRemote = services.activeRemoteProfile;
    final profiles = services.remoteHostProfiles;

    return SpaceBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: tr('返回'),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  const SizedBox(width: 2),
                  Expanded(
                    child: Text(
                      tr('主机'),
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                services.isRemoteActive
                    ? tr('当前通过 SSH 隧道连接远程主机。')
                    : tr('当前使用 App 内的本机主机，数据只保存在这台设备。'),
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 20),
              if (activeRemote != null)
                _ActiveRemotePanel(
                  profile: activeRemote,
                  busy: _busyId == 'local',
                  disabled: _busyId != null && _busyId != 'local',
                  onUseLocal: _useLocal,
                  onShowKey: () => _showPublicKey(activeRemote),
                )
              else
                GlassPanel(
                  glowColor: AppColors.accent,
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: AppColors.accent.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(
                          Icons.laptop_mac_rounded,
                          color: AppColors.accent,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tr('本机嵌入主机'),
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                            ),
                            SizedBox(height: 3),
                            Text(
                              tr('本机模式无需服务器；远程主机可共享给多个管理员。'),
                              style: TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 11.5,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Pill(
                        label: tr('当前'),
                        color: AppColors.accent,
                        icon: Icons.check_circle_outline_rounded,
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 24),
              SectionLabel(tr('远程主机')),
              const SizedBox(height: 10),
              if (profiles.isEmpty)
                GlassPanel(
                  child: Text(
                    tr('还没有远程主机。添加一台可 SSH 的 Linux 主机后，多个管理员可以共享同一个军团工作区。'),
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12.5,
                      height: 1.55,
                    ),
                  ),
                )
              else
                for (final profile in profiles)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _RemoteHostCard(
                      profile: profile,
                      active: activeRemote?.id == profile.id,
                      busy: _busyId == profile.id,
                      disabled: _busyId != null && _busyId != profile.id,
                      onConnect: () => _connect(profile),
                      onShowKey: () => _showPublicKey(profile),
                      onDelete: () => _delete(profile),
                    ),
                  ),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _busyId == null ? _addHost : null,
                  icon: const Icon(Icons.add_rounded),
                  label: Text(tr('添加远程主机')),
                ),
              ),
              const SizedBox(height: 18),
              const _HostSecurityNote(),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _useLocal() async {
    if (_busyId != null) return;
    setState(() => _busyId = 'local');
    final ok = await ref
        .read(sessionControllerProvider.notifier)
        .switchHost(null);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).maybePop();
    } else {
      _showMessage(
        ref.read(sessionControllerProvider).error ?? tr('切回本机主机失败。'),
      );
    }
    if (mounted) setState(() => _busyId = null);
  }

  Future<void> _connect(RemoteHostProfile profile) async {
    if (_busyId != null) return;
    setState(() => _busyId = profile.id);
    final services = ref.read(appServicesProvider);
    try {
      try {
        await services.probeRemoteHost(profile.id);
      } on SshHostKeyUnknownException catch (error) {
        if (!mounted) return;
        final trusted = await _confirmFingerprint(profile, error);
        if (trusted != true) return;
        if (!mounted) return;
        await services.trustRemoteHostKey(
          profile.id,
          keyType: error.keyType,
          fingerprint: error.fingerprint,
        );
        await services.probeRemoteHost(profile.id);
      }
      if (!mounted) return;
      final ok = await ref
          .read(sessionControllerProvider.notifier)
          .switchHost(profile.id);
      if (!mounted) return;
      if (ok) {
        Navigator.of(context).maybePop();
        return;
      }
      _showMessage(ref.read(sessionControllerProvider).error ?? tr('切换主机失败。'));
    } on SshHostKeyMismatchException {
      _showMessage(tr('主机指纹与已保存的不一致，已拒绝连接。请核对服务器或重新添加主机。'));
    } on SshConnectionException catch (error) {
      _showMessage(error.message);
    } on HostApiException catch (error) {
      _showMessage(error.message);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _addHost() async {
    if (_busyId != null) return;
    final draft = await showDialog<HostDraft>(
      context: context,
      builder: (context) => const _AddHostDialog(),
    );
    if (draft == null || !mounted) return;
    setState(() => _busyId = 'create');
    try {
      final profile = await ref
          .read(appServicesProvider)
          .createRemoteHostProfile(
            label: draft.label,
            host: draft.host,
            sshPort: draft.sshPort,
            username: draft.username,
            remoteApiPort: draft.remoteApiPort,
          );
      if (!mounted) return;
      setState(() => _busyId = null);
      await _showPublicKey(profile, justCreated: true);
    } on ArgumentError catch (error) {
      _showMessage(error.message?.toString() ?? tr('主机参数无效。'));
    } finally {
      if (mounted && _busyId != null) setState(() => _busyId = null);
    }
  }

  Future<void> _delete(RemoteHostProfile profile) async {
    if (_busyId != null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('删除主机配置？')),
        content: Text(
          trf('将删除“{0}”的连接配置、SSH 私钥和本机保存的远程会话。远程主机上的数据不会受影响。', [
            profile.displayName,
          ]),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('取消')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr('删除')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busyId = profile.id);
    try {
      await ref.read(appServicesProvider).deleteRemoteHostProfile(profile.id);
      if (!mounted) return;
      setState(() => _busyId = null);
    } on SshConnectionException catch (error) {
      _showMessage(error.message);
    } finally {
      if (mounted && _busyId != null) setState(() => _busyId = null);
    }
  }

  Future<bool> _confirmFingerprint(
    RemoteHostProfile profile,
    SshHostKeyUnknownException error,
  ) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('确认主机指纹')),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                trf('即将首次连接“{0}”。请通过可信渠道与主机管理员核对下面的指纹。', [profile.displayName]),
              ),
              const SizedBox(height: 14),
              Text(
                tr('密钥类型'),
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              SelectableText(
                error.keyType,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
              const SizedBox(height: 10),
              Text(
                tr('SHA256 指纹'),
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              SelectableText(
                error.fingerprint,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
              const SizedBox(height: 12),
              Text(
                tr('接受后，App 会固定这个指纹。之后若主机出示不同指纹，连接会被拒绝，以防中间人攻击。'),
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 11.5,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('取消')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr('信任并继续')),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Future<void> _showPublicKey(
    RemoteHostProfile profile, {
    bool justCreated = false,
  }) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(justCreated ? tr('主机已添加') : tr('主机公钥')),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                justCreated
                    ? tr('先把下面的公钥交给主机管理员，授权后再连接。')
                    : tr('把下面的公钥交给主机管理员，替换或追加到授权列表。'),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.voidSpace,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.line),
                ),
                child: SelectableText(
                  profile.publicKeyOpenSsh,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    height: 1.5,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SelectableText(
                tr(
                  '在主机上运行 add-manager-key.sh \'<上面的整行公钥>\'，例如：\nsudo bash tooling/host/add-manager-key.sh \'ssh-ed25519 AAAA...\'',
                ),
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 11,
                  height: 1.55,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                trf('主机地址：{0}@{1}:{2}\n主机 API 端口：{3}', [
                  profile.username,
                  profile.host,
                  profile.sshPort,
                  profile.remoteApiPort,
                ]),
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 11.5,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(
                ClipboardData(text: profile.publicKeyOpenSsh),
              );
              if (dialogContext.mounted) {
                Navigator.pop(dialogContext);
                _showMessage(tr('公钥已复制。'));
              }
            },
            child: Text(tr('复制公钥')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(tr('完成')),
          ),
        ],
      ),
    );
  }

  void _showMessage(String message) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _ActiveRemotePanel extends StatelessWidget {
  const _ActiveRemotePanel({
    required this.profile,
    required this.busy,
    required this.disabled,
    required this.onUseLocal,
    required this.onShowKey,
  });

  final RemoteHostProfile profile;
  final bool busy;
  final bool disabled;
  final VoidCallback onUseLocal;
  final VoidCallback onShowKey;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      glowColor: AppColors.accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.language_rounded,
                  color: AppColors.accent,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.displayName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${profile.username}@${profile.host}:${profile.sshPort}',
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              Pill(
                label: tr('当前'),
                color: AppColors.accent,
                icon: Icons.check_circle_outline_rounded,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(
                Icons.verified_user_outlined,
                size: 14,
                color: AppColors.success,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  profile.isTrusted
                      ? trf('主机指纹已固定：{0}', [profile.knownHostKeyType ?? 'SSH'])
                      : tr('尚未固定主机指纹'),
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11,
                  ),
                ),
              ),
              TextButton(onPressed: onShowKey, child: Text(tr('查看公钥'))),
            ],
          ),
          const SizedBox(height: 4),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: disabled ? null : onUseLocal,
              icon: busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.laptop_mac_rounded),
              label: Text(busy ? tr('正在切回本机…') : tr('切回本机主机')),
            ),
          ),
        ],
      ),
    );
  }
}

class _RemoteHostCard extends StatelessWidget {
  const _RemoteHostCard({
    required this.profile,
    required this.active,
    required this.busy,
    required this.disabled,
    required this.onConnect,
    required this.onShowKey,
    required this.onDelete,
  });

  final RemoteHostProfile profile;
  final bool active;
  final bool busy;
  final bool disabled;
  final VoidCallback onConnect;
  final VoidCallback onShowKey;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      glowColor: active ? AppColors.accent : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.dns_outlined, color: AppColors.accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.displayName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${profile.username}@${profile.host}:${profile.sshPort} → 127.0.0.1:${profile.remoteApiPort}',
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              if (active)
                Pill(
                  label: tr('当前'),
                  color: AppColors.accent,
                  icon: Icons.check_circle_outline_rounded,
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(
                profile.isTrusted
                    ? Icons.verified_user_outlined
                    : Icons.gpp_maybe_outlined,
                size: 14,
                color: profile.isTrusted ? AppColors.success : AppColors.amber,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  profile.isTrusted ? tr('主机指纹已固定，连接时会校验') : tr('首次连接需要确认主机指纹'),
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11,
                  ),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: tr('查看公钥'),
                onPressed: onShowKey,
                icon: const Icon(Icons.key_outlined, size: 17),
                color: AppColors.textMuted,
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: tr('删除主机'),
                onPressed: disabled || active ? null : onDelete,
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                color: AppColors.textMuted,
              ),
            ],
          ),
          const SizedBox(height: 4),
          SizedBox(
            width: double.infinity,
            child: active
                ? OutlinedButton.icon(
                    onPressed: null,
                    icon: const Icon(Icons.check_rounded),
                    label: Text(tr('正在使用这台主机')),
                  )
                : FilledButton.icon(
                    onPressed: disabled ? null : onConnect,
                    icon: busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.link_rounded),
                    label: Text(busy ? tr('正在连接…') : tr('连接这台主机')),
                  ),
          ),
        ],
      ),
    );
  }
}

class _HostSecurityNote extends StatelessWidget {
  const _HostSecurityNote();

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.info_outline_rounded, size: 15, color: AppColors.textFaint),
        SizedBox(width: 8),
        Expanded(
          child: Text(
            tr(
              'SSH 只负责打开隧道，不替代主机内的 EVE 登录与数据权限校验。远程主机必须配置与 App 相同的 EVE_CLIENT_ID。主机管理员用 tooling/host/add-manager-key.sh 授权每个 App 生成的公钥。',
            ),
            style: TextStyle(
              color: AppColors.textFaint,
              fontSize: 10.5,
              height: 1.55,
            ),
          ),
        ),
      ],
    );
  }
}

class HostDraft {
  const HostDraft({
    required this.label,
    required this.host,
    required this.sshPort,
    required this.username,
    required this.remoteApiPort,
  });

  final String label;
  final String host;
  final int sshPort;
  final String username;
  final int remoteApiPort;
}

class _AddHostDialog extends StatefulWidget {
  const _AddHostDialog();

  @override
  State<_AddHostDialog> createState() => _AddHostDialogState();
}

class _AddHostDialogState extends State<_AddHostDialog> {
  final _formKey = GlobalKey<FormState>();
  final _label = TextEditingController();
  final _host = TextEditingController();
  final _username = TextEditingController(text: 'evelegion');
  final _sshPort = TextEditingController(text: '22');
  final _apiPort = TextEditingController(text: '17321');

  @override
  void dispose() {
    _label.dispose();
    _host.dispose();
    _username.dispose();
    _sshPort.dispose();
    _apiPort.dispose();
    super.dispose();
  }

  String? _portValidator(String? value) {
    final port = int.tryParse(value?.trim() ?? '');
    if (port == null || port < 1 || port > 65535) {
      return tr('请输入 1–65535 之间的端口');
    }
    return null;
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.pop(
      context,
      HostDraft(
        label: _label.text.trim(),
        host: _host.text.trim(),
        sshPort: int.parse(_sshPort.text.trim()),
        username: _username.text.trim(),
        remoteApiPort: int.parse(_apiPort.text.trim()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(tr('添加远程主机')),
      content: SizedBox(
        width: double.maxFinite,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('App 会生成一对新的 Ed25519 密钥。私钥只保存在系统安全存储中。'),
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11.5,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _label,
                  decoration: InputDecoration(
                    labelText: tr('显示名称（可选）'),
                    hintText: tr('例如：军团主机'),
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _host,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    labelText: tr('SSH 地址'),
                    hintText: tr('IP 或域名'),
                  ),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? tr('请输入主机地址')
                      : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _username,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(labelText: tr('SSH 用户名')),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? tr('请输入 SSH 用户名')
                      : null,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _sshPort,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: tr('SSH 端口')),
                        validator: _portValidator,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _apiPort,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: tr('主机 API 端口')),
                        validator: _portValidator,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  tr('主机 API 默认只监听 127.0.0.1:17321，经 SSH 隧道访问。'),
                  style: TextStyle(
                    color: AppColors.textFaint,
                    fontSize: 10.5,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('取消')),
        ),
        FilledButton(onPressed: _submit, child: Text(tr('生成密钥并添加'))),
      ],
    );
  }
}
