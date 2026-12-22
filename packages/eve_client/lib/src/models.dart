class HostSession {
  const HostSession({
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

  factory HostSession.fromJson(Map<String, dynamic> json) => HostSession(
    sessionId: json['sessionId'] as String,
    accessToken: json['accessToken'] as String,
    refreshToken: json['refreshToken'] as String,
    accessExpiresAt: DateTime.parse(json['accessExpiresAt'] as String),
    refreshExpiresAt: DateTime.parse(json['refreshExpiresAt'] as String),
  );

  Map<String, Object?> toJson() => {
    'sessionId': sessionId,
    'accessToken': accessToken,
    'refreshToken': refreshToken,
    'accessExpiresAt': accessExpiresAt.toIso8601String(),
    'refreshExpiresAt': refreshExpiresAt.toIso8601String(),
  };
}

class CharacterSummary {
  const CharacterSummary({
    required this.characterId,
    required this.name,
    required this.corporationId,
    required this.roles,
    required this.rolesSyncedAt,
  });

  final String characterId;
  final String name;
  final String corporationId;
  final Set<String> roles;
  final DateTime rolesSyncedAt;

  factory CharacterSummary.fromJson(Map<String, dynamic> json) =>
      CharacterSummary(
        characterId: json['characterId'] as String,
        name: json['name'] as String,
        corporationId: json['corporationId'] as String,
        roles: {...(json['roles'] as List? ?? const []).whereType<String>()},
        rolesSyncedAt: DateTime.parse(json['rolesSyncedAt'] as String),
      );
}

class WorkspaceSummary {
  const WorkspaceSummary({
    required this.id,
    required this.corporationId,
    required this.name,
    required this.isAdmin,
  });

  final String id;
  final String corporationId;
  final String name;
  final bool isAdmin;

  factory WorkspaceSummary.fromJson(Map<String, dynamic> json) =>
      WorkspaceSummary(
        id: json['id'] as String,
        corporationId: json['corporationId'] as String,
        name: json['name'] as String,
        isAdmin: json['isAdmin'] as bool? ?? false,
      );
}

class HostUserProfile {
  const HostUserProfile({
    required this.accountId,
    required this.activeCharacterId,
    required this.characters,
    required this.workspaces,
  });

  final String accountId;
  final String activeCharacterId;
  final List<CharacterSummary> characters;
  final List<WorkspaceSummary> workspaces;

  factory HostUserProfile.fromJson(Map<String, dynamic> json) =>
      HostUserProfile(
        accountId: json['accountId'] as String,
        activeCharacterId: json['activeCharacterId'] as String,
        characters: [
          for (final item in (json['characters'] as List? ?? const []))
            CharacterSummary.fromJson(item as Map<String, dynamic>),
        ],
        workspaces: [
          for (final item in (json['workspaces'] as List? ?? const []))
            WorkspaceSummary.fromJson(item as Map<String, dynamic>),
        ],
      );
}

class LoginResult {
  const LoginResult({required this.session, required this.profile});

  final HostSession session;
  final HostUserProfile profile;
}

class WorkspaceAccess {
  const WorkspaceAccess({
    required this.id,
    required this.corporationId,
    required this.name,
    required this.corporationName,
    required this.ticker,
    required this.isAdmin,
    required this.activeCharacterId,
    required this.isCorpMember,
    required this.isCeo,
    required this.gameRoles,
    required this.rolesSyncedAt,
    required this.effectiveModules,
    required this.overrides,
  });

  final String id;
  final String corporationId;
  final String name;
  final String corporationName;
  final String ticker;
  final bool isAdmin;
  final String activeCharacterId;
  final bool isCorpMember;
  final bool isCeo;
  final Set<String> gameRoles;
  final DateTime rolesSyncedAt;
  final Set<String> effectiveModules;
  final Map<String, String> overrides;

  factory WorkspaceAccess.fromJson(
    Map<String, dynamic> json,
  ) => WorkspaceAccess(
    id: json['id'] as String,
    corporationId: json['corporationId'] as String,
    name: json['name'] as String,
    corporationName: json['corporationName'] as String,
    ticker: json['ticker'] as String,
    isAdmin: json['isAdmin'] as bool? ?? false,
    activeCharacterId: json['activeCharacterId'] as String,
    isCorpMember: json['isCorpMember'] as bool? ?? false,
    isCeo: json['isCeo'] as bool? ?? false,
    gameRoles: {
      ...(json['gameRoles'] as List? ?? const []).whereType<String>(),
    },
    rolesSyncedAt: DateTime.parse(json['rolesSyncedAt'] as String),
    effectiveModules: {
      ...(json['effectiveModules'] as List? ?? const []).whereType<String>(),
    },
    overrides: {
      for (final entry
          in ((json['overrides'] as Map?) ?? const <String, dynamic>{}).entries)
        entry.key as String: entry.value as String,
    },
  );

  bool canView(String module) => effectiveModules.contains(module);
}

class WorkspaceMember {
  const WorkspaceMember({
    required this.accountId,
    required this.characterId,
    required this.characterName,
    required this.isAdmin,
    required this.joinedAt,
    required this.isCorpMember,
    required this.gameRoles,
    required this.effectiveModules,
    required this.overrides,
  });

  final String accountId;
  final String characterId;
  final String characterName;
  final bool isAdmin;
  final DateTime joinedAt;
  final bool isCorpMember;
  final Set<String> gameRoles;
  final Set<String> effectiveModules;
  final Map<String, String> overrides;

  factory WorkspaceMember.fromJson(
    Map<String, dynamic> json,
  ) => WorkspaceMember(
    accountId: json['accountId'] as String,
    characterId: json['characterId'] as String,
    characterName: json['characterName'] as String,
    isAdmin: json['isAdmin'] as bool? ?? false,
    joinedAt: DateTime.parse(json['joinedAt'] as String),
    isCorpMember: json['isCorpMember'] as bool? ?? false,
    gameRoles: {
      ...(json['gameRoles'] as List? ?? const []).whereType<String>(),
    },
    effectiveModules: {
      ...(json['effectiveModules'] as List? ?? const []).whereType<String>(),
    },
    overrides: {
      for (final entry
          in ((json['overrides'] as Map?) ?? const <String, dynamic>{}).entries)
        entry.key as String: entry.value as String,
    },
  );
}

class HostInvite {
  const HostInvite({
    required this.code,
    required this.workspaceId,
    required this.isAdmin,
    required this.expiresAt,
  });

  final String code;
  final String workspaceId;
  final bool isAdmin;
  final DateTime expiresAt;

  factory HostInvite.fromJson(Map<String, dynamic> json) => HostInvite(
    code: json['code'] as String,
    workspaceId: json['workspaceId'] as String,
    isAdmin: json['isAdmin'] as bool? ?? false,
    expiresAt: DateTime.parse(json['expiresAt'] as String),
  );
}

class HostAuthorization {
  const HostAuthorization({
    required this.id,
    required this.workspaceId,
    required this.accountId,
    required this.characterId,
    required this.scopes,
    required this.status,
    required this.accessExpiresAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String workspaceId;
  final String accountId;
  final String characterId;
  final Set<String> scopes;
  final String status;
  final DateTime? accessExpiresAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory HostAuthorization.fromJson(Map<String, dynamic> json) =>
      HostAuthorization(
        id: json['id'] as String,
        workspaceId: json['workspaceId'] as String,
        accountId: json['accountId'] as String,
        characterId: json['characterId'] as String,
        scopes: {...(json['scopes'] as List? ?? const []).whereType<String>()},
        status: json['status'] as String,
        accessExpiresAt: json['accessExpiresAt'] == null
            ? null
            : DateTime.parse(json['accessExpiresAt'] as String),
        createdAt: DateTime.parse(json['createdAt'] as String),
        updatedAt: DateTime.parse(json['updatedAt'] as String),
      );
}

class HostMember {
  const HostMember({
    required this.characterId,
    required this.name,
    required this.isActive,
    required this.firstSeenAt,
    required this.lastSeenAt,
  });

  final String characterId;
  final String? name;
  final bool isActive;
  final DateTime firstSeenAt;
  final DateTime lastSeenAt;

  factory HostMember.fromJson(Map<String, dynamic> json) => HostMember(
    characterId: json['characterId'] as String,
    name: json['name'] as String?,
    isActive: json['isActive'] as bool? ?? false,
    firstSeenAt: DateTime.parse(json['firstSeenAt'] as String),
    lastSeenAt: DateTime.parse(json['lastSeenAt'] as String),
  );
}

class HostMemberEvent {
  const HostMemberEvent({
    required this.id,
    required this.characterId,
    required this.name,
    required this.eventType,
    required this.detectedAt,
    required this.metadata,
  });

  final String id;
  final String characterId;
  final String? name;
  final String eventType;
  final DateTime detectedAt;
  final Object? metadata;

  factory HostMemberEvent.fromJson(Map<String, dynamic> json) =>
      HostMemberEvent(
        id: json['id'] as String,
        characterId: json['characterId'] as String,
        name: json['name'] as String?,
        eventType: json['eventType'] as String,
        detectedAt: DateTime.parse(json['detectedAt'] as String),
        metadata: json['metadata'],
      );
}

class HostAsset {
  const HostAsset({
    required this.itemId,
    required this.typeId,
    required this.locationId,
    required this.locationFlag,
    required this.locationType,
    required this.quantity,
    required this.isSingleton,
    required this.isBlueprintCopy,
    required this.syncedAt,
    this.typeName,
    this.typeCategory,
    this.locationName,
    this.locationCategory,
    this.locationTypeId,
    this.systemId,
    this.systemName,
    this.unitValue,
    this.estimatedValue,
  });

  final String itemId;
  final String typeId;
  final String locationId;
  final String locationFlag;
  final String locationType;
  final int quantity;
  final bool isSingleton;
  final bool? isBlueprintCopy;
  final DateTime syncedAt;
  final String? typeName;
  final String? typeCategory;
  final String? locationName;
  final String? locationCategory;
  final String? locationTypeId;
  final String? systemId;
  final String? systemName;
  final double? unitValue;
  final double? estimatedValue;

  factory HostAsset.fromJson(Map<String, dynamic> json) => HostAsset(
    itemId: json['itemId'] as String,
    typeId: json['typeId'] as String,
    locationId: json['locationId'] as String,
    locationFlag: json['locationFlag'] as String,
    locationType: json['locationType'] as String,
    quantity: json['quantity'] as int,
    isSingleton: json['isSingleton'] as bool? ?? false,
    isBlueprintCopy: json['isBlueprintCopy'] as bool?,
    syncedAt: DateTime.parse(json['syncedAt'] as String),
    typeName: json['typeName'] as String?,
    typeCategory: json['typeCategory'] as String?,
    locationName: json['locationName'] as String?,
    locationCategory: json['locationCategory'] as String?,
    locationTypeId: json['locationTypeId'] as String?,
    systemId: json['systemId'] as String?,
    systemName: json['systemName'] as String?,
    unitValue: (json['unitValue'] as num?)?.toDouble(),
    estimatedValue: (json['estimatedValue'] as num?)?.toDouble(),
  );
}

class HostAssetPage {
  const HostAssetPage({
    required this.totalItems,
    required this.distinctTypes,
    required this.distinctLocations,
    required this.limit,
    required this.offset,
    required this.items,
    this.valuedItems = 0,
    this.unvaluedItems = 0,
    this.estimatedValue = 0,
    this.pricesFetchedAt,
    this.priceSource,
    this.priceMethod,
  });

  final int totalItems;
  final int distinctTypes;
  final int distinctLocations;
  final int limit;
  final int offset;
  final List<HostAsset> items;
  final int valuedItems;
  final int unvaluedItems;
  final double estimatedValue;
  final DateTime? pricesFetchedAt;
  final String? priceSource;
  final String? priceMethod;

  factory HostAssetPage.fromJson(Map<String, dynamic> json) {
    final summary = json['summary'] as Map<String, dynamic>? ?? const {};
    return HostAssetPage(
      totalItems: summary['totalItems'] as int? ?? 0,
      distinctTypes: summary['distinctTypes'] as int? ?? 0,
      distinctLocations: summary['distinctLocations'] as int? ?? 0,
      limit: json['limit'] as int? ?? 0,
      offset: json['offset'] as int? ?? 0,
      valuedItems: summary['valuedItems'] as int? ?? 0,
      unvaluedItems: summary['unvaluedItems'] as int? ?? 0,
      estimatedValue: (summary['estimatedValue'] as num?)?.toDouble() ?? 0,
      pricesFetchedAt: _dateOrNull(summary['pricesFetchedAt']),
      priceSource: summary['priceSource'] as String?,
      priceMethod: summary['priceMethod'] as String?,
      items: [
        for (final item in (json['items'] as List? ?? const []))
          HostAsset.fromJson(item as Map<String, dynamic>),
      ],
    );
  }
}

class HostAssetGroupLocation {
  const HostAssetGroupLocation({
    required this.locationId,
    required this.itemCount,
    required this.typeCount,
    required this.quantity,
    required this.estimatedValue,
    this.locationName,
    this.locationCategory,
    this.locationTypeId,
    this.unvaluedCount = 0,
  });

  final String locationId;
  final String? locationName;
  final String? locationCategory;
  final String? locationTypeId;
  final int itemCount;
  final int typeCount;
  final int quantity;
  final double estimatedValue;
  final int unvaluedCount;

  factory HostAssetGroupLocation.fromJson(Map<String, dynamic> json) =>
      HostAssetGroupLocation(
        locationId: json['locationId'] as String,
        locationName: json['locationName'] as String?,
        locationCategory: json['locationCategory'] as String?,
        locationTypeId: json['locationTypeId'] as String?,
        itemCount: json['itemCount'] as int? ?? 0,
        typeCount: json['typeCount'] as int? ?? 0,
        quantity: json['quantity'] as int? ?? 0,
        estimatedValue: (json['estimatedValue'] as num?)?.toDouble() ?? 0,
        unvaluedCount: json['unvaluedCount'] as int? ?? 0,
      );
}

class HostAssetGroupSystem {
  const HostAssetGroupSystem({
    required this.locationCount,
    required this.itemCount,
    required this.quantity,
    required this.estimatedValue,
    required this.locations,
    this.systemId,
    this.systemName,
  });

  final String? systemId;
  final String? systemName;
  final int locationCount;
  final int itemCount;
  final int quantity;
  final double estimatedValue;
  final List<HostAssetGroupLocation> locations;

  factory HostAssetGroupSystem.fromJson(Map<String, dynamic> json) =>
      HostAssetGroupSystem(
        systemId: json['systemId'] as String?,
        systemName: json['systemName'] as String?,
        locationCount: json['locationCount'] as int? ?? 0,
        itemCount: json['itemCount'] as int? ?? 0,
        quantity: json['quantity'] as int? ?? 0,
        estimatedValue: (json['estimatedValue'] as num?)?.toDouble() ?? 0,
        locations: [
          for (final item in (json['locations'] as List? ?? const []))
            HostAssetGroupLocation.fromJson(item as Map<String, dynamic>),
        ],
      );
}

/// Summary plus the assets grouped by solar system -> holding location.
class HostAssetGroups {
  const HostAssetGroups({
    required this.totalItems,
    required this.distinctTypes,
    required this.distinctLocations,
    required this.estimatedValue,
    required this.systems,
    this.valuedItems = 0,
    this.unvaluedItems = 0,
    this.pricesFetchedAt,
    this.priceSource,
    this.priceMethod,
  });

  final int totalItems;
  final int distinctTypes;
  final int distinctLocations;
  final int valuedItems;
  final int unvaluedItems;
  final double estimatedValue;
  final DateTime? pricesFetchedAt;
  final String? priceSource;
  final String? priceMethod;
  final List<HostAssetGroupSystem> systems;

  factory HostAssetGroups.fromJson(Map<String, dynamic> json) {
    final summary = json['summary'] as Map<String, dynamic>? ?? const {};
    return HostAssetGroups(
      totalItems: summary['totalItems'] as int? ?? 0,
      distinctTypes: summary['distinctTypes'] as int? ?? 0,
      distinctLocations: summary['distinctLocations'] as int? ?? 0,
      valuedItems: summary['valuedItems'] as int? ?? 0,
      unvaluedItems: summary['unvaluedItems'] as int? ?? 0,
      estimatedValue: (summary['estimatedValue'] as num?)?.toDouble() ?? 0,
      pricesFetchedAt: _dateOrNull(summary['pricesFetchedAt']),
      priceSource: summary['priceSource'] as String?,
      priceMethod: summary['priceMethod'] as String?,
      systems: [
        for (final item in (json['systems'] as List? ?? const []))
          HostAssetGroupSystem.fromJson(item as Map<String, dynamic>),
      ],
    );
  }
}

class HostAssetEvent {
  const HostAssetEvent({
    required this.id,
    required this.itemId,
    required this.typeId,
    required this.eventType,
    required this.detectedAt,
    required this.metadata,
    this.typeName,
  });

  final String id;
  final String itemId;
  final String? typeId;
  final String? typeName;
  final String eventType;
  final DateTime detectedAt;
  final Object? metadata;

  factory HostAssetEvent.fromJson(Map<String, dynamic> json) => HostAssetEvent(
    id: json['id'] as String,
    itemId: json['itemId'] as String,
    typeId: json['typeId'] as String?,
    typeName: json['typeName'] as String?,
    eventType: json['eventType'] as String,
    detectedAt: DateTime.parse(json['detectedAt'] as String),
    metadata: json['metadata'],
  );
}

class HostMemberRole {
  const HostMemberRole({
    required this.characterId,
    required this.name,
    required this.isActive,
    required this.roles,
    required this.grantableRoles,
    required this.syncedAt,
  });

  final String characterId;
  final String? name;
  final bool isActive;
  final Set<String> roles;
  final Set<String> grantableRoles;
  final DateTime syncedAt;

  factory HostMemberRole.fromJson(Map<String, dynamic> json) => HostMemberRole(
    characterId: json['characterId'] as String,
    name: json['name'] as String?,
    isActive: json['isActive'] as bool? ?? false,
    roles: {...(json['roles'] as List? ?? const []).whereType<String>()},
    grantableRoles: {
      ...(json['grantableRoles'] as List? ?? const []).whereType<String>(),
    },
    syncedAt: DateTime.parse(json['syncedAt'] as String),
  );
}

class HostWallet {
  const HostWallet({
    required this.division,
    required this.balance,
    required this.syncedAt,
  });

  final int division;
  final String balance;
  final DateTime syncedAt;

  factory HostWallet.fromJson(Map<String, dynamic> json) => HostWallet(
    division: json['division'] as int,
    balance: json['balance'] as String,
    syncedAt: DateTime.parse(json['syncedAt'] as String),
  );
}

class HostWalletTransaction {
  const HostWalletTransaction({
    required this.transactionId,
    required this.division,
    required this.date,
    required this.typeId,
    required this.typeName,
    required this.quantity,
    required this.unitPrice,
    required this.totalValue,
    required this.clientId,
    required this.clientName,
    required this.locationId,
    required this.locationName,
    required this.isBuy,
    required this.journalRefId,
    required this.syncedAt,
  });

  final String transactionId;
  final int division;
  final DateTime date;
  final String typeId;
  final String? typeName;
  final int quantity;
  final String unitPrice;
  final String? totalValue;
  final String clientId;
  final String? clientName;
  final String locationId;
  final String? locationName;
  final bool isBuy;
  final String journalRefId;
  final DateTime syncedAt;

  factory HostWalletTransaction.fromJson(Map<String, dynamic> json) =>
      HostWalletTransaction(
        transactionId: json['transactionId'] as String,
        division: json['division'] as int,
        date: DateTime.parse(json['date'] as String),
        typeId: json['typeId'] as String,
        typeName: json['typeName'] as String?,
        quantity: json['quantity'] as int,
        unitPrice: json['unitPrice'] as String,
        totalValue: json['totalValue'] as String?,
        clientId: json['clientId'] as String,
        clientName: json['clientName'] as String?,
        locationId: json['locationId'] as String,
        locationName: json['locationName'] as String?,
        isBuy: json['isBuy'] as bool,
        journalRefId: json['journalRefId'] as String,
        syncedAt: DateTime.parse(json['syncedAt'] as String),
      );
}

class HostWalletTransactionPage {
  const HostWalletTransactionPage({
    required this.division,
    required this.total,
    required this.limit,
    required this.offset,
    required this.items,
  });

  final int? division;
  final int total;
  final int limit;
  final int offset;
  final List<HostWalletTransaction> items;

  factory HostWalletTransactionPage.fromJson(Map<String, dynamic> json) =>
      HostWalletTransactionPage(
        division: json['division'] as int?,
        total: json['total'] as int? ?? 0,
        limit: json['limit'] as int? ?? 0,
        offset: json['offset'] as int? ?? 0,
        items: [
          for (final item in (json['items'] as List? ?? const []))
            HostWalletTransaction.fromJson(item as Map<String, dynamic>),
        ],
      );
}

class HostAlert {
  const HostAlert({
    required this.id,
    required this.kind,
    required this.severity,
    this.module,
    this.entityId,
    this.entityName,
    this.typeName,
    this.systemName,
    this.fuelExpires,
    this.resource,
    this.errorCode,
    this.message,
    this.occurredAt,
  });

  final String id;
  final String kind;
  final String severity;
  final String? module;
  final String? entityId;
  final String? entityName;
  final String? typeName;
  final String? systemName;
  final DateTime? fuelExpires;
  final String? resource;
  final String? errorCode;
  final String? message;
  final DateTime? occurredAt;

  factory HostAlert.fromJson(Map<String, dynamic> json) => HostAlert(
    id: json['id'] as String,
    kind: json['kind'] as String,
    severity: json['severity'] as String,
    module: json['module'] as String?,
    entityId: json['entityId'] as String?,
    entityName: json['entityName'] as String?,
    typeName: json['typeName'] as String?,
    systemName: json['systemName'] as String?,
    fuelExpires: _dateOrNull(json['fuelExpires']),
    resource: json['resource'] as String?,
    errorCode: json['errorCode'] as String?,
    message: json['message'] as String?,
    occurredAt: _dateOrNull(json['occurredAt']),
  );
}

class HostAlertFeed {
  const HostAlertFeed({required this.generatedAt, required this.alerts});

  final DateTime generatedAt;
  final List<HostAlert> alerts;

  factory HostAlertFeed.fromJson(Map<String, dynamic> json) => HostAlertFeed(
    generatedAt: DateTime.parse(json['generatedAt'] as String),
    alerts: [
      for (final item in (json['alerts'] as List? ?? const []))
        HostAlert.fromJson(item as Map<String, dynamic>),
    ],
  );
}

class HostWalletJournalEntry {
  const HostWalletJournalEntry({
    required this.entryId,
    required this.division,
    required this.date,
    required this.refType,
    required this.reason,
    required this.description,
    required this.firstPartyId,
    required this.secondPartyId,
    required this.amount,
    required this.balance,
    required this.contextId,
    required this.contextIdType,
    required this.tax,
    required this.taxReceiverId,
    required this.syncedAt,
  });

  final String entryId;
  final int division;
  final DateTime date;
  final String refType;
  final String? reason;
  final String description;
  final String? firstPartyId;
  final String? secondPartyId;
  final String? amount;
  final String? balance;
  final String? contextId;
  final String? contextIdType;
  final String? tax;
  final String? taxReceiverId;
  final DateTime syncedAt;

  factory HostWalletJournalEntry.fromJson(Map<String, dynamic> json) =>
      HostWalletJournalEntry(
        entryId: json['entryId'] as String,
        division: json['division'] as int,
        date: DateTime.parse(json['date'] as String),
        refType: json['refType'] as String,
        reason: json['reason'] as String?,
        description: json['description'] as String,
        firstPartyId: json['firstPartyId'] as String?,
        secondPartyId: json['secondPartyId'] as String?,
        amount: json['amount'] as String?,
        balance: json['balance'] as String?,
        contextId: json['contextId'] as String?,
        contextIdType: json['contextIdType'] as String?,
        tax: json['tax'] as String?,
        taxReceiverId: json['taxReceiverId'] as String?,
        syncedAt: DateTime.parse(json['syncedAt'] as String),
      );
}

class HostWalletJournalPage {
  const HostWalletJournalPage({
    required this.division,
    required this.total,
    required this.limit,
    required this.offset,
    required this.items,
  });

  final int? division;
  final int total;
  final int limit;
  final int offset;
  final List<HostWalletJournalEntry> items;

  factory HostWalletJournalPage.fromJson(Map<String, dynamic> json) =>
      HostWalletJournalPage(
        division: json['division'] as int?,
        total: json['total'] as int? ?? 0,
        limit: json['limit'] as int? ?? 0,
        offset: json['offset'] as int? ?? 0,
        items: [
          for (final item in (json['items'] as List? ?? const []))
            HostWalletJournalEntry.fromJson(item as Map<String, dynamic>),
        ],
      );
}

class HostStructure {
  const HostStructure({
    required this.structureId,
    required this.typeId,
    required this.systemId,
    required this.name,
    required this.state,
    required this.fuelExpires,
    required this.services,
    required this.syncedAt,
    this.typeName,
    this.systemName,
  });

  final String structureId;
  final String typeId;
  final String systemId;
  final String? name;
  final String state;
  final DateTime? fuelExpires;
  final List<Map<String, dynamic>> services;
  final DateTime syncedAt;
  final String? typeName;
  final String? systemName;

  factory HostStructure.fromJson(Map<String, dynamic> json) => HostStructure(
    structureId: json['structureId'] as String,
    typeId: json['typeId'] as String,
    systemId: json['systemId'] as String,
    name: json['name'] as String?,
    state: json['state'] as String,
    fuelExpires: json['fuelExpires'] == null
        ? null
        : DateTime.parse(json['fuelExpires'] as String),
    services: [
      for (final item in (json['services'] as List? ?? const []))
        Map<String, dynamic>.from(item as Map),
    ],
    syncedAt: DateTime.parse(json['syncedAt'] as String),
    typeName: json['typeName'] as String?,
    systemName: json['systemName'] as String?,
  );
}

class SyncResourceStatus {
  const SyncResourceStatus({
    required this.resource,
    required this.status,
    required this.lastAttemptAt,
    required this.lastSuccessAt,
    required this.expiresAt,
    required this.lastErrorCode,
    required this.lastErrorAt,
    required this.lastErrorMessage,
  });

  final String resource;
  final String? status;
  final DateTime? lastAttemptAt;
  final DateTime? lastSuccessAt;
  final DateTime? expiresAt;
  final String? lastErrorCode;
  final DateTime? lastErrorAt;
  final String? lastErrorMessage;

  factory SyncResourceStatus.fromJson(Map<String, dynamic> json) =>
      SyncResourceStatus(
        resource: json['resource'] as String,
        status: json['status'] as String?,
        lastAttemptAt: _dateOrNull(json['lastAttemptAt']),
        lastSuccessAt: _dateOrNull(json['lastSuccessAt']),
        expiresAt: _dateOrNull(json['expiresAt']),
        lastErrorCode: json['lastErrorCode'] as String?,
        lastErrorAt: _dateOrNull(json['lastErrorAt']),
        lastErrorMessage: json['lastErrorMessage'] as String?,
      );
}

class SyncResourceResult {
  const SyncResourceResult({
    required this.resource,
    required this.status,
    required this.records,
    required this.errorCode,
    required this.message,
  });

  final String resource;
  final String status;
  final int? records;
  final String? errorCode;
  final String? message;

  factory SyncResourceResult.fromJson(Map<String, dynamic> json) =>
      SyncResourceResult(
        resource: json['resource'] as String,
        status: json['status'] as String,
        records: json['records'] as int?,
        errorCode: json['errorCode'] as String?,
        message: json['message'] as String?,
      );
}

class SyncRunResult {
  const SyncRunResult({
    required this.workspaceId,
    required this.ranAt,
    required this.resources,
  });

  final String workspaceId;
  final DateTime ranAt;
  final List<SyncResourceResult> resources;

  factory SyncRunResult.fromJson(Map<String, dynamic> json) => SyncRunResult(
    workspaceId: json['workspaceId'] as String,
    ranAt: DateTime.parse(json['ranAt'] as String),
    resources: [
      for (final item in (json['resources'] as List? ?? const []))
        SyncResourceResult.fromJson(item as Map<String, dynamic>),
    ],
  );
}

class HostCorpTitle {
  const HostCorpTitle({
    required this.titleId,
    required this.name,
    required this.roles,
    required this.grantableRoles,
    required this.syncedAt,
  });

  final String titleId;
  final String name;
  final Set<String> roles;
  final Set<String> grantableRoles;
  final DateTime syncedAt;

  factory HostCorpTitle.fromJson(Map<String, dynamic> json) => HostCorpTitle(
    titleId: json['titleId'] as String,
    name: json['name'] as String? ?? '',
    roles: {...(json['roles'] as List? ?? const []).whereType<String>()},
    grantableRoles: {
      ...(json['grantableRoles'] as List? ?? const []).whereType<String>(),
    },
    syncedAt: DateTime.parse(json['syncedAt'] as String),
  );
}

class HostMemberTitle {
  const HostMemberTitle({
    required this.characterId,
    required this.name,
    required this.isActive,
    required this.titleIds,
    required this.syncedAt,
  });

  final String characterId;
  final String? name;
  final bool isActive;
  final Set<String> titleIds;
  final DateTime syncedAt;

  factory HostMemberTitle.fromJson(Map<String, dynamic> json) =>
      HostMemberTitle(
        characterId: json['characterId'] as String,
        name: json['name'] as String?,
        isActive: json['isActive'] as bool? ?? false,
        titleIds: {
          ...(json['titleIds'] as List? ?? const []).whereType<String>(),
        },
        syncedAt: DateTime.parse(json['syncedAt'] as String),
      );
}

class HostDivision {
  const HostDivision({
    required this.kind,
    required this.division,
    required this.name,
    required this.syncedAt,
  });

  final String kind;
  final int division;
  final String name;
  final DateTime syncedAt;

  factory HostDivision.fromJson(Map<String, dynamic> json) => HostDivision(
    kind: json['kind'] as String,
    division: json['division'] as int,
    name: json['name'] as String? ?? '',
    syncedAt: DateTime.parse(json['syncedAt'] as String),
  );
}

DateTime? _dateOrNull(Object? raw) =>
    raw is String ? DateTime.tryParse(raw) : null;
