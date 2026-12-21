import 'dart:async';
import 'dart:isolate';

import 'package:eve_core/eve_core.dart';
import 'package:eve_host/eve_host.dart';

class LocalHostInfo {
  const LocalHostInfo({required this.port, required this.secret});

  final int port;
  final String secret;

  Uri get baseUri => Uri.parse('http://127.0.0.1:$port');
}

class LocalHostException implements Exception {
  const LocalHostException(this.message);

  final String message;

  @override
  String toString() => 'LocalHostException: $message';
}

/// Runs the same host used by remote deployments inside an isolate.
class LocalHostManager {
  Isolate? _isolate;
  ReceivePort? _replyPort;
  StreamSubscription<Object?>? _subscription;

  Future<LocalHostInfo> start({
    required String clientId,
    required String dbPath,
    required List<int> tokenEncryptionKey,
    required String localSecret,
    String version = '0.1.0',
  }) async {
    if (_isolate != null) {
      throw const LocalHostException('Local host is already running');
    }
    final reply = ReceivePort();
    final ready = Completer<LocalHostInfo>();
    final subscription = reply.listen((message) {
      if (ready.isCompleted) return;
      if (message is Map && message['type'] == 'ready') {
        ready.complete(
          LocalHostInfo(port: message['port'] as int, secret: localSecret),
        );
      } else if (message is Map && message['type'] == 'error') {
        ready.completeError(
          LocalHostException(message['message'] as String? ?? 'Unknown error'),
        );
      } else if (message is List && message.isNotEmpty) {
        ready.completeError(
          LocalHostException('Local host crashed: ${message.first}'),
        );
      }
    });

    final isolate = await Isolate.spawn<Map<String, Object?>>(
      _localHostEntry,
      {
        'reply': reply.sendPort,
        'clientId': clientId,
        'dbPath': dbPath,
        'tokenEncryptionKey': tokenEncryptionKey,
        'localSecret': localSecret,
        'version': version,
      },
      onError: reply.sendPort,
      errorsAreFatal: true,
    );

    try {
      final info = await ready.future.timeout(const Duration(seconds: 20));
      _isolate = isolate;
      _replyPort = reply;
      _subscription = subscription;
      return info;
    } on Object {
      isolate.kill(priority: Isolate.immediate);
      await subscription.cancel();
      reply.close();
      rethrow;
    }
  }

  Future<void> dispose() async {
    _isolate?.kill(priority: Isolate.immediate);
    _isolate = null;
    await _subscription?.cancel();
    _subscription = null;
    _replyPort?.close();
    _replyPort = null;
  }
}

Future<void> _localHostEntry(Map<String, Object?> args) async {
  final reply = args['reply'] as SendPort;
  HostDatabase? database;
  EsiClient? esi;
  EveJwksClient? jwks;
  EveOAuthClient? oauth;
  try {
    final clientId = args['clientId'] as String;
    final dbPath = args['dbPath'] as String;
    final localSecret = args['localSecret'] as String;
    final tokenEncryptionKey = (args['tokenEncryptionKey'] as List).cast<int>();
    final version = args['version'] as String? ?? '0.1.0';

    database = HostDatabase.open(dbPath);
    esi = EsiClient(userAgent: 'EveLegionApp/$version');
    jwks = EveJwksClient();
    oauth = EveOAuthClient();
    final verifier = EveJwtValidator(clientId: clientId, loadJwks: jwks.load);
    final cipher = TokenCipher(tokenEncryptionKey);
    final sessions = SessionService(database);
    final auth = AuthService(
      database,
      verifier: verifier,
      esi: esi,
      sessions: sessions,
    );
    final authorizations = AuthorizationService(
      database,
      clientId: clientId,
      verifier: verifier,
      oauth: oauth,
      cipher: cipher,
    );
    final workspaces = WorkspaceService(
      database,
      inviteTtl: const Duration(days: 7),
    );
    final data = HostDataService(database);
    final prices = FuzzworkPriceSource(userAgent: 'EveLegionApp/$version');
    final sync = SyncService(
      database,
      esi: esi,
      tokens: authorizations,
      prices: prices,
    );
    final config = HostConfig(
      clientId: clientId,
      tokenEncryptionKey: tokenEncryptionKey,
      localSecret: localSecret,
    );
    final api = HostApi(
      config: config,
      auth: auth,
      authorizations: authorizations,
      data: data,
      workspaces: workspaces,
      sessions: sessions,
      sync: sync,
      version: version,
    );
    final server = await serveHostApi(api, port: 0);
    reply.send({'type': 'ready', 'port': server.port});

    var syncing = false;
    Future<void> runSync() async {
      if (syncing) return;
      syncing = true;
      try {
        await sync.syncAllDue();
      } on Object {
        // The host API exposes sync errors per resource; do not spam logs here.
      } finally {
        syncing = false;
      }
    }

    unawaited(runSync());
    Timer.periodic(const Duration(seconds: 60), (_) => unawaited(runSync()));
  } on Object catch (error) {
    reply.send({'type': 'error', 'message': '${error.runtimeType}: $error'});
    database?.close();
    jwks?.close();
    esi?.close();
    oauth?.close();
    rethrow;
  }
}
