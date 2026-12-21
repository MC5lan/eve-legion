import 'dart:math';

import 'package:eve_core/eve_core.dart';

import 'eve_auth_presenter.dart';

import '../core/config/app_config.dart';
import '../l10n/l10n.dart';

class EveAuthException implements Exception {
  const EveAuthException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'EveAuthException($code): $message';
}

/// Native EVE SSO via an in-app WebView shell and PKCE, with the system
/// browser only as an error fallback. No client secret is used.
///
/// Login scopes and data scopes are deliberately separate:
/// - login proves identity to a host with the minimal role scope,
/// - data authorization asks the player to grant the corp data scopes again.
class EveAuthService {
  EveAuthService({
    EveOAuthClient? oauth,
    required this.presenter,
    String? clientId,
    String? redirectUri,
  }) : _oauth = oauth ?? EveOAuthClient(),
       _random = Random.secure(),
       clientId = clientId ?? const AppConfig().eveClientId,
       redirectUri = redirectUri ?? const AppConfig().eveRedirectUri;

  final EveOAuthClient _oauth;
  final EveAuthPresenter presenter;
  final Random _random;
  final String clientId;
  final String redirectUri;

  Future<EveTokenResponse> authorize(List<String> scopes) async {
    if (clientId.trim().isEmpty) {
      throw EveAuthException(
        'not_configured',
        tr('尚未配置 EVE_CLIENT_ID，无法发起 EVE 登录'),
      );
    }
    final pkce = generatePkcePair(random: _random);
    final state = generateOAuthState(
      List<int>.generate(32, (_) => _random.nextInt(256)),
    );
    final request = EveAuthorizationRequest(
      clientId: clientId,
      redirectUri: redirectUri,
      scopes: scopes,
      state: state,
      codeChallenge: pkce.challenge,
    );

    final String? rawCallback;
    try {
      rawCallback = await presenter.present(
        request.toUri(),
        callbackScheme: Uri.parse(redirectUri).scheme,
      );
    } on Object catch (error) {
      throw EveAuthException(
        'browser_cancelled',
        trf('EVE 登录窗口已关闭或失败 ({0})', [error.runtimeType]),
      );
    }
    if (rawCallback == null || rawCallback.isEmpty) {
      throw EveAuthException('browser_cancelled', tr('EVE 登录已取消'));
    }

    try {
      final callback = EveCallback.fromUri(Uri.parse(rawCallback));
      if (callback.state != state) {
        throw EveAuthException('state_mismatch', tr('EVE 登录回调状态不匹配，请重试'));
      }
      return await _oauth.exchangeCode(
        clientId: clientId,
        code: callback.code,
        codeVerifier: pkce.verifier,
        redirectUri: redirectUri,
      );
    } on EveAuthException {
      rethrow;
    } on EveSsoException catch (error) {
      throw EveAuthException(error.code, error.message);
    } on Object catch (error) {
      throw EveAuthException(
        'exchange_failed',
        trf('EVE 授权校验失败 ({0})', [error.runtimeType]),
      );
    }
  }
}
