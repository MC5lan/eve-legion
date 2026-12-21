/// EVE ESI scopes requested by EVE Legion.
///
/// Identity and role verification uses [corporationRoles]. The remaining
/// scopes are requested only when a character is enabled as a data source.
abstract final class EveScopes {
  static const corporationRoles = 'esi-characters.read_corporation_roles.v1';
  static const corporationMembership =
      'esi-corporations.read_corporation_membership.v1';
  static const corporationTitles = 'esi-corporations.read_titles.v1';
  static const corporationDivisions = 'esi-corporations.read_divisions.v1';
  static const corporationAssets = 'esi-assets.read_corporation_assets.v1';
  static const corporationWallets = 'esi-wallet.read_corporation_wallets.v1';
  static const corporationStructures = 'esi-corporations.read_structures.v1';

  static const login = <String>[corporationRoles];

  static const data = <String>[
    corporationRoles,
    corporationMembership,
    corporationTitles,
    corporationDivisions,
    corporationAssets,
    corporationWallets,
    corporationStructures,
  ];
}
