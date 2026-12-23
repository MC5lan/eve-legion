import 'package:web/web.dart' as web;

export 'secret_keys.dart';

/// Browser storage for web builds: localStorage is same-origin, survives
/// reloads and keeps the host session/selected workspace across EVE OAuth
/// redirects. It is only used over HTTPS in the server deployment.
class SecretStore {
  SecretStore([Object? _]);

  Future<String?> read(String key) async {
    try {
      return web.window.localStorage.getItem(key);
    } on Object {
      return null;
    }
  }

  Future<void> write(String key, String value) async {
    try {
      web.window.localStorage.setItem(key, value);
    } on Object {
      // Storage may be unavailable in private browsing; keep going in memory.
    }
  }

  Future<void> delete(String key) async {
    try {
      web.window.localStorage.removeItem(key);
    } on Object {
      // Ignore storage failures.
    }
  }
}
