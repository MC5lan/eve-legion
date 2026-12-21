class AppConfig {
  const AppConfig({
    this.eveClientId = const String.fromEnvironment(
      'EVE_CLIENT_ID',
      defaultValue: '9db63fb566314ec2ae8d8ffebd734efe',
    ),
    this.eveRedirectUri = const String.fromEnvironment(
      'EVE_REDIRECT_URI',
      defaultValue: 'eveauthlegion://sso/callback',
    ),
  });

  static const appVersion = '0.1.1';

  /// The public client id of the EVE Legion native EVE application is the
  /// default so local builds work out of the box. It can be overridden at build
  /// time with --dart-define=EVE_CLIENT_ID=...
  final String eveClientId;

  /// Must be registered as a callback URL in the EVE developer application.
  final String eveRedirectUri;

  bool get hasEveClientId => eveClientId.trim().isNotEmpty;
}
