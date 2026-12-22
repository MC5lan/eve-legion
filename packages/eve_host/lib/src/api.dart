import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:eve_core/eve_core.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';

import 'auth.dart';
import 'authorizations.dart';
import 'config.dart';
import 'data.dart';
import 'errors.dart';
import 'sessions.dart';
import 'sync.dart';
import 'workspaces.dart';

class HostApi {
  HostApi({
    required this.config,
    required this.auth,
    required this.authorizations,
    required this.data,
    required this.workspaces,
    required this.sessions,
    required this.sync,
    this.version = '0.1.0',
  });

  final HostConfig config;
  final AuthService auth;
  final AuthorizationService authorizations;
  final HostDataService data;
  final WorkspaceService workspaces;
  final SessionService sessions;
  final SyncService sync;
  final String version;

  Handler get handler {
    final router = Router()
      ..get('/v1/health', _health)
      ..post('/v1/auth/eve', _loginWithEve)
      ..post('/v1/auth/refresh', _refresh)
      ..post('/v1/auth/logout', _logout)
      ..get('/v1/me', _me)
      ..post('/v1/workspaces', _createWorkspace)
      ..get('/v1/workspaces/<workspaceId>', _getWorkspace)
      ..get('/v1/workspaces/<workspaceId>/users', _listWorkspaceUsers)
      ..post('/v1/workspaces/<workspaceId>/invites', _createInvite)
      ..post('/v1/workspaces/<workspaceId>/authorizations', _authorizeData)
      ..get('/v1/workspaces/<workspaceId>/authorizations', _listAuthorizations)
      ..delete(
        '/v1/workspaces/<workspaceId>/authorizations/<authorizationId>',
        _revokeAuthorization,
      )
      ..post('/v1/invites/redeem', _redeemInvite)
      ..get('/v1/workspaces/<workspaceId>/sync-status', _syncStatus)
      ..post('/v1/workspaces/<workspaceId>/sync', _syncNow)
      ..get('/v1/workspaces/<workspaceId>/members', _members)
      ..get('/v1/workspaces/<workspaceId>/member-events', _memberEvents)
      ..get('/v1/workspaces/<workspaceId>/member-roles', _memberRoles)
      ..get('/v1/workspaces/<workspaceId>/member-titles', _memberTitles)
      ..get('/v1/workspaces/<workspaceId>/titles', _titles)
      ..get('/v1/workspaces/<workspaceId>/divisions', _divisions)
      ..get('/v1/workspaces/<workspaceId>/assets', _assets)
      ..get('/v1/workspaces/<workspaceId>/assets/groups', _assetGroups)
      ..get('/v1/workspaces/<workspaceId>/asset-events', _assetEvents)
      ..get('/v1/workspaces/<workspaceId>/wallets', _wallets)
      ..get('/v1/workspaces/<workspaceId>/wallet-journal', _walletJournal)
      ..get(
        '/v1/workspaces/<workspaceId>/wallet-transactions',
        _walletTransactions,
      )
      ..get('/v1/workspaces/<workspaceId>/structures', _structures)
      ..get('/v1/workspaces/<workspaceId>/alerts', _alerts)
      ..put(
        '/v1/workspaces/<workspaceId>/permissions/<accountId>/<moduleName>',
        _setOverride,
      );

    var pipeline = const Pipeline().addMiddleware(_errorMiddleware());
    final localSecret = config.localSecret;
    if (localSecret != null) {
      pipeline = pipeline.addMiddleware(_localSecretMiddleware(localSecret));
    }
    return pipeline.addHandler(router.call);
  }

  Response _health(Request request) {
    return _ok({
      'status': 'ok',
      'version': version,
      'mode': config.isLocal ? 'local' : 'remote',
    });
  }

  Future<Response> _loginWithEve(Request request) async {
    final body = await _readJson(request);
    final accessToken = _requireString(body, 'accessToken');
    final deviceName = body['deviceName'] is String
        ? body['deviceName'] as String
        : null;
    final HostLoginResult result = await auth.loginWithEve(
      accessToken,
      deviceName: deviceName,
    );
    return _ok({
      'tokens': _tokensToJson(result.tokens),
      'profile': result.profile.toJson(),
    });
  }

  Future<Response> _refresh(Request request) async {
    final body = await _readJson(request);
    final refreshToken = _requireString(body, 'refreshToken');
    final tokens = sessions.refresh(refreshToken);
    if (tokens == null) {
      throw const HostError(
        401,
        'invalid_refresh_token',
        'Refresh token is invalid, expired or was already used',
      );
    }
    return _ok({'tokens': _tokensToJson(tokens)});
  }

  Future<Response> _logout(Request request) async {
    final session = _requireSession(request);
    sessions.revokeSession(session.sessionId);
    return _ok({'loggedOut': true});
  }

  Future<Response> _me(Request request) async {
    final session = _requireSession(request);
    return _ok(
      auth.profile(session.accountId, session.activeCharacterId).toJson(),
    );
  }

  Future<Response> _createWorkspace(Request request) async {
    final session = _requireSession(request);
    final workspace = workspaces.createWorkspace(
      accountId: session.accountId,
      activeCharacterId: session.activeCharacterId,
    );
    return _ok(workspace.toJson(), status: 201);
  }

  Future<Response> _getWorkspace(Request request, String workspaceId) async {
    final session = _requireSession(request);
    final access = workspaces.getAccess(
      accountId: session.accountId,
      activeCharacterId: session.activeCharacterId,
      workspaceId: workspaceId,
    );
    return _ok(access.toJson());
  }

  Future<Response> _listWorkspaceUsers(
    Request request,
    String workspaceId,
  ) async {
    final session = _requireSession(request);
    final members = workspaces.listMembers(
      accountId: session.accountId,
      activeCharacterId: session.activeCharacterId,
      workspaceId: workspaceId,
    );
    return _ok(members.map((m) => m.toJson()).toList());
  }

  Future<Response> _syncStatus(Request request, String workspaceId) async {
    final session = _requireSession(request);
    workspaces.getAccess(
      accountId: session.accountId,
      activeCharacterId: session.activeCharacterId,
      workspaceId: workspaceId,
    );
    return _ok(data.syncStatus(workspaceId));
  }

  Future<Response> _syncNow(Request request, String workspaceId) async {
    final access = _requireWorkspaceAccess(request, workspaceId, null);
    if (!access.isAdmin) {
      throw const HostError(
        403,
        'workspace_admin_required',
        'Workspace administrator permission is required',
      );
    }
    final result = await sync.syncWorkspace(workspaceId, force: true);
    return _ok(result.toJson());
  }

  Future<Response> _members(Request request, String workspaceId) async {
    _requireWorkspaceAccess(request, workspaceId, EveDataModule.members);
    return _ok(data.members(workspaceId));
  }

  Future<Response> _memberRoles(Request request, String workspaceId) async {
    _requireWorkspaceAccess(request, workspaceId, EveDataModule.memberRoles);
    return _ok(data.memberRoles(workspaceId));
  }

  Future<Response> _titles(Request request, String workspaceId) async {
    _requireWorkspaceAccess(request, workspaceId, EveDataModule.titles);
    return _ok(data.titles(workspaceId));
  }

  Future<Response> _memberTitles(Request request, String workspaceId) async {
    _requireWorkspaceAccess(request, workspaceId, EveDataModule.memberTitles);
    return _ok(data.memberTitles(workspaceId));
  }

  Future<Response> _divisions(Request request, String workspaceId) async {
    _requireWorkspaceAccess(request, workspaceId, EveDataModule.divisions);
    return _ok(data.divisions(workspaceId));
  }

  Future<Response> _memberEvents(Request request, String workspaceId) async {
    _requireWorkspaceAccess(request, workspaceId, EveDataModule.members);
    return _ok(
      data.memberEvents(
        workspaceId,
        limit: _intQuery(request, 'limit', 100, 1, 500),
      ),
    );
  }

  Future<Response> _assets(Request request, String workspaceId) async {
    _requireWorkspaceAccess(request, workspaceId, EveDataModule.assets);
    final limit = _intQuery(request, 'limit', 50, 1, 200);
    final offset = _intQuery(request, 'offset', 0, 0, 1000000000);
    return _ok(
      data.assets(
        workspaceId,
        limit: limit,
        offset: offset,
        q: _searchQuery(request),
        locationId: _optionalIntQuery(request, 'location_id'),
      ),
    );
  }

  Future<Response> _assetGroups(Request request, String workspaceId) async {
    _requireWorkspaceAccess(request, workspaceId, EveDataModule.assets);
    final summary =
        (data.assets(workspaceId, limit: 1)['summary'] as Map<String, Object?>?)
            ?.cast<String, Object?>() ??
        const <String, Object?>{};
    return _ok({'summary': summary, 'systems': data.assetGroups(workspaceId)});
  }

  Future<Response> _assetEvents(Request request, String workspaceId) async {
    _requireWorkspaceAccess(request, workspaceId, EveDataModule.assets);
    return _ok(
      data.assetEvents(
        workspaceId,
        limit: _intQuery(request, 'limit', 100, 1, 500),
      ),
    );
  }

  Future<Response> _wallets(Request request, String workspaceId) async {
    _requireWorkspaceAccess(request, workspaceId, EveDataModule.wallets);
    return _ok(data.wallets(workspaceId));
  }

  Future<Response> _alerts(Request request, String workspaceId) async {
    final access = _requireWorkspaceAccess(request, workspaceId, null);
    return _ok(
      data.alerts(
        workspaceId,
        visibleModules: {
          for (final module in access.effectiveModules) module.name,
        },
        isAdmin: access.isAdmin,
      ),
    );
  }

  Future<Response> _walletJournal(Request request, String workspaceId) async {
    _requireWorkspaceAccess(request, workspaceId, EveDataModule.wallets);
    return _ok(
      data.walletJournal(
        workspaceId,
        division: _divisionQuery(request),
        limit: _intQuery(request, 'limit', 100, 1, 200),
        offset: _intQuery(request, 'offset', 0, 0, 1000000000),
        q: _searchQuery(request),
      ),
    );
  }

  Future<Response> _walletTransactions(
    Request request,
    String workspaceId,
  ) async {
    _requireWorkspaceAccess(request, workspaceId, EveDataModule.wallets);
    return _ok(
      data.walletTransactions(
        workspaceId,
        division: _divisionQuery(request),
        limit: _intQuery(request, 'limit', 100, 1, 200),
        offset: _intQuery(request, 'offset', 0, 0, 1000000000),
        q: _searchQuery(request),
      ),
    );
  }

  Future<Response> _structures(Request request, String workspaceId) async {
    _requireWorkspaceAccess(request, workspaceId, EveDataModule.structures);
    return _ok(data.structures(workspaceId));
  }

  Future<Response> _createInvite(Request request, String workspaceId) async {
    final session = _requireSession(request);
    final body = await _readJson(request);
    final invite = workspaces.createInvite(
      accountId: session.accountId,
      activeCharacterId: session.activeCharacterId,
      workspaceId: workspaceId,
      isAdmin: body['isAdmin'] == true,
    );
    return _ok(invite.toJson(), status: 201);
  }

  Future<Response> _redeemInvite(Request request) async {
    final session = _requireSession(request);
    final body = await _readJson(request);
    final code = _requireString(body, 'code');
    final workspace = workspaces.redeemInvite(
      accountId: session.accountId,
      activeCharacterId: session.activeCharacterId,
      code: code,
    );
    return _ok(workspace.toJson());
  }

  Future<Response> _setOverride(
    Request request,
    String workspaceId,
    String accountId,
    String moduleName,
  ) async {
    final session = _requireSession(request);
    final body = await _readJson(request);
    final effect = _requireString(body, 'effect');
    final reason = body['reason'] is String ? body['reason'] as String : null;
    workspaces.setOverride(
      accountId: session.accountId,
      activeCharacterId: session.activeCharacterId,
      workspaceId: workspaceId,
      targetAccountId: accountId,
      moduleName: moduleName,
      effectName: effect,
      reason: reason,
    );
    final target = workspaces.memberAccess(workspaceId, accountId);
    return _ok(target.toJson());
  }

  Future<Response> _authorizeData(Request request, String workspaceId) async {
    final session = _requireSession(request);
    final body = await _readJson(request);
    final accessToken = _requireString(body, 'accessToken');
    final refreshToken = _requireString(body, 'refreshToken');
    final authorization = await authorizations.authorize(
      accountId: session.accountId,
      activeCharacterId: session.activeCharacterId,
      workspaceId: workspaceId,
      eveAccessToken: accessToken,
      eveRefreshToken: refreshToken,
    );
    return _ok(authorization.toJson(), status: 201);
  }

  Future<Response> _listAuthorizations(
    Request request,
    String workspaceId,
  ) async {
    final session = _requireSession(request);
    final list = authorizations.list(
      accountId: session.accountId,
      activeCharacterId: session.activeCharacterId,
      workspaceId: workspaceId,
    );
    return _ok(list.map((a) => a.toJson()).toList());
  }

  Future<Response> _revokeAuthorization(
    Request request,
    String workspaceId,
    String authorizationId,
  ) async {
    final session = _requireSession(request);
    authorizations.revoke(
      accountId: session.accountId,
      activeCharacterId: session.activeCharacterId,
      workspaceId: workspaceId,
      authorizationId: authorizationId,
    );
    return _ok({'revoked': true});
  }

  HostSessionContext _requireSession(Request request) {
    final header = request.headers['authorization'];
    if (header == null || !header.startsWith('Bearer ')) {
      throw const HostError(401, 'unauthorized', 'Bearer token is required');
    }
    final token = header.substring('Bearer '.length).trim();
    final session = sessions.authenticate(token);
    if (session == null) {
      throw const HostError(
        401,
        'unauthorized',
        'Session is invalid or expired',
      );
    }
    return session;
  }

  HostWorkspaceAccess _requireWorkspaceAccess(
    Request request,
    String workspaceId,
    EveDataModule? module,
  ) {
    final session = _requireSession(request);
    final access = workspaces.getAccess(
      accountId: session.accountId,
      activeCharacterId: session.activeCharacterId,
      workspaceId: workspaceId,
    );
    if (module != null && !access.effectiveModules.contains(module)) {
      throw HostError(
        403,
        'module_not_visible',
        'This EVE character role cannot view ${module.name} data',
      );
    }
    return access;
  }
}

Future<HttpServer> serveHostApi(
  HostApi api, {
  InternetAddress? address,
  int port = 17321,
}) {
  return shelf_io.serve(
    api.handler,
    address ?? InternetAddress.loopbackIPv4,
    port,
  );
}

Map<String, Object?> _tokensToJson(HostSessionTokens tokens) => {
  'sessionId': tokens.sessionId,
  'accessToken': tokens.accessToken,
  'refreshToken': tokens.refreshToken,
  'accessExpiresAt': tokens.accessExpiresAt.toIso8601String(),
  'refreshExpiresAt': tokens.refreshExpiresAt.toIso8601String(),
};

Middleware _localSecretMiddleware(String expected) {
  return (inner) => (request) {
    final provided = request.headers[HostConfig.localSecretHeader];
    if (provided != expected) {
      return _error(
        401,
        'local_host_secret_required',
        'Request did not come from the local app host',
      );
    }
    return inner(request);
  };
}

Middleware _errorMiddleware() {
  return (inner) => (request) async {
    try {
      return await inner(request);
    } on HostError catch (error) {
      return _error(error.statusCode, error.code, error.message);
    } on FormatException {
      return _error(400, 'invalid_json', 'Request body is not valid JSON');
    } on Object catch (error) {
      // Log only the error type. Request bodies may contain tokens.
      stderr.writeln('Unhandled host error: ${error.runtimeType}');
      return _error(500, 'internal_error', 'Internal host error');
    }
  };
}

Future<Map<String, dynamic>> _readJson(Request request) async {
  final text = await request.readAsString();
  if (text.trim().isEmpty) return <String, dynamic>{};
  final decoded = jsonDecode(text);
  if (decoded is! Map<String, dynamic>) {
    throw const HostError(400, 'invalid_json', 'JSON body must be an object');
  }
  return decoded;
}

String _requireString(Map<String, dynamic> body, String key) {
  final value = body[key];
  if (value is! String || value.isEmpty) {
    throw HostError(400, 'missing_$key', 'Field $key is required');
  }
  return value;
}

Response _ok(Object? data, {int status = 200}) {
  return Response(
    status,
    body: jsonEncode({'data': data}),
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
}

Response _error(int status, String code, String message) {
  return Response(
    status,
    body: jsonEncode({
      'error': {'code': code, 'message': message},
    }),
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
}

int? _divisionQuery(Request request) {
  final raw = request.url.queryParameters['division'];
  if (raw == null || raw.isEmpty) return null;
  final parsed = int.tryParse(raw);
  if (parsed == null || parsed < 1 || parsed > 7) {
    throw const HostError(
      400,
      'invalid_division',
      'Wallet division must be between 1 and 7',
    );
  }
  return parsed;
}

int? _optionalIntQuery(Request request, String name) {
  final raw = request.url.queryParameters[name];
  if (raw == null || raw.trim().isEmpty) return null;
  final parsed = int.tryParse(raw.trim());
  if (parsed == null || parsed < 0) {
    throw HostError(400, 'invalid_$name', 'Query parameter $name is invalid');
  }
  return parsed;
}

String? _searchQuery(Request request) {
  final raw = request.url.queryParameters['q'];
  if (raw == null) return null;
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  return trimmed.length > 80 ? trimmed.substring(0, 80) : trimmed;
}

int _intQuery(Request request, String name, int fallback, int min, int max) {
  final raw = request.url.queryParameters[name];
  if (raw == null) return fallback;
  final parsed = int.tryParse(raw);
  if (parsed == null) return fallback;
  return parsed.clamp(min, max);
}
