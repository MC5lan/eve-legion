import 'dart:convert';

import 'package:eve_core/eve_core.dart';
import 'package:eve_host/eve_host.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

import 'host_test_support.dart';

Future<(int, Map<String, dynamic>)> _call(
  HostFixture fixture,
  String method,
  String path, {
  String? token,
  Map<String, dynamic>? body,
  Map<String, String>? headers,
}) async {
  final request = Request(
    method,
    Uri.parse('http://localhost$path'),
    headers: {
      if (token != null) 'authorization': 'Bearer $token',
      if (body != null) 'content-type': 'application/json',
      ...?headers,
    },
    body: body == null ? null : jsonEncode(body),
  );
  final response = await fixture.api.handler(request);
  final text = await response.readAsString();
  final decoded = text.isEmpty
      ? <String, dynamic>{}
      : jsonDecode(text) as Map<String, dynamic>;
  return (response.statusCode, decoded);
}

Future<Map<String, dynamic>> _login(HostFixture fixture, String token) async {
  final (status, body) = await _call(
    fixture,
    'POST',
    '/v1/auth/eve',
    body: {'accessToken': token},
  );
  expect(status, 200, reason: '$body');
  return body['data'] as Map<String, dynamic>;
}

Future<Map<String, dynamic>> _tokens(HostFixture fixture, String token) async {
  final login = await _login(fixture, token);
  return login['tokens'] as Map<String, dynamic>;
}

String _accessToken(Map<String, dynamic> tokens) =>
    tokens['accessToken'] as String;

void main() {
  late HostFixture fixture;

  setUp(() => fixture = HostFixture());
  tearDown(() => fixture.dispose());

  test('login creates account and profile exposes game roles', () async {
    final login = await _login(fixture, 'token-alice');
    final tokens = login['tokens'] as Map<String, dynamic>;
    final profile = login['profile'] as Map<String, dynamic>;
    expect(profile['activeCharacterId'], '1001');
    final characters = profile['characters'] as List<dynamic>;
    expect(characters, hasLength(1));
    expect((characters.single as Map)['roles'], ['Director']);
    expect((characters.single as Map)['corporationId'], '500');

    final (status, me) = await _call(
      fixture,
      'GET',
      '/v1/me',
      token: _accessToken(tokens),
    );
    expect(status, 200);
    expect((me['data'] as Map)['accountId'], profile['accountId']);
  });

  test('Director can create a workspace; non-Director cannot', () async {
    final aliceTokens = await _tokens(fixture, 'token-alice');
    final aliceAccess = _accessToken(aliceTokens);
    final (status, created) = await _call(
      fixture,
      'POST',
      '/v1/workspaces',
      token: aliceAccess,
    );
    expect(status, 201, reason: '$created');
    final workspaceId = ((created['data'] as Map)['id'] as String);
    expect((created['data'] as Map)['isAdmin'], isTrue);

    final (accessStatus, accessBody) = await _call(
      fixture,
      'GET',
      '/v1/workspaces/$workspaceId',
      token: aliceAccess,
    );
    expect(accessStatus, 200);
    final access = accessBody['data'] as Map<String, dynamic>;
    expect(access['isAdmin'], isTrue);
    expect(access['isCeo'], isTrue);
    expect(
      access['effectiveModules'],
      containsAll(EveDataModule.values.map((m) => m.name)),
    );

    final bobTokens = await _tokens(fixture, 'token-bob');
    final (bobStatus, bobBody) = await _call(
      fixture,
      'POST',
      '/v1/workspaces',
      token: _accessToken(bobTokens),
    );
    expect(bobStatus, 403);
    expect((bobBody['error'] as Map)['code'], 'director_required');
  });

  test(
    'invites grant membership and game roles drive visible modules',
    () async {
      final aliceAccess = _accessToken(await _tokens(fixture, 'token-alice'));
      final (_, created) = await _call(
        fixture,
        'POST',
        '/v1/workspaces',
        token: aliceAccess,
      );
      final workspaceId = (created['data'] as Map)['id'] as String;

      final (inviteStatus, inviteBody) = await _call(
        fixture,
        'POST',
        '/v1/workspaces/$workspaceId/invites',
        token: aliceAccess,
        body: {},
      );
      expect(inviteStatus, 201);
      final code = (inviteBody['data'] as Map)['code'] as String;

      final bobLogin = await _login(fixture, 'token-bob');
      final bobAccess = _accessToken(
        bobLogin['tokens'] as Map<String, dynamic>,
      );
      final (redeemStatus, _) = await _call(
        fixture,
        'POST',
        '/v1/invites/redeem',
        token: bobAccess,
        body: {'code': code},
      );
      expect(redeemStatus, 200);

      final (bobViewStatus, bobViewBody) = await _call(
        fixture,
        'GET',
        '/v1/workspaces/$workspaceId',
        token: bobAccess,
      );
      expect(bobViewStatus, 200);
      final bobView = bobViewBody['data'] as Map<String, dynamic>;
      expect(bobView['isAdmin'], isFalse);
      expect(bobView['gameRoles'], ['Station_Manager']);
      final modules = bobView['effectiveModules'] as List<dynamic>;
      expect(modules, containsAll(['members', 'structures']));
      expect(modules, isNot(contains('assets')));
      expect(modules, isNot(contains('wallets')));

      final (bobAdminStatus, _) = await _call(
        fixture,
        'POST',
        '/v1/workspaces/$workspaceId/invites',
        token: bobAccess,
        body: {},
      );
      expect(bobAdminStatus, 403);

      final (reusedStatus, reusedBody) = await _call(
        fixture,
        'POST',
        '/v1/invites/redeem',
        token: bobAccess,
        body: {'code': code},
      );
      expect(reusedStatus, 410);
      expect((reusedBody['error'] as Map)['code'], 'invite_used');

      final (_, secondInvite) = await _call(
        fixture,
        'POST',
        '/v1/workspaces/$workspaceId/invites',
        token: aliceAccess,
        body: {},
      );
      final secondCode = (secondInvite['data'] as Map)['code'] as String;
      final carolAccess = _accessToken(await _tokens(fixture, 'token-carol'));
      final (carolRedeemStatus, carolRedeemBody) = await _call(
        fixture,
        'POST',
        '/v1/invites/redeem',
        token: carolAccess,
        body: {'code': secondCode},
      );
      expect(carolRedeemStatus, 403);
      expect(
        (carolRedeemBody['error'] as Map)['code'],
        'not_corporation_member',
      );
    },
  );

  test(
    'explicit App overrides can add and remove modules, with precedence',
    () async {
      final aliceAccess = _accessToken(await _tokens(fixture, 'token-alice'));
      final (_, created) = await _call(
        fixture,
        'POST',
        '/v1/workspaces',
        token: aliceAccess,
      );
      final workspaceId = (created['data'] as Map)['id'] as String;

      final (_, invite) = await _call(
        fixture,
        'POST',
        '/v1/workspaces/$workspaceId/invites',
        token: aliceAccess,
        body: {},
      );
      final code = (invite['data'] as Map)['code'] as String;
      final erinLogin = await _login(fixture, 'token-erin');
      final erinAccess = _accessToken(
        erinLogin['tokens'] as Map<String, dynamic>,
      );
      final erinAccount =
          (erinLogin['profile'] as Map<String, dynamic>)['accountId'] as String;
      expect(
        (await _call(
          fixture,
          'POST',
          '/v1/invites/redeem',
          token: erinAccess,
          body: {'code': code},
        )).$1,
        200,
      );

      final (beforeStatus, beforeBody) = await _call(
        fixture,
        'GET',
        '/v1/workspaces/$workspaceId',
        token: erinAccess,
      );
      expect(beforeStatus, 200);
      expect((beforeBody['data'] as Map)['effectiveModules'], ['members']);

      final (allowStatus, allowBody) = await _call(
        fixture,
        'PUT',
        '/v1/workspaces/$workspaceId/permissions/$erinAccount/wallets',
        token: aliceAccess,
        body: {'effect': 'allow', 'reason': 'finance backup'},
      );
      expect(allowStatus, 200, reason: '$allowBody');
      expect((allowBody['data'] as Map)['overrides'], {'wallets': 'allow'});

      final (_, afterAllowBody) = await _call(
        fixture,
        'GET',
        '/v1/workspaces/$workspaceId',
        token: erinAccess,
      );
      expect((afterAllowBody['data'] as Map)['effectiveModules'], [
        'members',
        'wallets',
      ]);

      await _call(
        fixture,
        'PUT',
        '/v1/workspaces/$workspaceId/permissions/$erinAccount/wallets',
        token: aliceAccess,
        body: {'effect': 'deny'},
      );
      final (_, afterDenyBody) = await _call(
        fixture,
        'GET',
        '/v1/workspaces/$workspaceId',
        token: erinAccess,
      );
      expect((afterDenyBody['data'] as Map)['effectiveModules'], ['members']);

      final aliceAccount =
          ((await _login(fixture, 'token-alice'))['profile']
                  as Map<String, dynamic>)['accountId']
              as String;
      await _call(
        fixture,
        'PUT',
        '/v1/workspaces/$workspaceId/permissions/$aliceAccount/assets',
        token: aliceAccess,
        body: {'effect': 'deny'},
      );
      final (_, aliceAfterDenyBody) = await _call(
        fixture,
        'GET',
        '/v1/workspaces/$workspaceId',
        token: aliceAccess,
      );
      expect(
        (aliceAfterDenyBody['data'] as Map)['effectiveModules'],
        isNot(contains('assets')),
      );
    },
  );

  test('refresh rotates tokens and logout revokes the session', () async {
    final tokens = await _tokens(fixture, 'token-alice');
    final oldAccess = _accessToken(tokens);
    final oldRefresh = tokens['refreshToken'] as String;
    final (refreshStatus, refreshBody) = await _call(
      fixture,
      'POST',
      '/v1/auth/refresh',
      body: {'refreshToken': oldRefresh},
    );
    expect(refreshStatus, 200);
    final newTokens =
        ((refreshBody['data'] as Map)['tokens']) as Map<String, dynamic>;
    expect(_accessToken(newTokens), isNot(oldAccess));

    final (oldAccessMe, _) = await _call(
      fixture,
      'GET',
      '/v1/me',
      token: oldAccess,
    );
    expect(oldAccessMe, 401);
    final (oldRefreshStatus, _) = await _call(
      fixture,
      'POST',
      '/v1/auth/refresh',
      body: {'refreshToken': oldRefresh},
    );
    expect(oldRefreshStatus, 401);

    final newAccess = _accessToken(newTokens);
    final (logoutStatus, _) = await _call(
      fixture,
      'POST',
      '/v1/auth/logout',
      token: newAccess,
    );
    expect(logoutStatus, 200);
    final (afterLogout, _) = await _call(
      fixture,
      'GET',
      '/v1/me',
      token: newAccess,
    );
    expect(afterLogout, 401);
  });

  test(
    'data authorization stores encrypted tokens and is admin managed',
    () async {
      final aliceTokens = await _tokens(fixture, 'token-alice');
      final aliceAccess = _accessToken(aliceTokens);
      final (_, created) = await _call(
        fixture,
        'POST',
        '/v1/workspaces',
        token: aliceAccess,
      );
      final workspaceId = (created['data'] as Map)['id'] as String;

      final (authStatus, authBody) = await _call(
        fixture,
        'POST',
        '/v1/workspaces/$workspaceId/authorizations',
        token: aliceAccess,
        body: {
          'accessToken': 'data-alice',
          'refreshToken': 'refresh-secret-alice',
        },
      );
      expect(authStatus, 201, reason: '$authBody');
      final authorization = authBody['data'] as Map<String, dynamic>;
      expect(authorization['characterId'], '1001');
      expect(authorization['status'], 'active');
      expect(
        authorization['scopes'],
        containsAll([
          EveScopes.corporationAssets,
          EveScopes.corporationWallets,
          EveScopes.corporationStructures,
        ]),
      );

      final rows = fixture.database.db.select(
        'SELECT refresh_token_ciphertext, access_token_ciphertext FROM eve_authorizations',
      );
      expect(rows, hasLength(1));
      expect(
        rows.first['refresh_token_ciphertext'],
        isNot(contains('refresh-secret-alice')),
      );
      final cipher = TokenCipher(List<int>.generate(32, (i) => i));
      expect(
        await cipher.decrypt(rows.first['refresh_token_ciphertext'] as String),
        'refresh-secret-alice',
      );

      final (_, missingScope) = await _call(
        fixture,
        'POST',
        '/v1/workspaces/$workspaceId/authorizations',
        token: aliceAccess,
        body: {
          'accessToken': 'data-role-only',
          'refreshToken': 'refresh-role-only',
        },
      );
      expect((missingScope['error'] as Map)['code'], 'missing_data_scope');

      final (_, wrongCharacter) = await _call(
        fixture,
        'POST',
        '/v1/workspaces/$workspaceId/authorizations',
        token: aliceAccess,
        body: {'accessToken': 'data-bob', 'refreshToken': 'refresh-bob'},
      );
      expect((wrongCharacter['error'] as Map)['code'], 'character_mismatch');

      final (listStatus, listBody) = await _call(
        fixture,
        'GET',
        '/v1/workspaces/$workspaceId/authorizations',
        token: aliceAccess,
      );
      expect(listStatus, 200);
      expect(listBody['data'], hasLength(1));

      final (_, invite) = await _call(
        fixture,
        'POST',
        '/v1/workspaces/$workspaceId/invites',
        token: aliceAccess,
        body: {},
      );
      final inviteCode = (invite['data'] as Map)['code'] as String;
      final erinAccess = _accessToken(await _tokens(fixture, 'token-erin'));
      await _call(
        fixture,
        'POST',
        '/v1/invites/redeem',
        token: erinAccess,
        body: {'code': inviteCode},
      );
      final (memberListStatus, _) = await _call(
        fixture,
        'GET',
        '/v1/workspaces/$workspaceId/authorizations',
        token: erinAccess,
      );
      expect(memberListStatus, 403);

      final authorizationId = authorization['id'] as String;
      final (revokeStatus, _) = await _call(
        fixture,
        'DELETE',
        '/v1/workspaces/$workspaceId/authorizations/$authorizationId',
        token: aliceAccess,
      );
      expect(revokeStatus, 200);
      final (_, afterRevoke) = await _call(
        fixture,
        'GET',
        '/v1/workspaces/$workspaceId/authorizations',
        token: aliceAccess,
      );
      expect(afterRevoke['data'], isEmpty);
    },
  );

  test('local host secret is required on every request', () async {
    final local = HostFixture(localSecret: 'local-secret');
    addTearDown(local.dispose);
    final (withoutStatus, _) = await _call(local, 'GET', '/v1/health');
    expect(withoutStatus, 401);
    final (withStatus, _) = await _call(
      local,
      'GET',
      '/v1/health',
      headers: {HostConfig.localSecretHeader: 'local-secret'},
    );
    expect(withStatus, 200);
  });
}
