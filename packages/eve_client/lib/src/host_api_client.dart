import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

class HostApiException implements Exception {
  const HostApiException(this.statusCode, this.code, this.message);

  final int statusCode;
  final String code;
  final String message;

  @override
  String toString() => 'HostApiException($statusCode $code): $message';
}

/// HTTP client for a local or SSH-tunneled EVE Legion host.
///
/// The host base URI is always loopback: either the embedded local host or a
/// local port forwarded through SSH. Access tokens are refreshed on a 401 and
/// the callback lets the app persist rotated tokens in secure storage.
class HostApiClient {
  HostApiClient({
    required this.baseUri,
    http.Client? httpClient,
    this.localSecret,
    this.onSessionChanged,
    HostSession? session,
  }) : _http = httpClient ?? http.Client(),
       _session = session;

  final Uri baseUri;
  final String? localSecret;
  final http.Client _http;
  HostSession? _session;
  void Function(HostSession?)? onSessionChanged;
  static const localSecretHeader = 'x-evelegion-host-secret';

  HostSession? get session => _session;

  void setSession(HostSession? session) {
    _session = session;
    onSessionChanged?.call(session);
  }

  Future<LoginResult> loginWithEve(String accessToken) async {
    final data = await _send(
      'POST',
      '/v1/auth/eve',
      body: {'accessToken': accessToken},
      authenticated: false,
    );
    final result = LoginResult(
      session: HostSession.fromJson(
        (data as Map<String, dynamic>)['tokens'] as Map<String, dynamic>,
      ),
      profile: HostUserProfile.fromJson(
        data['profile'] as Map<String, dynamic>,
      ),
    );
    setSession(result.session);
    return result;
  }

  Future<HostUserProfile> me() async {
    final data = await _send('GET', '/v1/me');
    return HostUserProfile.fromJson(data as Map<String, dynamic>);
  }

  Future<void> logout() async {
    await _send('POST', '/v1/auth/logout');
    setSession(null);
  }

  /// Reads the loopback host health document without a host session.
  ///
  /// This is used to validate an SSH tunnel before switching the app to a
  /// remote host. It still sends the local secret when one is configured.
  Future<void> health() async {
    await _send('GET', '/v1/health', authenticated: false, allowRefresh: false);
  }

  Future<WorkspaceSummary> createWorkspace() async {
    final data = await _send('POST', '/v1/workspaces');
    return WorkspaceSummary.fromJson(data as Map<String, dynamic>);
  }

  Future<WorkspaceAccess> getWorkspace(String workspaceId) async {
    final data = await _send('GET', '/v1/workspaces/$workspaceId');
    return WorkspaceAccess.fromJson(data as Map<String, dynamic>);
  }

  Future<List<WorkspaceMember>> listWorkspaceUsers(String workspaceId) async {
    final data = await _send('GET', '/v1/workspaces/$workspaceId/users');
    return [
      for (final item in data as List)
        WorkspaceMember.fromJson(item as Map<String, dynamic>),
    ];
  }

  Future<HostInvite> createInvite(
    String workspaceId, {
    bool isAdmin = false,
  }) async {
    final data = await _send(
      'POST',
      '/v1/workspaces/$workspaceId/invites',
      body: {'isAdmin': isAdmin},
    );
    return HostInvite.fromJson(data as Map<String, dynamic>);
  }

  Future<WorkspaceSummary> redeemInvite(String code) async {
    final data = await _send(
      'POST',
      '/v1/invites/redeem',
      body: {'code': code},
    );
    return WorkspaceSummary.fromJson(data as Map<String, dynamic>);
  }

  Future<WorkspaceAccess> setOverride({
    required String workspaceId,
    required String accountId,
    required String moduleName,
    required String effect,
    String? reason,
  }) async {
    final data = await _send(
      'PUT',
      '/v1/workspaces/$workspaceId/permissions/$accountId/$moduleName',
      body: {'effect': effect, if (reason != null) 'reason': reason},
    );
    return WorkspaceAccess.fromJson(data as Map<String, dynamic>);
  }

  Future<HostAuthorization> authorizeData({
    required String workspaceId,
    required String accessToken,
    required String refreshToken,
  }) async {
    final data = await _send(
      'POST',
      '/v1/workspaces/$workspaceId/authorizations',
      body: {'accessToken': accessToken, 'refreshToken': refreshToken},
    );
    return HostAuthorization.fromJson(data as Map<String, dynamic>);
  }

  Future<List<HostAuthorization>> listAuthorizations(String workspaceId) async {
    final data = await _send(
      'GET',
      '/v1/workspaces/$workspaceId/authorizations',
    );
    return [
      for (final item in data as List)
        HostAuthorization.fromJson(item as Map<String, dynamic>),
    ];
  }

  Future<void> revokeAuthorization({
    required String workspaceId,
    required String authorizationId,
  }) async {
    await _send(
      'DELETE',
      '/v1/workspaces/$workspaceId/authorizations/$authorizationId',
    );
  }

  Future<List<SyncResourceStatus>> syncStatus(String workspaceId) async {
    final data = await _send('GET', '/v1/workspaces/$workspaceId/sync-status');
    return [
      for (final item in data as List)
        SyncResourceStatus.fromJson(item as Map<String, dynamic>),
    ];
  }

  Future<SyncRunResult> triggerSync(String workspaceId) async {
    final data = await _send('POST', '/v1/workspaces/$workspaceId/sync');
    return SyncRunResult.fromJson(data as Map<String, dynamic>);
  }

  Future<List<HostMember>> members(String workspaceId) async {
    final data = await _send('GET', '/v1/workspaces/$workspaceId/members');
    return [
      for (final item in data as List)
        HostMember.fromJson(item as Map<String, dynamic>),
    ];
  }

  Future<List<HostMemberEvent>> memberEvents(
    String workspaceId, {
    int limit = 100,
  }) async {
    final data = await _send(
      'GET',
      '/v1/workspaces/$workspaceId/member-events',
      query: {'limit': '$limit'},
    );
    return [
      for (final item in data as List)
        HostMemberEvent.fromJson(item as Map<String, dynamic>),
    ];
  }

  Future<List<HostMemberRole>> memberRoles(String workspaceId) async {
    final data = await _send('GET', '/v1/workspaces/$workspaceId/member-roles');
    return [
      for (final item in data as List)
        HostMemberRole.fromJson(item as Map<String, dynamic>),
    ];
  }

  Future<List<HostCorpTitle>> titles(String workspaceId) async {
    final data = await _send('GET', '/v1/workspaces/$workspaceId/titles');
    return [
      for (final item in data as List)
        HostCorpTitle.fromJson(item as Map<String, dynamic>),
    ];
  }

  Future<List<HostMemberTitle>> memberTitles(String workspaceId) async {
    final data = await _send(
      'GET',
      '/v1/workspaces/$workspaceId/member-titles',
    );
    return [
      for (final item in data as List)
        HostMemberTitle.fromJson(item as Map<String, dynamic>),
    ];
  }

  Future<List<HostDivision>> divisions(String workspaceId) async {
    final data = await _send('GET', '/v1/workspaces/$workspaceId/divisions');
    return [
      for (final item in data as List)
        HostDivision.fromJson(item as Map<String, dynamic>),
    ];
  }

  Future<HostAssetPage> assets(
    String workspaceId, {
    int limit = 50,
    int offset = 0,
    String? q,
    String? locationId,
  }) async {
    final data = await _send(
      'GET',
      '/v1/workspaces/$workspaceId/assets',
      query: {
        'limit': '$limit',
        'offset': '$offset',
        if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
        if (locationId != null && locationId.isNotEmpty)
          'location_id': locationId,
      },
    );
    return HostAssetPage.fromJson(data as Map<String, dynamic>);
  }

  Future<HostAssetGroups> assetGroups(String workspaceId) async {
    final data = await _send(
      'GET',
      '/v1/workspaces/$workspaceId/assets/groups',
    );
    return HostAssetGroups.fromJson(data as Map<String, dynamic>);
  }

  Future<List<HostAssetEvent>> assetEvents(
    String workspaceId, {
    int limit = 100,
  }) async {
    final data = await _send(
      'GET',
      '/v1/workspaces/$workspaceId/asset-events',
      query: {'limit': '$limit'},
    );
    return [
      for (final item in data as List)
        HostAssetEvent.fromJson(item as Map<String, dynamic>),
    ];
  }

  Future<List<HostWallet>> wallets(String workspaceId) async {
    final data = await _send('GET', '/v1/workspaces/$workspaceId/wallets');
    return [
      for (final item in data as List)
        HostWallet.fromJson(item as Map<String, dynamic>),
    ];
  }

  Future<HostAlertFeed> alerts(String workspaceId) async {
    final data = await _send('GET', '/v1/workspaces/$workspaceId/alerts');
    return HostAlertFeed.fromJson(data as Map<String, dynamic>);
  }

  Future<HostWalletJournalPage> walletJournal(
    String workspaceId, {
    int? division,
    int limit = 100,
    int offset = 0,
    String? q,
  }) async {
    final data = await _send(
      'GET',
      '/v1/workspaces/$workspaceId/wallet-journal',
      query: {
        'limit': '$limit',
        'offset': '$offset',
        if (division != null) 'division': '$division',
        if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
      },
    );
    return HostWalletJournalPage.fromJson(data as Map<String, dynamic>);
  }

  Future<HostWalletTransactionPage> walletTransactions(
    String workspaceId, {
    int? division,
    int limit = 100,
    int offset = 0,
    String? q,
  }) async {
    final data = await _send(
      'GET',
      '/v1/workspaces/$workspaceId/wallet-transactions',
      query: {
        'limit': '$limit',
        'offset': '$offset',
        if (division != null) 'division': '$division',
        if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
      },
    );
    return HostWalletTransactionPage.fromJson(data as Map<String, dynamic>);
  }

  Future<List<HostStructure>> structures(String workspaceId) async {
    final data = await _send('GET', '/v1/workspaces/$workspaceId/structures');
    return [
      for (final item in data as List)
        HostStructure.fromJson(item as Map<String, dynamic>),
    ];
  }

  Future<Object?> _send(
    String method,
    String path, {
    Map<String, Object?>? body,
    Map<String, String>? query,
    bool authenticated = true,
    bool allowRefresh = true,
  }) async {
    final normalizedBase = baseUri.toString().replaceFirst(RegExp(r'/+$'), '');
    final normalizedPath = path.replaceFirst(RegExp(r'^/+'), '');
    final uri = Uri.parse(
      '$normalizedBase/$normalizedPath',
    ).replace(queryParameters: query == null || query.isEmpty ? null : query);
    final request = http.Request(method, uri);
    request.headers['Accept'] = 'application/json';
    if (localSecret != null) {
      request.headers[localSecretHeader] = localSecret!;
    }
    if (authenticated && _session != null) {
      request.headers['Authorization'] = 'Bearer ${_session!.accessToken}';
    }
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    http.Response response;
    try {
      response = await http.Response.fromStream(await _http.send(request));
    } on Object catch (error) {
      throw HostApiException(
        -1,
        'network_error',
        'Host is unreachable: ${error.runtimeType}',
      );
    }

    if (response.statusCode == 401 &&
        authenticated &&
        allowRefresh &&
        _session?.refreshToken != null) {
      final refreshed = await _refreshSession();
      if (refreshed) {
        return _send(
          method,
          path,
          body: body,
          query: query,
          authenticated: authenticated,
          allowRefresh: false,
        );
      }
    }

    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final error = decoded is Map<String, dynamic>
          ? decoded['error'] as Map<String, dynamic>?
          : null;
      throw HostApiException(
        response.statusCode,
        error?['code'] as String? ?? 'http_${response.statusCode}',
        error?['message'] as String? ?? 'Host request failed',
      );
    }
    if (decoded is Map<String, dynamic> && decoded.containsKey('data')) {
      return decoded['data'];
    }
    return null;
  }

  Future<bool> _refreshSession() async {
    final current = _session;
    if (current == null) return false;
    final data = await _send(
      'POST',
      '/v1/auth/refresh',
      body: {'refreshToken': current.refreshToken},
      authenticated: false,
      allowRefresh: false,
    );
    final tokens =
        (data as Map<String, dynamic>)['tokens'] as Map<String, dynamic>;
    setSession(HostSession.fromJson(tokens));
    return true;
  }

  void close() => _http.close();
}
