class EveCharacterDetails {
  const EveCharacterDetails({
    required this.id,
    required this.name,
    required this.corporationId,
    required this.allianceId,
  });

  final int id;
  final String name;
  final int corporationId;
  final int? allianceId;

  factory EveCharacterDetails.fromJson(int id, Map<String, dynamic> json) {
    return EveCharacterDetails(
      id: id,
      name: json['name'] as String,
      corporationId: json['corporation_id'] as int,
      allianceId: json['alliance_id'] as int?,
    );
  }
}

class EveCorporationDetails {
  const EveCorporationDetails({
    required this.id,
    required this.name,
    required this.ticker,
    required this.ceoId,
    required this.memberCount,
  });

  final int id;
  final String name;
  final String ticker;
  final int ceoId;
  final int memberCount;

  factory EveCorporationDetails.fromJson(int id, Map<String, dynamic> json) {
    return EveCorporationDetails(
      id: id,
      name: json['name'] as String,
      ticker: json['ticker'] as String,
      ceoId: json['ceo_id'] as int,
      memberCount: json['member_count'] as int,
    );
  }
}

class EveCharacterRoles {
  EveCharacterRoles({
    required Iterable<String> roles,
    required Iterable<String> rolesAtBase,
    required Iterable<String> rolesAtHq,
    required Iterable<String> rolesAtOther,
  }) : roles = Set.unmodifiable(roles),
       rolesAtBase = Set.unmodifiable(rolesAtBase),
       rolesAtHq = Set.unmodifiable(rolesAtHq),
       rolesAtOther = Set.unmodifiable(rolesAtOther);

  final Set<String> roles;
  final Set<String> rolesAtBase;
  final Set<String> rolesAtHq;
  final Set<String> rolesAtOther;

  Set<String> get allRoles => {
    ...roles,
    ...rolesAtBase,
    ...rolesAtHq,
    ...rolesAtOther,
  };

  factory EveCharacterRoles.fromJson(Map<String, dynamic> json) {
    Iterable<String> list(String key) =>
        (json[key] as List?)?.whereType<String>() ?? const [];
    return EveCharacterRoles(
      roles: list('roles'),
      rolesAtBase: list('roles_at_base'),
      rolesAtHq: list('roles_at_hq'),
      rolesAtOther: list('roles_at_other'),
    );
  }
}
