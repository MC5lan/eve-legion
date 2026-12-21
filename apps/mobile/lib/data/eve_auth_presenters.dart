import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:material_ui/material_ui.dart';

import '../core/navigation/app_navigator.dart';
import '../ui/screens/eve_login_webview_screen.dart';
import 'eve_auth_presenter.dart';

/// System browser fallback using the platform's OAuth-capable browser session.
class SystemBrowserEveAuthPresenter implements EveAuthPresenter {
  const SystemBrowserEveAuthPresenter();

  @override
  Future<String?> present(
    Uri authorizationUri, {
    required String callbackScheme,
  }) {
    return FlutterWebAuth2.authenticate(
      url: authorizationUri.toString(),
      callbackUrlScheme: callbackScheme,
    );
  }
}

/// Default product presenter: full-screen in-app WebView with a branded shell.
class InAppWebViewEveAuthPresenter implements EveAuthPresenter {
  InAppWebViewEveAuthPresenter({GlobalKey<NavigatorState>? navigatorKey})
    : _navigatorKey = navigatorKey ?? appNavigatorKey;

  final GlobalKey<NavigatorState> _navigatorKey;
  final EveAuthPresenter _fallback = const SystemBrowserEveAuthPresenter();

  @override
  Future<String?> present(
    Uri authorizationUri, {
    required String callbackScheme,
  }) {
    final navigator = _navigatorKey.currentState;
    if (navigator == null) {
      return _fallback.present(
        authorizationUri,
        callbackScheme: callbackScheme,
      );
    }
    return navigator.push<String>(
      MaterialPageRoute<String>(
        fullscreenDialog: true,
        builder: (_) => EveLoginWebViewScreen(
          authorizationUri: authorizationUri,
          callbackScheme: callbackScheme,
          systemBrowserFallback: () => _fallback.present(
            authorizationUri,
            callbackScheme: callbackScheme,
          ),
        ),
      ),
    );
  }
}
