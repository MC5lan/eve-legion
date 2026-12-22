import 'dart:convert';
import 'dart:io';

import 'package:eve_core/eve_core.dart';
import 'package:eve_host/eve_host.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

import 'host_test_support.dart';

class FakeCorpData {
  FakeCorpData() {
    final now = DateTime.now().toUtc();
    String ago({int days = 0, int hours = 0}) =>
        now.subtract(Duration(days: days, hours: hours)).toIso8601String();
    walletTransactions = {
      1: [
        {
          'transaction_id': 8003,
          'date': ago(hours: 1),
          'location_id': 60003760,
          'type_id': 36,
          'unit_price': 4.0,
          'quantity': 100,
          'client_id': 1002,
          'is_buy': true,
          'journal_ref_id': 7001,
        },
        {
          'transaction_id': 8002,
          'date': ago(hours: 26),
          'location_id': 60003760,
          'type_id': 36,
          'unit_price': 5.0,
          'quantity': 50,
          'client_id': 1001,
          'is_buy': false,
          'journal_ref_id': 7001,
        },
        {
          'transaction_id': 8001,
          'date': ago(hours: 50),
          'location_id': 60003760,
          'type_id': 34,
          'unit_price': 3.0,
          'quantity': 10,
          'client_id': 1002,
          'is_buy': true,
          'journal_ref_id': 7001,
        },
      ],
      2: [
        {
          'transaction_id': 8101,
          'date': ago(hours: 2),
          'location_id': 60003760,
          'type_id': 35,
          'unit_price': 14.0,
          'quantity': 5,
          'client_id': 1001,
          'is_buy': true,
          'journal_ref_id': 7002,
        },
      ],
      3: [
        {
          'transaction_id': 8200,
          'date': ago(days: 40),
          'location_id': 60003760,
          'type_id': 35,
          'unit_price': 10.0,
          'quantity': 1,
          'client_id': 1001,
          'is_buy': true,
          'journal_ref_id': 7000,
        },
      ],
    };
  }

  late final Map<int, List<Map<String, Object?>>> walletTransactions;
  int walletTransactionsVersion = 1;
  bool failTransactions = false;
  int walletTransactionFromIdRequests = 0;
  int walletTransactionPageSize = 2;

  List<int> members = [1001, 1002];
  int membersVersion = 1;

  final Map<int, String> names = {
    1001: 'Alice Director',
    1002: 'Bob Station',
    1003: 'Erin Member',
    34: 'Tritanium',
    35: 'Pyerite',
    36: 'Mexallon',
    60003760: 'Jita IV - Moon 4 - Caldari Navy Assembly Plant',
    35833: 'Fortizar',
    30000142: 'Jita',
  };

  final Map<int, String> nameCategories = {
    34: 'type',
    35: 'type',
    36: 'type',
    60003760: 'station',
    35833: 'type',
    30000142: 'solar_system',
  };

  List<List<Map<String, Object?>>> assetPages = [
    [
      {
        'item_id': 11,
        'type_id': 34,
        'location_id': 60003760,
        'location_flag': 'Hangar',
        'location_type': 'station',
        'quantity': 100,
        'is_singleton': false,
        'is_blueprint_copy': false,
      },
    ],
    [
      {
        'item_id': 12,
        'type_id': 35,
        'location_id': 60003760,
        'location_flag': 'Hangar',
        'location_type': 'station',
        'quantity': 5,
        'is_singleton': false,
        'is_blueprint_copy': false,
      },
    ],
  ];
  int assetsVersion = 1;
  bool failAssets = false;
  final Set<String> forbiddenAssetTokens = {};
  final List<String?> assetAccessTokens = [];

  List<Map<String, Object?>> memberRoles = [
    {
      'character_id': 1001,
      'roles': ['Director'],
      'roles_at_base': [],
      'roles_at_hq': [],
      'roles_at_other': [],
      'grantable_roles': [],
      'grantable_roles_at_base': [],
      'grantable_roles_at_hq': [],
      'grantable_roles_at_other': [],
    },
    {
      'character_id': 1002,
      'roles': [],
      'roles_at_base': [],
      'roles_at_hq': ['Station_Manager'],
      'roles_at_other': [],
      'grantable_roles': [],
      'grantable_roles_at_base': [],
      'grantable_roles_at_hq': [],
      'grantable_roles_at_other': [],
    },
  ];
  int memberRolesVersion = 1;

  List<Map<String, Object?>> titles = [
    {
      'title_id': 1,
      'name': 'Executor',
      'roles': [],
      'roles_at_base': [],
      'roles_at_hq': ['Director'],
      'roles_at_other': [],
    },
    {
      'title_id': 2,
      'name': 'Hangar Manager',
      'roles': [],
      'roles_at_base': [],
      'roles_at_hq': [],
      'roles_at_other': ['Station_Manager'],
    },
  ];
  int titlesVersion = 1;

  List<Map<String, Object?>> memberTitles = [
    {
      'character_id': 1001,
      'titles': [1],
    },
    {
      'character_id': 1002,
      'titles': [2],
    },
  ];
  int memberTitlesVersion = 1;

  Map<String, Object?> divisions = {
    'hangar': [
      {'division': 1, 'name': 'Main Hangar'},
      {'division': 2, 'name': ''},
    ],
    'wallet': [
      {'division': 1, 'name': 'Operations'},
      {'division': 2, 'name': 'Reserve'},
    ],
  };
  int divisionsVersion = 1;

  List<Map<String, Object?>> wallets = [
    {'division': 1, 'balance': 123456.78},
    {'division': 2, 'balance': 500.0},
  ];
  int walletsVersion = 1;

  Map<int, List<Map<String, Object?>>> walletJournal = {
    1: [
      {
        'id': 7001,
        'date': '2026-12-20T10:00:00Z',
        'ref_type': 'market_transaction',
        'reason': '',
        'description': 'Sold Tritanium',
        'first_party_id': 1001,
        'second_party_id': 1002,
        'amount': 1000.5,
        'balance': 123456.78,
        'context_id': 11,
        'context_id_type': 'market_transaction_id',
        'tax': 12.5,
        'tax_receiver_id': 1001,
      },
    ],
    2: [
      {
        'id': 7002,
        'date': '2026-12-19T09:00:00Z',
        'ref_type': 'bounty_prizes',
        'description': 'Bounty payout',
        'amount': -25.0,
        'balance': 500.0,
      },
    ],
  };
  int walletJournalVersion = 1;
  bool failJournal = false;
  int journalConditionalRequests = 0;

  List<Map<String, Object?>> structures = [
    {
      'structure_id': 9001,
      'type_id': 35833,
      'system_id': 30000142,
      'name': 'Test Citadel',
      'state': 'shield_vulnerable',
      'fuel_expires': '2026-12-31T00:00:00Z',
      'services': [
        {'name': 'Clone Bay', 'state': 'online'},
      ],
    },
  ];
  int structuresVersion = 1;
  int memberConditionalRequests = 0;

  Future<EsiResponse> handle(
    String method,
    String path, {
    Map<String, String>? query,
    String? accessToken,
    Map<String, String>? headers,
    Object? jsonBody,
  }) async {
    if (path == '/universe/names/' && method == 'POST') {
      final ids = (jsonBody as List).whereType<int>();
      return EsiResponse(
        statusCode: 200,
        headers: const {'content-type': 'application/json'},
        body: [
          for (final id in ids)
            if (names[id] != null)
              {
                'id': id,
                'name': names[id],
                'category': nameCategories[id] ?? 'character',
              },
        ],
      );
    }
    if (path == '/corporations/500/members/') {
      return _page(
        body: members,
        etag: 'members-v$membersVersion',
        headers: headers,
        totalPages: 1,
        onConditional: () => memberConditionalRequests++,
      );
    }
    if (path == '/corporations/500/assets/') {
      assetAccessTokens.add(accessToken);
      if (forbiddenAssetTokens.contains(accessToken)) {
        return const EsiResponse(
          statusCode: 403,
          headers: {},
          body: {'error': 'forbidden'},
        );
      }
      if (failAssets) {
        return const EsiResponse(statusCode: 500, headers: {}, body: null);
      }
      final page = int.tryParse(query?['page'] ?? '1') ?? 1;
      if (page < 1 || page > assetPages.length) {
        return EsiResponse(
          statusCode: 200,
          headers: {
            'content-type': 'application/json',
            'x-pages': '${assetPages.length}',
          },
          body: <Object?>[],
        );
      }
      return _page(
        body: assetPages[page - 1],
        etag: 'assets-v$assetsVersion-p$page',
        headers: headers,
        totalPages: assetPages.length,
      );
    }
    if (path == '/corporations/500/titles/') {
      return _page(
        body: titles,
        etag: 'titles-v$titlesVersion',
        headers: headers,
        totalPages: 1,
      );
    }
    if (path == '/corporations/500/members/titles/') {
      return _page(
        body: memberTitles,
        etag: 'member-titles-v$memberTitlesVersion',
        headers: headers,
        totalPages: 1,
      );
    }
    if (path == '/corporations/500/divisions/') {
      return _object(
        body: divisions,
        etag: 'divisions-v$divisionsVersion',
        headers: headers,
      );
    }
    if (path == '/corporations/500/roles/') {
      return _page(
        body: memberRoles,
        etag: 'member-roles-v$memberRolesVersion',
        headers: headers,
        totalPages: 1,
      );
    }
    final journalMatch = RegExp(r'^/corporations/500/wallets/(\d+)/journal/$')
        .firstMatch(path);
    if (journalMatch != null) {
      final division = int.parse(journalMatch.group(1)!);
      if (failJournal) {
        return const EsiResponse(statusCode: 500, headers: {}, body: null);
      }
      return _page(
        body: walletJournal[division] ?? const <Map<String, Object?>>[],
        etag: 'wallet-journal-d$division-v$walletJournalVersion',
        headers: headers,
        totalPages: 1,
        onConditional: () => journalConditionalRequests++,
      );
    }
    final transactionMatch = RegExp(
      r'^/corporations/500/wallets/(\d+)/transactions/$',
    ).firstMatch(path);
    if (transactionMatch != null) {
      final division = int.parse(transactionMatch.group(1)!);
      if (failTransactions) {
        return const EsiResponse(statusCode: 500, headers: {}, body: null);
      }
      final all =
          [...(walletTransactions[division] ?? const <Map<String, Object?>>[])]
            ..sort(
              (a, b) => (b['transaction_id'] as int).compareTo(
                a['transaction_id'] as int,
              ),
            );
      final fromId = int.tryParse(query?['from_id'] ?? '');
      if (fromId != null) walletTransactionFromIdRequests++;
      final filtered = fromId == null
          ? all
          : all
                .where((row) => (row['transaction_id'] as int) <= fromId)
                .toList();
      return _page(
        body: filtered.take(walletTransactionPageSize).toList(),
        etag: 'wallet-transactions-d$division-v$walletTransactionsVersion',
        headers: headers,
        totalPages: 1,
      );
    }
    if (path == '/corporations/500/wallets/') {
      return _page(
        body: wallets,
        etag: 'wallets-v$walletsVersion',
        headers: headers,
        totalPages: 1,
      );
    }
    if (path == '/universe/stations/60003760/' && method == 'GET') {
      return EsiResponse(
        statusCode: 200,
        headers: const {'content-type': 'application/json'},
        body: <String, Object?>{
          'station_id': 60003760,
          'name': 'Jita IV - Moon 4 - Caldari Navy Assembly Plant',
          'type_id': 1529,
          'solar_system_id': 30000142,
        },
      );
    }
    if (path == '/corporations/500/structures/') {
      return _page(
        body: structures,
        etag: 'structures-v$structuresVersion',
        headers: headers,
        totalPages: 1,
      );
    }
    return EsiResponse(
      statusCode: 404,
      headers: const {},
      body: {'error': 'fake route not found: $path'},
    );
  }

  EsiResponse _page({
    required Object body,
    required String etag,
    required Map<String, String>? headers,
    required int totalPages,
    void Function()? onConditional,
  }) {
    final responseHeaders = {
      'content-type': 'application/json',
      'etag': etag,
      'expires': HttpDate.format(
        DateTime.now().toUtc().add(const Duration(minutes: 5)),
      ),
      'x-pages': '$totalPages',
    };
    onConditional?.call();
    if (headers?['if-none-match'] == etag) {
      return EsiResponse(statusCode: 304, headers: responseHeaders, body: null);
    }
    return EsiResponse(statusCode: 200, headers: responseHeaders, body: body);
  }

  EsiResponse _object({
    required Map<String, Object?> body,
    required String etag,
    required Map<String, String>? headers,
  }) {
    final responseHeaders = {
      'content-type': 'application/json',
      'etag': etag,
      'expires': HttpDate.format(
        DateTime.now().toUtc().add(const Duration(minutes: 5)),
      ),
    };
    if (headers?['if-none-match'] == etag) {
      return EsiResponse(statusCode: 304, headers: responseHeaders, body: null);
    }
    return EsiResponse(statusCode: 200, headers: responseHeaders, body: body);
  }
}

Future<(int, Map<String, dynamic>)> _call(
  HostFixture fixture,
  String method,
  String path, {
  String? token,
  Map<String, dynamic>? body,
}) async {
  final response = await fixture.api.handler(
    Request(
      method,
      Uri.parse('http://localhost$path'),
      headers: {
        if (token != null) 'authorization': 'Bearer $token',
        if (body != null) 'content-type': 'application/json',
      },
      body: body == null ? null : jsonEncode(body),
    ),
  );
  final text = await response.readAsString();
  return (
    response.statusCode,
    text.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(text) as Map<String, dynamic>,
  );
}

Future<({String workspaceId, String accessToken})> _setupWorkspace(
  HostFixture fixture,
) async {
  final (_, login) = await _call(
    fixture,
    'POST',
    '/v1/auth/eve',
    body: {'accessToken': 'token-alice'},
  );
  final accessToken =
      ((login['data'] as Map)['tokens'] as Map)['accessToken'] as String;
  final (_, created) = await _call(
    fixture,
    'POST',
    '/v1/workspaces',
    token: accessToken,
  );
  final workspaceId = (created['data'] as Map)['id'] as String;
  final (authStatus, authBody) = await _call(
    fixture,
    'POST',
    '/v1/workspaces/$workspaceId/authorizations',
    token: accessToken,
    body: {'accessToken': 'data-alice', 'refreshToken': 'refresh-secret-alice'},
  );
  expect(authStatus, 201, reason: '$authBody');
  return (workspaceId: workspaceId, accessToken: accessToken);
}

void main() {
  late HostFixture fixture;
  late FakeCorpData fake;
  late SyncService sync;
  late ({String workspaceId, String accessToken}) setup;

  setUp(() async {
    fake = FakeCorpData();
    fixture = HostFixture(requestHandler: fake.handle);
    setup = await _setupWorkspace(fixture);
    sync = SyncService(
      fixture.database,
      esi: fixture.esi,
      tokens: fixture.authorizations,
      prices: fixture.prices,
    );
  });

  tearDown(() => fixture.dispose());

  test('first sync stores members, assets, wallets, structures without events', () async {
    final result = await sync.syncWorkspace(setup.workspaceId, force: true);
    expect(
      result.resources.every((r) => r.status == 'synced'),
      isTrue,
      reason: result.toJson().toString(),
    );

    final members = fixture.database.db.select(
      'SELECT character_id, name, is_active FROM members ORDER BY character_id',
    );
    expect(members, hasLength(2));
    expect(members.first['name'], 'Alice Director');
    expect(members.every((r) => (r['is_active'] as int) == 1), isTrue);

    expect(
      fixture.database.db.select('SELECT COUNT(*) AS c FROM assets').first['c'],
      2,
    );
    expect(
      fixture.database.db
          .select('SELECT COUNT(*) AS c FROM price_quotes')
          .first['c'],
      2,
    );
    expect(
      fixture.database.db
          .select('SELECT COUNT(*) AS c FROM corporation_titles')
          .first['c'],
      2,
    );
    expect(
      fixture.database.db
          .select('SELECT COUNT(*) AS c FROM member_titles')
          .first['c'],
      2,
    );
    expect(
      fixture.database.db
          .select('SELECT COUNT(*) AS c FROM corporation_divisions')
          .first['c'],
      4,
    );
    expect(
      fixture.database.db
          .select('SELECT COUNT(*) AS c FROM wallet_balances')
          .first['c'],
      2,
    );
    expect(
      fixture.database.db
          .select('SELECT COUNT(*) AS c FROM wallet_journal_entries')
          .first['c'],
      2,
    );
    expect(
      result.resources
          .where((r) => r.resource == 'wallet_journal')
          .single
          .status,
      'synced',
    );
    expect(
      fixture.database.db
          .select('SELECT COUNT(*) AS c FROM wallet_transactions')
          .first['c'],
      4,
    );
    expect(
      result.resources
          .where((r) => r.resource == 'wallet_transactions')
          .single
          .status,
      'synced',
    );
    final structure = fixture.database.db
        .select('SELECT name, fuel_expires FROM structures')
        .first;
    expect(structure['name'], 'Test Citadel');
    expect(structure['fuel_expires'], isNotNull);
    expect(
      fixture.database.db
          .select('SELECT COUNT(*) AS c FROM member_events')
          .first['c'],
      0,
    );
    expect(
      fixture.database.db
          .select('SELECT COUNT(*) AS c FROM asset_events')
          .first['c'],
      0,
    );
  });

  test('asset names and locations are cached and exposed by the API', () async {
    await sync.syncWorkspace(setup.workspaceId, force: true);

    final cache = fixture.database.db.select(
      'SELECT id, name, category FROM universe_names ORDER BY id',
    );
    expect(
      cache.any(
        (row) =>
            row['id'] == 34 &&
            row['name'] == 'Tritanium' &&
            row['category'] == 'type',
      ),
      isTrue,
    );
    expect(
      cache.any((row) => row['id'] == 60003760 && row['category'] == 'station'),
      isTrue,
    );

    final (status, body) = await _call(
      fixture,
      'GET',
      '/v1/workspaces/${setup.workspaceId}/assets?limit=2',
      token: setup.accessToken,
    );
    expect(status, 200);
    final data = body['data'] as Map<String, dynamic>;
    final items = data['items'] as List;
    expect(items, hasLength(2));
    final first = items.first as Map<String, dynamic>;
    expect(first['typeName'], 'Tritanium');
    expect(first['locationName'], startsWith('Jita IV'));
    expect(first['locationCategory'], 'station');
  });

  test('asset, journal and transaction endpoints filter by search query', () async {
    await sync.syncWorkspace(setup.workspaceId, force: true);

    Future<Map<String, dynamic>> getData(String path) async {
      final (status, body) = await _call(
        fixture,
        'GET',
        path,
        token: setup.accessToken,
      );
      expect(status, 200, reason: path);
      return body['data'] as Map<String, dynamic>;
    }

    final byType = await getData(
      '/v1/workspaces/${setup.workspaceId}/assets?q=trit',
    );
    expect((byType['summary'] as Map)['totalItems'], 1);
    expect((byType['summary'] as Map)['estimatedValue'], 400.0);
    expect(((byType['items'] as List).single as Map)['typeName'], 'Tritanium');

    final byLocation = await getData(
      '/v1/workspaces/${setup.workspaceId}/assets?q=Jita',
    );
    expect((byLocation['summary'] as Map)['totalItems'], 2);

    final noAssets = await getData(
      '/v1/workspaces/${setup.workspaceId}/assets?q=nomatch-xyz',
    );
    expect((noAssets['summary'] as Map)['totalItems'], 0);
    expect(noAssets['items'] as List, isEmpty);

    final journal = await getData(
      '/v1/workspaces/${setup.workspaceId}/wallet-journal?q=Sold',
    );
    expect(journal['total'], 1);
    expect(
      ((journal['items'] as List).single as Map)['description'],
      'Sold Tritanium',
    );

    final journalParty = await getData(
      '/v1/workspaces/${setup.workspaceId}/wallet-journal?q=Alice&division=1',
    );
    expect(journalParty['total'], 1);
    expect(((journalParty['items'] as List).single as Map)['entryId'], '7001');

    final transactions = await getData(
      '/v1/workspaces/${setup.workspaceId}/wallet-transactions?division=1&q=Alice',
    );
    expect(transactions['total'], 1);
    expect(
      ((transactions['items'] as List).single as Map)['transactionId'],
      '8002',
    );

    final buyTx = await getData(
      '/v1/workspaces/${setup.workspaceId}/wallet-transactions?division=1&q=Tritanium',
    );
    expect(buyTx['total'], 1);
    expect(((buyTx['items'] as List).single as Map)['transactionId'], '8001');

    final noTx = await getData(
      '/v1/workspaces/${setup.workspaceId}/wallet-transactions?q=nomatch-xyz',
    );
    expect(noTx['total'], 0);
    expect(noTx['items'] as List, isEmpty);
  });

  test('assets expose solar system, location type and grouped overview', () async {
    await sync.syncWorkspace(setup.workspaceId, force: true);

    final (itemStatus, itemBody) = await _call(
      fixture,
      'GET',
      '/v1/workspaces/${setup.workspaceId}/assets?limit=1',
      token: setup.accessToken,
    );
    expect(itemStatus, 200);
    final item = ((itemBody['data'] as Map)['items'] as List).first as Map;
    expect(item['systemId'], '30000142');
    expect(item['systemName'], 'Jita');
    expect(item['locationTypeId'], '1529');
    expect(item['locationCategory'], 'station');

    final (groupStatus, groupBody) = await _call(
      fixture,
      'GET',
      '/v1/workspaces/${setup.workspaceId}/assets/groups',
      token: setup.accessToken,
    );
    expect(groupStatus, 200);
    final groups = groupBody['data'] as Map<String, dynamic>;
    expect((groups['summary'] as Map)['totalItems'], 2);
    expect((groups['summary'] as Map)['estimatedValue'], 480.0);
    final systems = groups['systems'] as List;
    expect(systems, hasLength(1));
    final system = systems.first as Map;
    expect(system['systemId'], '30000142');
    expect(system['systemName'], 'Jita');
    expect(system['locationCount'], 1);
    expect(system['itemCount'], 2);
    expect(system['estimatedValue'], 480.0);
    final locations = system['locations'] as List;
    expect(locations, hasLength(1));
    final location = locations.first as Map;
    expect(location['locationId'], '60003760');
    expect(location['locationCategory'], 'station');
    expect(location['locationTypeId'], '1529');
    expect(location['locationName'], startsWith('Jita IV'));
    expect(location['itemCount'], 2);
    expect(location['typeCount'], 2);
    expect(location['quantity'], 105);
    expect(location['estimatedValue'], 400.0 + 80.0);

    final (locStatus, locBody) = await _call(
      fixture,
      'GET',
      '/v1/workspaces/${setup.workspaceId}/assets?limit=10&location_id=60003760',
      token: setup.accessToken,
    );
    expect(locStatus, 200);
    final locData = locBody['data'] as Map<String, dynamic>;
    expect((locData['summary'] as Map)['totalItems'], 2);
    expect(locData['items'] as List, hasLength(2));

    final (noneStatus, noneBody) = await _call(
      fixture,
      'GET',
      '/v1/workspaces/${setup.workspaceId}/assets?limit=10&location_id=999',
      token: setup.accessToken,
    );
    expect(noneStatus, 200);
    final noneData = noneBody['data'] as Map<String, dynamic>;
    expect((noneData['summary'] as Map)['totalItems'], 0);
    expect(noneData['items'] as List, isEmpty);
  });

  test('member role sync refreshes game roles used for data permissions', () async {
    final (_, invite) = await _call(
      fixture,
      'POST',
      '/v1/workspaces/${setup.workspaceId}/invites',
      token: setup.accessToken,
      body: {},
    );
    final inviteCode = (invite['data'] as Map)['code'] as String;
    final (_, bobLogin) = await _call(
      fixture,
      'POST',
      '/v1/auth/eve',
      body: {'accessToken': 'token-bob'},
    );
    final bobAccess =
        ((bobLogin['data'] as Map)['tokens'] as Map)['accessToken'] as String;
    expect(
      (await _call(
        fixture,
        'POST',
        '/v1/invites/redeem',
        token: bobAccess,
        body: {'code': inviteCode},
      )).$1,
      200,
    );
    final before =
        fixture.database.db
                .select(
                  "SELECT roles_json FROM characters WHERE character_id = 1002",
                )
                .first['roles_json']
            as String;
    expect(before, contains('Station_Manager'));

    final bobRoles = fake.memberRoles.firstWhere(
      (row) => row['character_id'] == 1002,
    );
    bobRoles['roles_at_hq'] = ['Accountant'];
    bobRoles['roles'] = [];
    bobRoles['roles_at_base'] = [];
    bobRoles['roles_at_other'] = [];
    fake.memberRolesVersion++;

    final result = await sync.syncWorkspace(setup.workspaceId, force: true);
    expect(
      result.resources.firstWhere((r) => r.resource == 'member_roles').status,
      'synced',
    );
    final after =
        fixture.database.db
                .select(
                  "SELECT roles_json FROM characters WHERE character_id = 1002",
                )
                .first['roles_json']
            as String;
    expect(after, contains('Accountant'));
    expect(after, isNot(contains('Station_Manager')));

    final (walletsStatus, _) = await _call(
      fixture,
      'GET',
      '/v1/workspaces/${setup.workspaceId}/wallets',
      token: bobAccess,
    );
    final (structuresStatus, _) = await _call(
      fixture,
      'GET',
      '/v1/workspaces/${setup.workspaceId}/structures',
      token: bobAccess,
    );
    expect(walletsStatus, 200, reason: 'Accountant should now see wallets');
    expect(
      structuresStatus,
      403,
      reason: 'Station_Manager was removed by the role sync',
    );
  });

  test(
    'member snapshot revokes data access after a character leaves the corp',
    () async {
      final (_, invite) = await _call(
        fixture,
        'POST',
        '/v1/workspaces/${setup.workspaceId}/invites',
        token: setup.accessToken,
        body: {},
      );
      final inviteCode = (invite['data'] as Map)['code'] as String;
      final (_, bobLogin) = await _call(
        fixture,
        'POST',
        '/v1/auth/eve',
        body: {'accessToken': 'token-bob'},
      );
      final bobAccess =
          ((bobLogin['data'] as Map)['tokens'] as Map)['accessToken'] as String;
      expect(
        (await _call(
          fixture,
          'POST',
          '/v1/invites/redeem',
          token: bobAccess,
          body: {'code': inviteCode},
        )).$1,
        200,
      );
      await sync.syncWorkspace(setup.workspaceId, force: true);

      final (beforeStatus, _) = await _call(
        fixture,
        'GET',
        '/v1/workspaces/${setup.workspaceId}/members',
        token: bobAccess,
      );
      expect(beforeStatus, 200);

      fake.members = [1001];
      fake.membersVersion++;
      final result = await sync.syncWorkspace(setup.workspaceId, force: true);
      expect(
        result.resources.firstWhere((r) => r.resource == 'members').status,
        'synced',
      );
      final removed = fixture.database.db.select(
        'SELECT is_active FROM members WHERE workspace_id = ? AND character_id = 1002',
        [setup.workspaceId],
      ).first;
      expect(removed['is_active'], 0);

      final (afterStatus, afterBody) = await _call(
        fixture,
        'GET',
        '/v1/workspaces/${setup.workspaceId}/members',
        token: bobAccess,
      );
      expect(afterStatus, 403);
      expect((afterBody['error'] as Map)['code'], 'module_not_visible');
    },
  );

  test('asset sync falls back to another data source after a 403', () async {
    final (_, invite) = await _call(
      fixture,
      'POST',
      '/v1/workspaces/${setup.workspaceId}/invites',
      token: setup.accessToken,
      body: {},
    );
    final code = (invite['data'] as Map)['code'] as String;
    final (_, bobLogin) = await _call(
      fixture,
      'POST',
      '/v1/auth/eve',
      body: {'accessToken': 'token-bob'},
    );
    final bobAccess =
        ((bobLogin['data'] as Map)['tokens'] as Map)['accessToken'] as String;
    expect(
      (await _call(
        fixture,
        'POST',
        '/v1/invites/redeem',
        token: bobAccess,
        body: {'code': code},
      )).$1,
      200,
    );
    final (bobAuthStatus, bobAuthBody) = await _call(
      fixture,
      'POST',
      '/v1/workspaces/${setup.workspaceId}/authorizations',
      token: bobAccess,
      body: {'accessToken': 'data-bob', 'refreshToken': 'refresh-secret-bob'},
    );
    expect(bobAuthStatus, 201, reason: '$bobAuthBody');

    fake.forbiddenAssetTokens.add('data-alice');
    final result = await sync.syncWorkspace(setup.workspaceId, force: true);
    final assetsResult = result.resources.firstWhere(
      (r) => r.resource == 'assets',
    );
    expect(assetsResult.status, 'synced', reason: result.toJson().toString());
    expect(
      fake.assetAccessTokens,
      containsAllInOrder(['data-alice', 'data-bob']),
    );
  });

  test('unchanged ESI data uses ETags and returns not_modified', () async {
    await sync.syncWorkspace(setup.workspaceId, force: true);
    final before = fixture.database.db
        .select('SELECT last_success_at, last_status FROM esi_sync_state')
        .map((r) => Map<String, Object?>.from(r))
        .toList();
    final result = await sync.syncWorkspace(setup.workspaceId, force: true);
    expect(
      result.resources.every((r) => r.status == 'not_modified'),
      isTrue,
      reason: result.toJson().toString(),
    );
    expect(fake.memberConditionalRequests, greaterThanOrEqualTo(2));
    final after = fixture.database.db
        .select('SELECT last_success_at, last_status FROM esi_sync_state')
        .map((r) => Map<String, Object?>.from(r))
        .toList();
    expect(after, hasLength(before.length));
    expect(after.any((row) => row['last_status'] == 'not_modified'), isTrue);
  });

  test('snapshot diffs detect member and asset changes', () async {
    await sync.syncWorkspace(setup.workspaceId, force: true);
    fake.members = [1001, 1003];
    fake.membersVersion++;
    fake.assetPages[0][0]['quantity'] = 99;
    fake.assetPages[1].add({
      'item_id': 13,
      'type_id': 36,
      'location_id': 60003760,
      'location_flag': 'Hangar',
      'location_type': 'station',
      'quantity': 1,
      'is_singleton': true,
      'is_blueprint_copy': false,
    });
    fake.assetsVersion++;

    final result = await sync.syncWorkspace(setup.workspaceId, force: true);
    expect(
      result.resources.firstWhere((r) => r.resource == 'members').status,
      'synced',
    );

    final events = fixture.database.db
        .select(
          'SELECT character_id, event_type FROM member_events ORDER BY character_id',
        )
        .map((r) => '${r['character_id']}:${r['event_type']}')
        .toList();
    expect(events, ['1002:left', '1003:joined']);
    final assetEvents = fixture.database.db
        .select(
          'SELECT item_id, event_type FROM asset_events ORDER BY item_id, event_type',
        )
        .map((r) => '${r['item_id']}:${r['event_type']}')
        .toList();
    expect(assetEvents, ['11:changed', '13:added']);
    final newQuote = fixture.database.db
        .select('SELECT sell_min FROM price_quotes WHERE type_id = 36')
        .first;
    expect(newQuote['sell_min'], 22.0);
    expect(fixture.prices.requested, contains(36));
  });

  test('failed asset page keeps the old snapshot', () async {
    await sync.syncWorkspace(setup.workspaceId, force: true);
    fake.assetPages[0][0]['quantity'] = 77;
    fake.assetsVersion++;
    fake.failAssets = true;
    final result = await sync.syncWorkspace(setup.workspaceId, force: true);
    final assetsResult = result.resources.firstWhere(
      (r) => r.resource == 'assets',
    );
    expect(assetsResult.status, 'error');
    expect(assetsResult.errorCode, 'esi_http_500');
    expect(
      fixture.database.db.select('SELECT COUNT(*) AS c FROM assets').first['c'],
      2,
    );
    expect(
      fixture.database.db
          .select('SELECT COUNT(*) AS c FROM corporation_titles')
          .first['c'],
      2,
    );
    expect(
      fixture.database.db
          .select('SELECT COUNT(*) AS c FROM member_titles')
          .first['c'],
      2,
    );
    expect(
      fixture.database.db
          .select('SELECT COUNT(*) AS c FROM corporation_divisions')
          .first['c'],
      4,
    );
    expect(
      fixture.database.db
          .select('SELECT quantity FROM assets WHERE item_id = 11')
          .first['quantity'],
      100,
    );
  });

  test('failed wallet journal keeps the last snapshot', () async {
    await sync.syncWorkspace(setup.workspaceId, force: true);
    fake.walletJournal[1]![0]['description'] = 'Should not be stored';
    fake.walletJournalVersion++;
    fake.failJournal = true;

    final result = await sync.syncWorkspace(setup.workspaceId, force: true);
    final journalResult = result.resources.firstWhere(
      (r) => r.resource == 'wallet_journal',
    );
    expect(journalResult.status, 'error');
    expect(journalResult.errorCode, 'esi_http_500');
    expect(
      fixture.database.db
          .select(
            'SELECT description FROM wallet_journal_entries WHERE entry_id = 7001',
          )
          .first['description'],
      'Sold Tritanium',
    );
  });

  test(
    'wallet transactions backfill with from_id and sync incrementally',
    () async {
      await sync.syncWorkspace(setup.workspaceId, force: true);
      expect(
        fixture.database.db
            .select('SELECT COUNT(*) AS c FROM wallet_transactions')
            .first['c'],
        4,
      );
      expect(fake.walletTransactionFromIdRequests, greaterThan(0));

      fake.walletTransactions[1]!.insert(0, {
        'transaction_id': 8004,
        'date': DateTime.now().toUtc().toIso8601String(),
        'location_id': 60003760,
        'type_id': 36,
        'unit_price': 6.0,
        'quantity': 20,
        'client_id': 1002,
        'is_buy': false,
        'journal_ref_id': 7001,
      });
      fake.walletTransactionsVersion++;
      fake.walletTransactionFromIdRequests = 0;

      final result = await sync.syncWorkspace(setup.workspaceId, force: true);
      expect(
        result.resources
            .firstWhere((r) => r.resource == 'wallet_transactions')
            .status,
        'synced',
      );
      expect(fake.walletTransactionFromIdRequests, 0);
      expect(
        fixture.database.db
            .select('SELECT COUNT(*) AS c FROM wallet_transactions')
            .first['c'],
        5,
      );
      expect(
        fixture.database.db
            .select(
              'SELECT is_buy FROM wallet_transactions WHERE transaction_id = 8004',
            )
            .first['is_buy'],
        0,
      );
    },
  );

  test('failed wallet transaction sync keeps old rows', () async {
    await sync.syncWorkspace(setup.workspaceId, force: true);
    fake.failTransactions = true;
    fake.walletTransactionsVersion++;
    final result = await sync.syncWorkspace(setup.workspaceId, force: true);
    final transactionResult = result.resources.firstWhere(
      (r) => r.resource == 'wallet_transactions',
    );
    expect(transactionResult.status, 'error');
    expect(transactionResult.errorCode, 'esi_http_500');
    expect(
      fixture.database.db
          .select('SELECT COUNT(*) AS c FROM wallet_transactions')
          .first['c'],
      4,
    );
  });

  test('alerts derive fuel and sync failures with module visibility', () async {
    await sync.syncWorkspace(setup.workspaceId, force: true);
    fake.structures.first['fuel_expires'] = DateTime.now()
        .toUtc()
        .add(const Duration(hours: 2))
        .toIso8601String();
    fake.structuresVersion++;
    fake.failAssets = true;
    fake.assetsVersion++;
    await sync.syncWorkspace(setup.workspaceId, force: true);

    final (adminStatus, adminBody) = await _call(
      fixture,
      'GET',
      '/v1/workspaces/${setup.workspaceId}/alerts',
      token: setup.accessToken,
    );
    expect(adminStatus, 200);
    final adminFeed = adminBody['data'] as Map<String, dynamic>;
    expect(adminFeed['generatedAt'], isNotNull);
    final adminAlerts = adminFeed['alerts'] as List;
    final fuel = adminAlerts.firstWhere(
      (alert) => (alert as Map)['kind'] == 'structure_fuel',
    ) as Map;
    expect(fuel['severity'], 'critical');
    expect(fuel['module'], 'structures');
    expect(fuel['entityId'], '9001');
    expect(fuel['entityName'], 'Test Citadel');
    expect(fuel['typeName'], 'Fortizar');
    expect(fuel['systemName'], 'Jita');
    final assetFailure = adminAlerts.firstWhere(
      (alert) =>
          (alert as Map)['kind'] == 'sync_error' &&
          alert['resource'] == 'assets',
    ) as Map;
    expect(assetFailure['module'], 'assets');
    expect(assetFailure['severity'], 'warning');

    final (_, invite) = await _call(
      fixture,
      'POST',
      '/v1/workspaces/${setup.workspaceId}/invites',
      token: setup.accessToken,
      body: {},
    );
    final inviteCode = (invite['data'] as Map)['code'] as String;
    final (_, bobLogin) = await _call(
      fixture,
      'POST',
      '/v1/auth/eve',
      body: {'accessToken': 'token-bob'},
    );
    final bobAccess =
        ((bobLogin['data'] as Map)['tokens'] as Map)['accessToken'] as String;
    expect(
      (await _call(
        fixture,
        'POST',
        '/v1/invites/redeem',
        token: bobAccess,
        body: {'code': inviteCode},
      )).$1,
      200,
    );
    final (bobStatus, bobBody) = await _call(
      fixture,
      'GET',
      '/v1/workspaces/${setup.workspaceId}/alerts',
      token: bobAccess,
    );
    expect(bobStatus, 200);
    final bobAlerts = (bobBody['data'] as Map)['alerts'] as List;
    expect(
      bobAlerts.where((alert) => (alert as Map)['kind'] == 'structure_fuel'),
      isNotEmpty,
    );
    expect(
      bobAlerts.where(
        (alert) =>
            (alert as Map)['kind'] == 'sync_error' &&
            alert['resource'] == 'assets',
      ),
      isEmpty,
    );
  });

  test(
    'workspace admins without a data source receive an authorization alert',
    () async {
      final (_, carolLogin) = await _call(
        fixture,
        'POST',
        '/v1/auth/eve',
        body: {'accessToken': 'token-carol'},
      );
      final carolAccess =
          ((carolLogin['data'] as Map)['tokens'] as Map)['accessToken']
              as String;
      final (_, created) = await _call(
        fixture,
        'POST',
        '/v1/workspaces',
        token: carolAccess,
      );
      final workspaceId = (created['data'] as Map)['id'] as String;
      final (status, body) = await _call(
        fixture,
        'GET',
        '/v1/workspaces/$workspaceId/alerts',
        token: carolAccess,
      );
      expect(status, 200);
      final alerts = (body['data'] as Map)['alerts'] as List;
      expect(
        alerts.where(
          (alert) => (alert as Map)['kind'] == 'authorization_missing',
        ),
        hasLength(1),
      );
    },
  );

  test('data endpoints are gated by game-role modules', () async {
    await sync.syncWorkspace(setup.workspaceId, force: true);

    final (membersStatus, membersBody) = await _call(
      fixture,
      'GET',
      '/v1/workspaces/${setup.workspaceId}/members',
      token: setup.accessToken,
    );
    expect(membersStatus, 200);
    expect(membersBody['data'], hasLength(2));

    final (memberRolesStatus, memberRolesBody) = await _call(
      fixture,
      'GET',
      '/v1/workspaces/${setup.workspaceId}/member-roles',
      token: setup.accessToken,
    );
    expect(memberRolesStatus, 200);
    expect(memberRolesBody['data'], hasLength(2));

    final (titlesStatus, titlesBody) = await _call(
      fixture,
      'GET',
      '/v1/workspaces/${setup.workspaceId}/titles',
      token: setup.accessToken,
    );
    expect(titlesStatus, 200);
    expect(titlesBody['data'], hasLength(2));

    final (memberTitlesStatus, memberTitlesBody) = await _call(
      fixture,
      'GET',
      '/v1/workspaces/${setup.workspaceId}/member-titles',
      token: setup.accessToken,
    );
    expect(memberTitlesStatus, 200);
    expect(memberTitlesBody['data'], hasLength(2));

    final (divisionsStatus, divisionsBody) = await _call(
      fixture,
      'GET',
      '/v1/workspaces/${setup.workspaceId}/divisions',
      token: setup.accessToken,
    );
    expect(divisionsStatus, 200);
    expect(divisionsBody['data'], hasLength(4));

    final (assetsStatus, assetsBody) = await _call(
      fixture,
      'GET',
      '/v1/workspaces/${setup.workspaceId}/assets?limit=1',
      token: setup.accessToken,
    );
    expect(assetsStatus, 200);
    final assets = assetsBody['data'] as Map<String, dynamic>;
    final summary = assets['summary'] as Map;
    expect(summary['totalItems'], 2);
    expect(summary['valuedItems'], 2);
    expect(summary['unvaluedItems'], 0);
    expect(summary['estimatedValue'], 480.0);
    expect(summary['pricesFetchedAt'], isNotNull);
    expect(assets['items'], hasLength(1));
    final firstAsset = (assets['items'] as List).first as Map;
    expect(firstAsset['unitValue'], 4.0);
    expect(firstAsset['estimatedValue'], 400.0);

    final (walletsStatus, walletsBody) = await _call(
      fixture,
      'GET',
      '/v1/workspaces/${setup.workspaceId}/wallets',
      token: setup.accessToken,
    );
    expect(walletsStatus, 200);
    expect(walletsBody['data'], hasLength(2));

    final (journalStatus, journalBody) = await _call(
      fixture,
      'GET',
      '/v1/workspaces/${setup.workspaceId}/wallet-journal?limit=1',
      token: setup.accessToken,
    );
    expect(journalStatus, 200);
    final journal = journalBody['data'] as Map<String, dynamic>;
    expect(journal['total'], 2);
    expect(journal['items'], hasLength(1));
    final firstJournal = (journal['items'] as List).first as Map;
    expect(firstJournal['division'], 1);
    expect(firstJournal['entryId'], '7001');
    expect(firstJournal['amount'], '1000.5');
    expect(firstJournal['description'], 'Sold Tritanium');

    final (filteredStatus, filteredBody) = await _call(
      fixture,
      'GET',
      '/v1/workspaces/${setup.workspaceId}/wallet-journal?division=2',
      token: setup.accessToken,
    );
    expect(filteredStatus, 200);
    final filtered = filteredBody['data'] as Map<String, dynamic>;
    expect(filtered['total'], 1);
    expect(
      ((filtered['items'] as List).single as Map)['refType'],
      'bounty_prizes',
    );

    final (transactionsStatus, transactionsBody) = await _call(
      fixture,
      'GET',
      '/v1/workspaces/${setup.workspaceId}/wallet-transactions?division=1',
      token: setup.accessToken,
    );
    expect(transactionsStatus, 200);
    final transactions = transactionsBody['data'] as Map<String, dynamic>;
    expect(transactions['total'], 3);
    final transactionItems = transactions['items'] as List;
    expect(transactionItems, hasLength(3));
    final firstTransaction = transactionItems.first as Map;
    expect(firstTransaction['transactionId'], '8003');
    expect(firstTransaction['quantity'], 100);
    expect(firstTransaction['unitPrice'], '4.0');
    expect(firstTransaction['totalValue'], '400.0');
    expect(firstTransaction['typeName'], 'Mexallon');
    expect(firstTransaction['clientName'], 'Bob Station');
    expect(firstTransaction['locationName'], startsWith('Jita IV'));
    expect(firstTransaction['isBuy'], isTrue);

    final (structuresStatus, structuresBody) = await _call(
      fixture,
      'GET',
      '/v1/workspaces/${setup.workspaceId}/structures',
      token: setup.accessToken,
    );
    expect(structuresStatus, 200);
    expect(structuresBody['data'], hasLength(1));
    final structure = (structuresBody['data'] as List).first as Map;
    expect(structure['typeName'], 'Fortizar');
    expect(structure['systemName'], 'Jita');

    final (statusCode, statusBody) = await _call(
      fixture,
      'GET',
      '/v1/workspaces/${setup.workspaceId}/sync-status',
      token: setup.accessToken,
    );
    expect(statusCode, 200);
    expect(statusBody['data'], hasLength(11));
    expect(
      (statusBody['data'] as List).where((r) {
        final resource = (r as Map)['resource'] as String;
        return resource.startsWith('wallet_journal:') ||
            resource.startsWith('wallet_transactions:');
      }),
      isEmpty,
    );

    final (_, invite) = await _call(
      fixture,
      'POST',
      '/v1/workspaces/${setup.workspaceId}/invites',
      token: setup.accessToken,
      body: {},
    );
    final code = (invite['data'] as Map)['code'] as String;
    final (_, bobLogin) = await _call(
      fixture,
      'POST',
      '/v1/auth/eve',
      body: {'accessToken': 'token-bob'},
    );
    final bobAccess =
        ((bobLogin['data'] as Map)['tokens'] as Map)['accessToken'] as String;
    expect(
      (await _call(
        fixture,
        'POST',
        '/v1/invites/redeem',
        token: bobAccess,
        body: {'code': code},
      )).$1,
      200,
    );

    final (bobAssets, bobAssetsBody) = await _call(
      fixture,
      'GET',
      '/v1/workspaces/${setup.workspaceId}/assets',
      token: bobAccess,
    );
    expect(bobAssets, 403);
    expect((bobAssetsBody['error'] as Map)['code'], 'module_not_visible');

    final (bobWallets, _) = await _call(
      fixture,
      'GET',
      '/v1/workspaces/${setup.workspaceId}/wallets',
      token: bobAccess,
    );
    expect(bobWallets, 403);

    final (bobJournal, _) = await _call(
      fixture,
      'GET',
      '/v1/workspaces/${setup.workspaceId}/wallet-journal',
      token: bobAccess,
    );
    expect(bobJournal, 403);

    final (bobTransactions, _) = await _call(
      fixture,
      'GET',
      '/v1/workspaces/${setup.workspaceId}/wallet-transactions',
      token: bobAccess,
    );
    expect(bobTransactions, 403);

    final (bobStructures, _) = await _call(
      fixture,
      'GET',
      '/v1/workspaces/${setup.workspaceId}/structures',
      token: bobAccess,
    );
    expect(bobStructures, 200);

    final (bobTitles, _) = await _call(
      fixture,
      'GET',
      '/v1/workspaces/${setup.workspaceId}/titles',
      token: bobAccess,
    );
    expect(bobTitles, 403);

    final (bobDivisions, _) = await _call(
      fixture,
      'GET',
      '/v1/workspaces/${setup.workspaceId}/divisions',
      token: bobAccess,
    );
    expect(bobDivisions, 403);

    final (bobSync, _) = await _call(
      fixture,
      'POST',
      '/v1/workspaces/${setup.workspaceId}/sync',
      token: bobAccess,
    );
    expect(bobSync, 403);

    final (adminSync, adminSyncBody) = await _call(
      fixture,
      'POST',
      '/v1/workspaces/${setup.workspaceId}/sync',
      token: setup.accessToken,
    );
    expect(adminSync, 200, reason: '$adminSyncBody');
  });
}
