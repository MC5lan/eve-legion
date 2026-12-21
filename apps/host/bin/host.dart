import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:eve_core/eve_core.dart';
import 'package:eve_host/eve_host.dart';

const _version = '0.1.0';

Future<void> main() async {
  final config = _HostEnvironment.fromPlatform();
  final databaseDirectory = File(config.databasePath).parent;
  await databaseDirectory.create(recursive: true);

  final database = HostDatabase.open(config.databasePath);
  final esi = EsiClient(
    baseUri: config.esiBaseUri,
    userAgent: config.userAgent,
  );
  final jwks = EveJwksClient();
  final verifier = EveJwtValidator(
    clientId: config.clientId,
    loadJwks: jwks.load,
  );
  final oauth = EveOAuthClient();
  final prices = FuzzworkPriceSource(userAgent: config.userAgent);
  final cipher = TokenCipher(config.tokenEncryptionKey);
  final sessions = SessionService(
    database,
    accessTokenTtl: config.accessTokenTtl,
    refreshTokenTtl: config.refreshTokenTtl,
  );
  final configModel = HostConfig(
    clientId: config.clientId,
    tokenEncryptionKey: config.tokenEncryptionKey,
    localSecret: config.localSecret,
    esiBaseUri: config.esiBaseUri,
    accessTokenTtl: config.accessTokenTtl,
    refreshTokenTtl: config.refreshTokenTtl,
    inviteTtl: config.inviteTtl,
  );
  final auth = AuthService(
    database,
    verifier: verifier,
    esi: esi,
    sessions: sessions,
  );
  final authorizations = AuthorizationService(
    database,
    clientId: config.clientId,
    verifier: verifier,
    oauth: oauth,
    cipher: cipher,
  );
  final workspaces = WorkspaceService(database, inviteTtl: config.inviteTtl);
  final data = HostDataService(database);
  final sync = SyncService(
    database,
    esi: esi,
    tokens: authorizations,
    prices: prices,
  );
  final api = HostApi(
    config: configModel,
    auth: auth,
    authorizations: authorizations,
    data: data,
    workspaces: workspaces,
    sessions: sessions,
    sync: sync,
    version: _version,
  );

  final server = await serveHostApi(
    api,
    address: InternetAddress(config.bindAddress),
    port: config.port,
  );
  stdout.writeln(
    'EVE Legion host $_version listening on '
    '${config.bindAddress}:${server.port}',
  );
  stdout.writeln(
    'Host API is loopback/SSH-only. Database: ${config.databasePath}',
  );

  var syncing = false;
  Future<void> runSync() async {
    if (syncing) return;
    syncing = true;
    try {
      final runs = await sync.syncAllDue();
      final failures = runs
          .expand((run) => run.resources)
          .where((result) => result.status == 'error')
          .length;
      if (runs.isNotEmpty) {
        stdout.writeln(
          'sync pass: ${runs.length} workspace(s), $failures resource error(s)',
        );
      }
    } on Object catch (error) {
      stderr.writeln('sync pass failed: ${error.runtimeType}');
    } finally {
      syncing = false;
    }
  }

  unawaited(runSync());
  final syncTimer = Timer.periodic(
    config.syncInterval,
    (_) => unawaited(runSync()),
  );

  final shutdown = Completer<void>();
  var stopping = false;
  Future<void> stop(ProcessSignal signal) async {
    if (stopping) return;
    stopping = true;
    stdout.writeln('received ${signal.toString()}; shutting down');
    syncTimer.cancel();
    await server.close(force: true);
    jwks.close();
    esi.close();
    oauth.close();
    prices.close();
    database.close();
    if (!shutdown.isCompleted) shutdown.complete();
  }

  final sigint = ProcessSignal.sigint.watch().listen(stop);
  final sigterm = ProcessSignal.sigterm.watch().listen(stop);
  await shutdown.future;
  await sigint.cancel();
  await sigterm.cancel();
}

class _HostEnvironment {
  const _HostEnvironment({
    required this.clientId,
    required this.tokenEncryptionKey,
    required this.databasePath,
    required this.bindAddress,
    required this.port,
    required this.esiBaseUri,
    required this.userAgent,
    required this.localSecret,
    required this.accessTokenTtl,
    required this.refreshTokenTtl,
    required this.inviteTtl,
    required this.syncInterval,
  });

  final String clientId;
  final List<int> tokenEncryptionKey;
  final String databasePath;
  final String bindAddress;
  final int port;
  final Uri esiBaseUri;
  final String userAgent;
  final String? localSecret;
  final Duration accessTokenTtl;
  final Duration refreshTokenTtl;
  final Duration inviteTtl;
  final Duration syncInterval;

  factory _HostEnvironment.fromPlatform() {
    final env = Platform.environment;
    final clientId = env['EVE_CLIENT_ID']?.trim();
    if (clientId == null || clientId.isEmpty) {
      throw StateError('EVE_CLIENT_ID is required');
    }
    final keyRaw = env['EVE_TOKEN_ENCRYPTION_KEY']?.trim();
    if (keyRaw == null || keyRaw.isEmpty) {
      throw StateError(
        'EVE_TOKEN_ENCRYPTION_KEY is required (base64, 32 bytes)',
      );
    }
    final key = base64Url.decode(base64Url.normalize(keyRaw));
    if (key.length != 32) {
      throw StateError(
        'EVE_TOKEN_ENCRYPTION_KEY must decode to exactly 32 bytes',
      );
    }

    final dbPath = env['EVE_HOST_DB']?.trim();
    final bind = env['EVE_HOST_BIND']?.trim() ?? '127.0.0.1';
    final port = int.tryParse(env['EVE_HOST_PORT']?.trim() ?? '') ?? 17321;
    final esiBase = Uri.parse(
      env['EVE_ESI_BASE_URL']?.trim() ?? 'https://esi.evetech.net/latest',
    );
    final userAgent =
        env['EVE_USER_AGENT']?.trim() ?? 'EveLegionHost/$_version';
    final localSecret = env['EVE_HOST_LOCAL_SECRET']?.trim();
    final syncSeconds =
        int.tryParse(env['EVE_SYNC_INTERVAL_SECONDS']?.trim() ?? '') ?? 60;
    return _HostEnvironment(
      clientId: clientId,
      tokenEncryptionKey: key,
      databasePath: dbPath == null || dbPath.isEmpty
          ? 'data/eve-legion.sqlite3'
          : dbPath,
      bindAddress: bind.isEmpty ? '127.0.0.1' : bind,
      port: port.clamp(1, 65535),
      esiBaseUri: esiBase,
      userAgent: userAgent,
      localSecret: localSecret == null || localSecret.isEmpty
          ? null
          : localSecret,
      accessTokenTtl: Duration(
        minutes:
            int.tryParse(env['EVE_ACCESS_TTL_MINUTES']?.trim() ?? '') ?? 60,
      ),
      refreshTokenTtl: Duration(
        days: int.tryParse(env['EVE_REFRESH_TTL_DAYS']?.trim() ?? '') ?? 30,
      ),
      inviteTtl: Duration(
        days: int.tryParse(env['EVE_INVITE_TTL_DAYS']?.trim() ?? '') ?? 7,
      ),
      syncInterval: Duration(seconds: syncSeconds < 5 ? 5 : syncSeconds),
    );
  }
}
