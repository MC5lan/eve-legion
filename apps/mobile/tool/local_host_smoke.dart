import 'dart:io';

import 'package:eve_host/eve_host.dart';
import 'package:eve_legion_app/data/local_host_manager.dart';
import 'package:http/http.dart' as http;

/// Pure-Dart smoke test for the embedded host isolate.
///
/// It does not need the Flutter engine and can be run on a Linux build host:
/// `dart run apps/mobile/tool/local_host_smoke.dart`.
Future<void> main() async {
  final directory = await Directory.systemTemp.createTemp('eve_legion_host_');
  final manager = LocalHostManager();
  try {
    final info = await manager.start(
      clientId: 'smoke-client',
      dbPath: '${directory.path}/host.sqlite3',
      tokenEncryptionKey: List<int>.generate(32, (i) => i),
      localSecret: 'smoke-secret',
    );
    final uri = Uri.parse('http://127.0.0.1:${info.port}/v1/health');
    final denied = await http.get(uri);
    if (denied.statusCode != 401) {
      throw StateError(
        'Expected 401 without local secret, got ${denied.statusCode}',
      );
    }
    final allowed = await http.get(
      uri,
      headers: {HostConfig.localSecretHeader: 'smoke-secret'},
    );
    if (allowed.statusCode != 200) {
      throw StateError('Health check failed with HTTP ${allowed.statusCode}');
    }
    stdout.writeln('local host isolate health: ${allowed.body}');
  } finally {
    await manager.dispose();
    try {
      await directory.delete(recursive: true);
    } on FileSystemException {
      // The isolated host can briefly hold the SQLite WAL while shutting down.
    }
  }
}
