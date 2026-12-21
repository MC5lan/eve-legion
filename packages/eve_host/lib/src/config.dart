class HostConfig {
  const HostConfig({
    required this.clientId,
    required this.tokenEncryptionKey,
    this.localSecret,
    this.esiBaseUri,
    this.accessTokenTtl = const Duration(hours: 1),
    this.refreshTokenTtl = const Duration(days: 30),
    this.inviteTtl = const Duration(days: 7),
  });

  final String clientId;

  /// 32-byte key used to encrypt EVE refresh/access tokens at rest.
  final List<int> tokenEncryptionKey;

  /// Required when the host runs inside the app. When set, every request must
  /// include it in [localSecretHeader]. Remote hosts use SSH + host sessions.
  final String? localSecret;
  final Uri? esiBaseUri;
  final Duration accessTokenTtl;
  final Duration refreshTokenTtl;
  final Duration inviteTtl;

  bool get isLocal => localSecret != null;

  static const localSecretHeader = 'x-evelegion-host-secret';
}
