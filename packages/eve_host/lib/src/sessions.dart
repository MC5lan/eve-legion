import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import 'database.dart';

class HostSessionTokens {
  const HostSessionTokens({
    required this.sessionId,
    required this.accessToken,
    required this.refreshToken,
    required this.accessExpiresAt,
    required this.refreshExpiresAt,
  });

  final String sessionId;
  final String accessToken;
  final String refreshToken;
  final DateTime accessExpiresAt;
  final DateTime refreshExpiresAt;
}

class HostSessionContext {
  const HostSessionContext({
    required this.sessionId,
    required this.accountId,
    required this.activeCharacterId,
  });

  final String sessionId;
  final String accountId;
  final int activeCharacterId;
}

/// Opaque host sessions. Access/refresh tokens are random and only their
/// SHA-256 hashes are stored. Refresh rotates both tokens.
class SessionService {
  SessionService(
    this.database, {
    this.accessTokenTtl = const Duration(hours: 1),
    this.refreshTokenTtl = const Duration(days: 30),
    Random? random,
    DateTime Function()? now,
  }) : _random = random ?? Random.secure(),
       _now = now ?? DateTime.now;

  final HostDatabase database;
  final Duration accessTokenTtl;
  final Duration refreshTokenTtl;
  final Random _random;
  final DateTime Function() _now;

  HostSessionTokens create({
    required String accountId,
    required int activeCharacterId,
    String? deviceName,
  }) {
    final sessionId = _randomToken(18);
    final accessToken = _randomToken(32);
    final refreshToken = _randomToken(32);
    final now = _now().toUtc();
    final accessExpiry = now.add(accessTokenTtl);
    final refreshExpiry = now.add(refreshTokenTtl);
    database.db.execute(
      '''
      INSERT INTO sessions (
        id, account_id, active_character_id, access_hash, refresh_hash,
        access_expires_at, refresh_expires_at, created_at, device_name
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''',
      [
        sessionId,
        accountId,
        activeCharacterId,
        _hash(accessToken),
        _hash(refreshToken),
        accessExpiry.millisecondsSinceEpoch,
        refreshExpiry.millisecondsSinceEpoch,
        now.millisecondsSinceEpoch,
        deviceName,
      ],
    );
    return HostSessionTokens(
      sessionId: sessionId,
      accessToken: accessToken,
      refreshToken: refreshToken,
      accessExpiresAt: accessExpiry,
      refreshExpiresAt: refreshExpiry,
    );
  }

  HostSessionContext? authenticate(String accessToken) {
    final rows = database.db.select(
      '''
      SELECT id, account_id, active_character_id, access_expires_at, revoked_at
      FROM sessions WHERE access_hash = ?
      ''',
      [_hash(accessToken)],
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    if (row['revoked_at'] != null) return null;
    final expires = DateTime.fromMillisecondsSinceEpoch(
      row['access_expires_at'] as int,
      isUtc: true,
    );
    if (!_now().toUtc().isBefore(expires)) return null;
    return HostSessionContext(
      sessionId: row['id'] as String,
      accountId: row['account_id'] as String,
      activeCharacterId: row['active_character_id'] as int,
    );
  }

  HostSessionTokens? refresh(String refreshToken) {
    final rows = database.db.select(
      '''
      SELECT id, account_id, active_character_id, refresh_expires_at, revoked_at
      FROM sessions WHERE refresh_hash = ?
      ''',
      [_hash(refreshToken)],
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    if (row['revoked_at'] != null) return null;
    final refreshExpiry = DateTime.fromMillisecondsSinceEpoch(
      row['refresh_expires_at'] as int,
      isUtc: true,
    );
    if (!_now().toUtc().isBefore(refreshExpiry)) return null;

    final sessionId = row['id'] as String;
    final accessToken = _randomToken(32);
    final newRefreshToken = _randomToken(32);
    final now = _now().toUtc();
    final newAccessExpiry = now.add(accessTokenTtl);
    final newRefreshExpiry = now.add(refreshTokenTtl);
    database.db.execute(
      '''
      UPDATE sessions
      SET access_hash = ?, refresh_hash = ?, access_expires_at = ?,
          refresh_expires_at = ?
      WHERE id = ? AND refresh_hash = ? AND revoked_at IS NULL
      ''',
      [
        _hash(accessToken),
        _hash(newRefreshToken),
        newAccessExpiry.millisecondsSinceEpoch,
        newRefreshExpiry.millisecondsSinceEpoch,
        sessionId,
        _hash(refreshToken),
      ],
    );
    final changed = database.db.updatedRows;
    if (changed == 0) return null;
    return HostSessionTokens(
      sessionId: sessionId,
      accessToken: accessToken,
      refreshToken: newRefreshToken,
      accessExpiresAt: newAccessExpiry,
      refreshExpiresAt: newRefreshExpiry,
    );
  }

  void revokeSession(String sessionId) {
    database.db.execute(
      'UPDATE sessions SET revoked_at = ? WHERE id = ? AND revoked_at IS NULL',
      [_now().toUtc().millisecondsSinceEpoch, sessionId],
    );
  }

  void revokeByAccess(String accessToken) {
    database.db.execute(
      'UPDATE sessions SET revoked_at = ? WHERE access_hash = ? AND revoked_at IS NULL',
      [_now().toUtc().millisecondsSinceEpoch, _hash(accessToken)],
    );
  }

  String _randomToken(int bytes) => base64Url
      .encode(List<int>.generate(bytes, (_) => _random.nextInt(256)))
      .replaceAll('=', '');

  static String _hash(String value) =>
      sha256.convert(utf8.encode(value)).toString();
}
