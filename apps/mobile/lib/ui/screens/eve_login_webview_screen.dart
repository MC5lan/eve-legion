import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../widgets/space_backdrop.dart';

/// Branded in-app shell around EVE's official SSO page.
///
/// The WebView loads only the official EVE authorization flow. No CSS or
/// JavaScript is injected into the login page and no credentials pass through
/// EVE Legion code. The custom-scheme callback is intercepted before the WebView
/// leaves the page.
class EveLoginWebViewScreen extends StatefulWidget {
  const EveLoginWebViewScreen({
    super.key,
    required this.authorizationUri,
    required this.callbackScheme,
    required this.systemBrowserFallback,
  });

  final Uri authorizationUri;
  final String callbackScheme;
  final Future<String?> Function() systemBrowserFallback;

  @override
  State<EveLoginWebViewScreen> createState() => _EveLoginWebViewScreenState();
}

class _EveLoginWebViewScreenState extends State<EveLoginWebViewScreen> {
  late final WebViewController _controller;
  bool _loading = true;
  double _progress = 0;
  bool _failed = false;
  String? _errorMessage;
  bool _completed = false;
  bool _fallbackRunning = false;
  String _origin = 'login.eveonline.com';

  bool _isCallback(String url) {
    try {
      return Uri.parse(url).scheme == widget.callbackScheme;
    } on FormatException {
      return false;
    }
  }

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (progress) {
            if (!mounted) return;
            setState(() => _progress = progress / 100);
          },
          onPageStarted: (url) {
            if (_isCallback(url)) {
              _finish(url);
              return;
            }
            if (!mounted) return;
            final host = Uri.tryParse(url)?.host;
            setState(() {
              _loading = true;
              _failed = false;
              _errorMessage = null;
              if (host != null && host.isNotEmpty) _origin = host;
            });
          },
          onPageFinished: (url) {
            if (!mounted) return;
            final host = Uri.tryParse(url)?.host;
            setState(() {
              _loading = false;
              _progress = 1;
              if (host != null && host.isNotEmpty) _origin = host;
            });
          },
          onUrlChange: (change) {
            final url = change.url;
            if (url == null) return;
            if (_isCallback(url)) {
              _finish(url);
              return;
            }
            final host = Uri.tryParse(url)?.host;
            if (host != null && host.isNotEmpty && mounted) {
              setState(() => _origin = host);
            }
          },
          onNavigationRequest: (request) {
            if (_isCallback(request.url)) {
              _finish(request.url);
              return NavigationDecision.prevent;
            }
            final uri = Uri.tryParse(request.url);
            if (uri != null &&
                uri.scheme != 'https' &&
                uri.scheme != 'http' &&
                uri.scheme != 'about') {
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
          onWebResourceError: (error) {
            if (error.url != null && _isCallback(error.url!)) {
              _finish(error.url!);
              return;
            }
            if (!mounted || error.isForMainFrame == false) return;
            setState(() {
              _loading = false;
              _failed = true;
              _errorMessage = error.description;
            });
          },
        ),
      )
      ..loadRequest(widget.authorizationUri);
  }

  void _finish(String callbackUrl) {
    if (_completed || !mounted) return;
    _completed = true;
    Navigator.of(context).pop(callbackUrl);
  }

  Future<void> _retry() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _failed = false;
      _errorMessage = null;
      _progress = 0;
    });
    await _controller.loadRequest(widget.authorizationUri);
  }

  Future<void> _useSystemBrowser() async {
    if (_fallbackRunning) return;
    setState(() => _fallbackRunning = true);
    try {
      final callback = await widget.systemBrowserFallback();
      if (!mounted) return;
      if (callback != null && callback.isNotEmpty) {
        _finish(callback);
      } else {
        setState(() {
          _fallbackRunning = false;
          _failed = true;
          _errorMessage = '系统浏览器登录尚未完成。';
        });
      }
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _fallbackRunning = false;
        _failed = true;
        _errorMessage = '无法启动系统浏览器登录（${error.runtimeType}）。';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.voidSpace,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF02040A), Color(0xFF071122), Color(0xFF040812)],
            stops: [0, 0.45, 1],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: '关闭登录',
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                    const SizedBox(width: 2),
                    const BrandMark(size: 30),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'EVE Legion 安全登录',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              const Icon(
                                Icons.lock_outline_rounded,
                                size: 11,
                                color: AppColors.success,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  _origin,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 10.5,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 5),
                              const Text(
                                '· 官方页面',
                                style: TextStyle(
                                  color: AppColors.textFaint,
                                  fontSize: 10.5,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: '刷新登录页',
                      onPressed: _loading ? null : _retry,
                      icon: const Icon(Icons.refresh_rounded, size: 19),
                    ),
                  ],
                ),
              ),
              if (_loading && _progress > 0 && _progress < 1)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: _progress,
                      minHeight: 2,
                      backgroundColor: AppColors.line,
                      color: AppColors.accent,
                    ),
                  ),
                ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(
                          color: AppColors.accent.withValues(alpha: 0.28),
                        ),
                      ),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          WebViewWidget(controller: _controller),
                          if (_loading) const _PageLoadingOverlay(),
                          if (_failed)
                            _ErrorOverlay(
                              message: _errorMessage ?? '登录页面加载失败，请稍后重试。',
                              onRetry: _retry,
                              onSystemBrowser: _fallbackRunning
                                  ? null
                                  : _useSystemBrowser,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(22, 2, 22, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.verified_user_outlined,
                      size: 13,
                      color: AppColors.textFaint,
                    ),
                    SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        '登录页面由 EVE Online 官方提供。EVE Legion 不会读取或保存你的 EVE 密码；只保存你授权后主机可使用的访问凭据。',
                        style: TextStyle(
                          color: AppColors.textFaint,
                          fontSize: 10,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PageLoadingOverlay extends StatelessWidget {
  const _PageLoadingOverlay();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFFF7F8FA),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(strokeWidth: 2.5),
            const SizedBox(height: 14),
            Text(
              '正在打开 EVE 官方登录…',
              style: TextStyle(
                color: Colors.grey.shade700,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorOverlay extends StatelessWidget {
  const _ErrorOverlay({
    required this.message,
    required this.onRetry,
    required this.onSystemBrowser,
  });

  final String message;
  final Future<void> Function() onRetry;
  final Future<void> Function()? onSystemBrowser;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF050912).withValues(alpha: 0.96),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: GlassPanel(
            glowColor: AppColors.danger,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(
                  Icons.cloud_off_rounded,
                  color: AppColors.danger,
                  size: 30,
                ),
                const SizedBox(height: 10),
                const Text(
                  '无法加载 EVE 登录页',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 7),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11.5,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: () => unawaited(onRetry()),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('重新加载'),
                ),
                if (onSystemBrowser != null) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () => unawaited(onSystemBrowser!()),
                    icon: const Icon(Icons.open_in_browser_rounded),
                    label: const Text('使用系统浏览器（备用）'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
