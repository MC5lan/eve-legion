import 'package:eve_core/eve_core.dart';
import 'package:eve_host/eve_host.dart';

typedef EsiRequestHandler = Future<EsiResponse> Function(
  String method,
  String path, {
  Map<String, String>? query,
  String? accessToken,
  Map<String, String>? headers,
  Object? jsonBody,
});

class FakeEveVerifier implements EveTokenVerifier {
  FakeEveVerifier(this.characters, {Map<String, Set<String>>? scopes})
    : scopes = scopes ?? {};

  final Map<String, int> characters;
  final Map<String, Set<String>> scopes;

  @override
  Future<EveTokenClaims> validate(String rawToken) async {
    final id = characters[rawToken];
    if (id == null) {
      throw const EveTokenException('invalid_token', 'Unknown test token');
    }
    return EveTokenClaims(
      characterId: id,
      characterName: 'Character $id',
      scopes: scopes[rawToken] ?? {EveScopes.corporationRoles},
      expiresAt: DateTime.now().add(const Duration(minutes: 15)),
    );
  }
}

class FakeEsi implements EsiGateway {
  FakeEsi({
    required this.characters,
    required this.corporations,
    required this.roles,
    this.requestHandler,
  });

  final Map<int, EveCharacterDetails> characters;
  final Map<int, EveCorporationDetails> corporations;
  final Map<int, EveCharacterRoles> roles;
  EsiRequestHandler? requestHandler;

  @override
  Future<EsiResponse> request(
    String method,
    String path, {
    Map<String, String>? query,
    String? accessToken,
    Map<String, String>? headers,
    Object? jsonBody,
  }) async {
    final handler = requestHandler;
    if (handler == null) {
      throw UnimplementedError('FakeEsi.request is not configured');
    }
    return handler(
      method,
      path,
      query: query,
      accessToken: accessToken,
      headers: headers,
      jsonBody: jsonBody,
    );
  }

  @override
  Future<EveCharacterDetails> getCharacter(int characterId) async =>
      characters[characterId]!;

  @override
  Future<EveCorporationDetails> getCorporation(int corporationId) async =>
      corporations[corporationId]!;

  @override
  Future<EveCharacterRoles> getCharacterRoles(
    int characterId, {
    required String accessToken,
  }) async => roles[characterId] ?? emptyRoles();
}

class FakePriceSource implements MarketPriceSource {
  FakePriceSource({Map<int, MarketPrice>? prices})
    : prices =
          prices ??
          {
            34: const MarketPrice(
              typeId: 34,
              buyMax: 3.5,
              sellMin: 4.0,
              buyWeightedAverage: 3.2,
              sellWeightedAverage: 4.1,
            ),
            35: const MarketPrice(
              typeId: 35,
              buyMax: 15.0,
              sellMin: 16.0,
              buyWeightedAverage: 14.5,
              sellWeightedAverage: 17.0,
            ),
            36: const MarketPrice(
              typeId: 36,
              buyMax: 20.0,
              sellMin: 22.0,
              buyWeightedAverage: 19.0,
              sellWeightedAverage: 23.0,
            ),
          };

  final Map<int, MarketPrice> prices;
  final List<int> requested = [];

  @override
  Future<Map<int, MarketPrice>> fetchPrices(Iterable<int> typeIds) async {
    final list = typeIds.toList();
    requested.addAll(list);
    return {
      for (final id in list)
        if (prices[id] != null) id: prices[id]!,
    };
  }
}

EveCharacterRoles emptyRoles() => EveCharacterRoles(
  roles: const [],
  rolesAtBase: const [],
  rolesAtHq: const [],
  rolesAtOther: const [],
);

class HostFixture {
  HostFixture({String? localSecret, EsiRequestHandler? requestHandler})
    : database = HostDatabase.inMemory(),
      config = HostConfig(
        clientId: 'test-client',
        tokenEncryptionKey: List<int>.generate(32, (i) => i),
        localSecret: localSecret,
      ) {
    verifier = FakeEveVerifier(
      {
        'token-alice': 1001,
        'token-bob': 1002,
        'token-carol': 1003,
        'token-dave': 1004,
        'token-erin': 1005,
        'data-alice': 1001,
        'data-role-only': 1001,
        'data-bob': 1002,
      },
      scopes: {
        'data-alice': EveScopes.data.toSet(),
        'data-role-only': {EveScopes.corporationRoles},
        'data-bob': EveScopes.data.toSet(),
      },
    );
    esi = FakeEsi(
      characters: {
        1001: const EveCharacterDetails(
          id: 1001,
          name: 'Alice Director',
          corporationId: 500,
          allianceId: null,
        ),
        1002: const EveCharacterDetails(
          id: 1002,
          name: 'Bob Station',
          corporationId: 500,
          allianceId: null,
        ),
        1003: const EveCharacterDetails(
          id: 1003,
          name: 'Carol Other',
          corporationId: 600,
          allianceId: null,
        ),
        1004: const EveCharacterDetails(
          id: 1004,
          name: 'Dave Accountant',
          corporationId: 500,
          allianceId: null,
        ),
        1005: const EveCharacterDetails(
          id: 1005,
          name: 'Erin Member',
          corporationId: 500,
          allianceId: null,
        ),
      },
      corporations: {
        500: const EveCorporationDetails(
          id: 500,
          name: 'Test Corporation',
          ticker: 'TEST',
          ceoId: 1001,
          memberCount: 5,
        ),
        600: const EveCorporationDetails(
          id: 600,
          name: 'Other Corporation',
          ticker: 'OTHR',
          ceoId: 1003,
          memberCount: 2,
        ),
      },
      roles: {
        1001: EveCharacterRoles(
          roles: const [EveCorpRoleNames.director],
          rolesAtBase: const [],
          rolesAtHq: const [],
          rolesAtOther: const [],
        ),
        1002: EveCharacterRoles(
          roles: const [],
          rolesAtBase: const [],
          rolesAtHq: const [EveCorpRoleNames.stationManager],
          rolesAtOther: const [],
        ),
        1003: EveCharacterRoles(
          roles: const [EveCorpRoleNames.director],
          rolesAtBase: const [],
          rolesAtHq: const [],
          rolesAtOther: const [],
        ),
        1004: EveCharacterRoles(
          roles: const [EveCorpRoleNames.accountant],
          rolesAtBase: const [],
          rolesAtHq: const [],
          rolesAtOther: const [],
        ),
        1005: emptyRoles(),
      },
      requestHandler: requestHandler,
    );
    sessions = SessionService(database);
    auth = AuthService(
      database,
      verifier: verifier,
      esi: esi,
      sessions: sessions,
    );
    workspaces = WorkspaceService(database, inviteTtl: const Duration(days: 7));
    authorizations = AuthorizationService(
      database,
      clientId: 'test-client',
      verifier: verifier,
      oauth: EveOAuthClient(),
      cipher: TokenCipher(config.tokenEncryptionKey),
    );
    prices = FakePriceSource();
    sync = SyncService(
      database,
      esi: esi,
      tokens: authorizations,
      prices: prices,
    );
    data = HostDataService(database);
    api = HostApi(
      config: config,
      auth: auth,
      authorizations: authorizations,
      data: data,
      workspaces: workspaces,
      sessions: sessions,
      sync: sync,
    );
  }

  final HostDatabase database;
  final HostConfig config;
  late final FakeEveVerifier verifier;
  late final FakeEsi esi;
  late final SessionService sessions;
  late final AuthService auth;
  late final AuthorizationService authorizations;
  late final FakePriceSource prices;
  late final SyncService sync;
  late final HostDataService data;
  late final WorkspaceService workspaces;
  late final HostApi api;

  void dispose() => database.close();
}
