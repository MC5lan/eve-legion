import 'dart:convert';

import 'package:eve_client/eve_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

Map<String, Object?> _profileJson() => {
  'accountId': 'account-1',
  'activeCharacterId': '1001',
  'characters': [
    {
      'characterId': '1001',
      'name': 'Alice Director',
      'corporationId': '500',
      'roles': ['Director'],
      'rolesSyncedAt': '2026-12-21T00:00:00.000Z',
    },
  ],
  'workspaces': [
    {
      'id': 'workspace-1',
      'corporationId': '500',
      'name': 'Test Corporation',
      'isAdmin': true,
    },
  ],
};

Map<String, Object?> _tokensJson({String access = 'access-1'}) => {
  'sessionId': 'session-1',
  'accessToken': access,
  'refreshToken': 'refresh-1',
  'accessExpiresAt': '2030-01-01T00:00:00.000Z',
  'refreshExpiresAt': '2030-02-01T00:00:00.000Z',
};

void main() {
  test('login sends local host secret and persists the session', () async {
    late String seenSecret;
    late String seenPath;
    final changes = <HostSession?>[];
    final client = HostApiClient(
      baseUri: Uri.parse('http://127.0.0.1:9999'),
      localSecret: 'local-secret',
      httpClient: MockClient((request) async {
        seenSecret = request.headers['x-evelegion-host-secret'] ?? '';
        seenPath = request.url.path;
        expect(request.headers.containsKey('authorization'), isFalse);
        return http.Response(
          jsonEncode({
            'data': {'tokens': _tokensJson(), 'profile': _profileJson()},
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
      onSessionChanged: changes.add,
    );
    final result = await client.loginWithEve('eve-access');
    expect(seenPath, '/v1/auth/eve');
    expect(seenSecret, 'local-secret');
    expect(result.profile.workspaces.single.isAdmin, isTrue);
    expect(result.session.accessToken, 'access-1');
    expect(changes, hasLength(1));
    expect(client.session?.accessToken, 'access-1');
  });

  test('a 401 refreshes the session and retries once', () async {
    var refreshCalls = 0;
    var meCalls = 0;
    final client = HostApiClient(
      baseUri: Uri.parse('http://127.0.0.1:9999'),
      session: HostSession(
        sessionId: 'session-1',
        accessToken: 'old-access',
        refreshToken: 'old-refresh',
        accessExpiresAt: DateTime.utc(2030, 1, 1),
        refreshExpiresAt: DateTime.utc(2030, 1, 1),
      ),
      httpClient: MockClient((request) async {
        if (request.url.path == '/v1/me') {
          meCalls++;
          if (request.headers['authorization'] != 'Bearer new-access') {
            return http.Response(
              jsonEncode({
                'error': {'code': 'unauthorized', 'message': 'expired'},
              }),
              401,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode({'data': _profileJson()}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/v1/auth/refresh') {
          refreshCalls++;
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['refreshToken'], 'old-refresh');
          return http.Response(
            jsonEncode({
              'data': {'tokens': _tokensJson(access: 'new-access')},
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    final profile = await client.me();
    expect(profile.accountId, 'account-1');
    expect(refreshCalls, 1);
    expect(meCalls, 2);
    expect(client.session?.accessToken, 'new-access');
  });

  test('host error codes are surfaced', () async {
    final client = HostApiClient(
      baseUri: Uri.parse('http://127.0.0.1:9999'),
      httpClient: MockClient((_) async {
        return http.Response(
          jsonEncode({
            'error': {
              'code': 'module_not_visible',
              'message': 'role cannot see assets',
            },
          }),
          403,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    await expectLater(
      client.assets('workspace-1'),
      throwsA(
        isA<HostApiException>()
            .having((e) => e.statusCode, 'status', 403)
            .having((e) => e.code, 'code', 'module_not_visible'),
      ),
    );
  });

  test(
    'workspace member, invite, and override calls parse typed results',
    () async {
      final paths = <String>[];
      final bodies = <String, String>{};
      final client = HostApiClient(
        baseUri: Uri.parse('http://127.0.0.1:9999'),
        session: HostSession(
          sessionId: 'session-1',
          accessToken: 'access-1',
          refreshToken: 'refresh-1',
          accessExpiresAt: DateTime.utc(2030, 1, 1),
          refreshExpiresAt: DateTime.utc(2030, 1, 1),
        ),
        httpClient: MockClient((request) async {
          paths.add('${request.method} ${request.url.path}');
          bodies[request.url.path] = request.body;
          if (request.url.path.endsWith('/users')) {
            return http.Response(
              jsonEncode({
                'data': [
                  {
                    'accountId': 'account-1',
                    'characterId': '1001',
                    'characterName': 'Alice Director',
                    'isAdmin': true,
                    'joinedAt': '2026-12-21T00:00:00.000Z',
                    'isCorpMember': true,
                    'gameRoles': ['Director'],
                    'effectiveModules': ['assets', 'members'],
                    'overrides': {'assets': 'allow'},
                  },
                ],
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.url.path.endsWith('/invites')) {
            return http.Response(
              jsonEncode({
                'data': {
                  'code': 'invite-code',
                  'workspaceId': 'workspace-1',
                  'isAdmin': true,
                  'expiresAt': '2026-12-28T00:00:00.000Z',
                },
              }),
              201,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.url.path.contains('/permissions/')) {
            return http.Response(
              jsonEncode({
                'data': {
                  'id': 'workspace-1',
                  'corporationId': '500',
                  'name': 'Test Corporation',
                  'corporationName': 'Test Corporation',
                  'ticker': 'TEST',
                  'isAdmin': true,
                  'activeCharacterId': '1001',
                  'isCorpMember': true,
                  'isCeo': false,
                  'gameRoles': ['Director'],
                  'rolesSyncedAt': '2026-12-21T00:00:00.000Z',
                  'effectiveModules': ['assets', 'members'],
                  'overrides': {'assets': 'allow'},
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.url.path.endsWith('/member-roles')) {
            return http.Response(
              jsonEncode({
                'data': [
                  {
                    'characterId': '1002',
                    'name': 'Bob Station',
                    'isActive': true,
                    'roles': ['Accountant'],
                    'grantableRoles': [],
                    'syncedAt': '2026-12-21T00:00:00.000Z',
                  },
                ],
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('not found', 404);
        }),
      );

      final members = await client.listWorkspaceUsers('workspace-1');
      expect(members.single.characterName, 'Alice Director');
      expect(members.single.overrides['assets'], 'allow');

      final invite = await client.createInvite('workspace-1', isAdmin: true);
      expect(invite.code, 'invite-code');
      expect(invite.isAdmin, isTrue);
      expect(jsonDecode(bodies['/v1/workspaces/workspace-1/invites']!), {
        'isAdmin': true,
      });

      final access = await client.setOverride(
        workspaceId: 'workspace-1',
        accountId: 'account-1',
        moduleName: 'assets',
        effect: 'auto',
      );
      expect(access.overrides['assets'], 'allow');
      expect(
        jsonDecode(
          bodies['/v1/workspaces/workspace-1/permissions/account-1/assets']!,
        ),
        {'effect': 'auto'},
      );

      final roles = await client.memberRoles('workspace-1');
      expect(roles.single.characterId, '1002');
      expect(roles.single.roles, contains('Accountant'));
      expect(
        paths,
        containsAll([
          'GET /v1/workspaces/workspace-1/users',
          'POST /v1/workspaces/workspace-1/invites',
          'PUT /v1/workspaces/workspace-1/permissions/account-1/assets',
          'GET /v1/workspaces/workspace-1/member-roles',
        ]),
      );
    },
  );

  test('asset pages and events parse type and location names', () async {
    final client = HostApiClient(
      baseUri: Uri.parse('http://127.0.0.1:9999'),
      session: HostSession(
        sessionId: 'session-1',
        accessToken: 'access-1',
        refreshToken: 'refresh-1',
        accessExpiresAt: DateTime.utc(2030, 1, 1),
        refreshExpiresAt: DateTime.utc(2030, 1, 1),
      ),
      httpClient: MockClient((request) async {
        if (request.url.path.endsWith('/assets')) {
          expect(request.url.queryParameters['limit'], '2');
          return http.Response(
            jsonEncode({
              'data': {
                'summary': {
                  'totalItems': 1,
                  'distinctTypes': 1,
                  'distinctLocations': 1,
                  'valuedItems': 1,
                  'unvaluedItems': 0,
                  'estimatedValue': 400.0,
                  'pricesFetchedAt': '2026-12-21T00:00:00.000Z',
                  'priceSource': 'fuzzwork_jita',
                  'priceMethod': 'jita_sell_min',
                },
                'limit': 2,
                'offset': 0,
                'items': [
                  {
                    'itemId': '11',
                    'typeId': '34',
                    'locationId': '60003760',
                    'locationFlag': 'Hangar',
                    'locationType': 'station',
                    'quantity': 100,
                    'isSingleton': false,
                    'isBlueprintCopy': false,
                    'syncedAt': '2026-12-21T00:00:00.000Z',
                    'typeName': 'Tritanium',
                    'typeCategory': 'type',
                    'locationName':
                        'Jita IV - Moon 4 - Caldari Navy Assembly Plant',
                    'locationCategory': 'station',
                    'unitValue': 4.0,
                    'estimatedValue': 400.0,
                  },
                ],
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path.endsWith('/asset-events')) {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': 'event-1',
                  'itemId': '11',
                  'typeId': '34',
                  'typeName': 'Tritanium',
                  'eventType': 'added',
                  'detectedAt': '2026-12-21T00:00:00.000Z',
                  'metadata': null,
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    final page = await client.assets('workspace-1', limit: 2);
    expect(page.totalItems, 1);
    expect(page.valuedItems, 1);
    expect(page.unvaluedItems, 0);
    expect(page.estimatedValue, 400.0);
    expect(page.pricesFetchedAt, isNotNull);
    final asset = page.items.single;
    expect(asset.typeName, 'Tritanium');
    expect(asset.locationName, startsWith('Jita IV'));
    expect(asset.locationCategory, 'station');
    expect(asset.unitValue, 4.0);
    expect(asset.estimatedValue, 400.0);

    final events = await client.assetEvents('workspace-1');
    expect(events.single.typeName, 'Tritanium');
  });

  test('titles, member titles, and divisions parse', () async {
    final client = HostApiClient(
      baseUri: Uri.parse('http://127.0.0.1:9999'),
      session: HostSession(
        sessionId: 'session-1',
        accessToken: 'access-1',
        refreshToken: 'refresh-1',
        accessExpiresAt: DateTime.utc(2030, 1, 1),
        refreshExpiresAt: DateTime.utc(2030, 1, 1),
      ),
      httpClient: MockClient((request) async {
        if (request.url.path.endsWith('/titles')) {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'titleId': '1',
                  'name': 'Executor',
                  'roles': ['Director'],
                  'grantableRoles': [],
                  'syncedAt': '2026-12-21T00:00:00.000Z',
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path.endsWith('/member-titles')) {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'characterId': '1001',
                  'name': 'Alice Director',
                  'isActive': true,
                  'titleIds': ['1'],
                  'syncedAt': '2026-12-21T00:00:00.000Z',
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path.endsWith('/divisions')) {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'kind': 'hangar',
                  'division': 1,
                  'name': 'Main Hangar',
                  'syncedAt': '2026-12-21T00:00:00.000Z',
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path.endsWith('/structures')) {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'structureId': '9001',
                  'typeId': '35833',
                  'systemId': '30000142',
                  'name': 'Test Citadel',
                  'typeName': 'Fortizar',
                  'systemName': 'Jita',
                  'state': 'shield_vulnerable',
                  'fuelExpires': '2026-12-31T00:00:00.000Z',
                  'services': [
                    {'name': 'Clone Bay', 'state': 'online'},
                  ],
                  'syncedAt': '2026-12-21T00:00:00.000Z',
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    final titles = await client.titles('workspace-1');
    expect(titles.single.name, 'Executor');
    expect(titles.single.roles, contains('Director'));

    final memberTitles = await client.memberTitles('workspace-1');
    expect(memberTitles.single.titleIds, contains('1'));

    final divisions = await client.divisions('workspace-1');
    expect(divisions.single.kind, 'hangar');
    expect(divisions.single.name, 'Main Hangar');

    final structures = await client.structures('workspace-1');
    expect(structures.single.name, 'Test Citadel');
    expect(structures.single.typeName, 'Fortizar');
    expect(structures.single.systemName, 'Jita');
  });

  test('wallet journal pages parse amounts and division filters', () async {
    late Uri seen;
    final client = HostApiClient(
      baseUri: Uri.parse('http://127.0.0.1:9999'),
      session: HostSession(
        sessionId: 'session-1',
        accessToken: 'access-1',
        refreshToken: 'refresh-1',
        accessExpiresAt: DateTime.utc(2030, 1, 1),
        refreshExpiresAt: DateTime.utc(2030, 1, 1),
      ),
      httpClient: MockClient((request) async {
        seen = request.url;
        return http.Response(
          jsonEncode({
            'data': {
              'division': 2,
              'total': 1,
              'limit': 25,
              'offset': 50,
              'items': [
                {
                  'entryId': '7002',
                  'division': 2,
                  'date': '2026-12-19T09:00:00.000Z',
                  'refType': 'bounty_prizes',
                  'reason': null,
                  'description': 'Bounty payout',
                  'firstPartyId': null,
                  'secondPartyId': null,
                  'amount': '-25.0',
                  'balance': '500.0',
                  'contextId': null,
                  'contextIdType': null,
                  'tax': null,
                  'taxReceiverId': null,
                  'syncedAt': '2026-12-21T00:00:00.000Z',
                },
              ],
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final page = await client.walletJournal(
      'workspace-1',
      division: 2,
      limit: 25,
      offset: 50,
    );
    expect(seen.queryParameters['division'], '2');
    expect(seen.queryParameters['limit'], '25');
    expect(seen.queryParameters['offset'], '50');
    expect(page.total, 1);
    expect(page.items.single.description, 'Bounty payout');
    expect(page.items.single.amount, '-25.0');
    expect(page.items.single.division, 2);
  });

  test('wallet transactions parse buys, names, and totals', () async {
    late Uri seen;
    final client = HostApiClient(
      baseUri: Uri.parse('http://127.0.0.1:9999'),
      session: HostSession(
        sessionId: 'session-1',
        accessToken: 'access-1',
        refreshToken: 'refresh-1',
        accessExpiresAt: DateTime.utc(2030, 1, 1),
        refreshExpiresAt: DateTime.utc(2030, 1, 1),
      ),
      httpClient: MockClient((request) async {
        seen = request.url;
        return http.Response(
          jsonEncode({
            'data': {
              'division': 1,
              'total': 1,
              'limit': 10,
              'offset': 20,
              'items': [
                {
                  'transactionId': '8004',
                  'division': 1,
                  'date': '2026-12-21T00:00:00.000Z',
                  'typeId': '36',
                  'typeName': 'Mexallon',
                  'quantity': 20,
                  'unitPrice': '6.0',
                  'totalValue': '120.0',
                  'clientId': '1002',
                  'clientName': 'Bob Station',
                  'locationId': '60003760',
                  'locationName': 'Jita IV - Moon 4',
                  'isBuy': false,
                  'journalRefId': '7001',
                  'syncedAt': '2026-12-21T00:00:00.000Z',
                },
              ],
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final page = await client.walletTransactions(
      'workspace-1',
      division: 1,
      limit: 10,
      offset: 20,
    );
    expect(seen.queryParameters['division'], '1');
    expect(seen.queryParameters['limit'], '10');
    expect(seen.queryParameters['offset'], '20');
    final item = page.items.single;
    expect(item.typeName, 'Mexallon');
    expect(item.clientName, 'Bob Station');
    expect(item.totalValue, '120.0');
    expect(item.isBuy, isFalse);
    expect(item.quantity, 20);
  });

  test('workspace alerts parse fuel and sync failures', () async {
    final client = HostApiClient(
      baseUri: Uri.parse('http://127.0.0.1:9999'),
      session: HostSession(
        sessionId: 'session-1',
        accessToken: 'access-1',
        refreshToken: 'refresh-1',
        accessExpiresAt: DateTime.utc(2030, 1, 1),
        refreshExpiresAt: DateTime.utc(2030, 1, 1),
      ),
      httpClient: MockClient((request) async {
        expect(request.url.path, '/v1/workspaces/workspace-1/alerts');
        return http.Response(
          jsonEncode({
            'data': {
              'generatedAt': '2026-12-21T00:00:00.000Z',
              'alerts': [
                {
                  'id': 'structure_fuel:9001',
                  'kind': 'structure_fuel',
                  'severity': 'critical',
                  'module': 'structures',
                  'entityId': '9001',
                  'entityName': 'Test Citadel',
                  'typeName': 'Fortizar',
                  'systemName': 'Jita',
                  'fuelExpires': '2026-12-21T02:00:00.000Z',
                },
                {
                  'id': 'sync_error:assets',
                  'kind': 'sync_error',
                  'severity': 'warning',
                  'module': 'assets',
                  'resource': 'assets',
                  'errorCode': 'esi_forbidden',
                  'message':
                      'The selected EVE authorization lacks the game role',
                  'occurredAt': '2026-12-20T23:00:00.000Z',
                },
              ],
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final feed = await client.alerts('workspace-1');
    expect(feed.alerts, hasLength(2));
    expect(feed.alerts.first.kind, 'structure_fuel');
    expect(feed.alerts.first.entityName, 'Test Citadel');
    expect(feed.alerts.first.fuelExpires, isNotNull);
    expect(feed.alerts.last.kind, 'sync_error');
    expect(feed.alerts.last.resource, 'assets');
    expect(feed.alerts.last.module, 'assets');
  });

  test('health checks do not require a host session', () async {
    late String seenPath;
    late Map<String, String> seenHeaders;
    final client = HostApiClient(
      baseUri: Uri.parse('http://127.0.0.1:9999'),
      httpClient: MockClient((request) async {
        seenPath = request.url.path;
        seenHeaders = request.headers;
        return http.Response(
          jsonEncode({
            'data': {'status': 'ok', 'version': '0.1.0', 'mode': 'local'},
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    await client.health();
    expect(seenPath, '/v1/health');
    expect(seenHeaders.containsKey('authorization'), isFalse);
  });
}
