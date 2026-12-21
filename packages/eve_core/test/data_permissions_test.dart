import 'package:eve_core/eve_core.dart';
import 'package:test/test.dart';

EveGameRoleSnapshot snapshot({
  bool member = true,
  bool ceo = false,
  Iterable<String> roles = const [],
}) => EveGameRoleSnapshot(isCorpMember: member, isCeo: ceo, roles: roles);

void main() {
  test('non-members cannot see any data', () {
    final nonMember = snapshot(
      member: false,
      roles: [EveCorpRoleNames.director],
    );
    for (final module in EveDataModule.values) {
      expect(
        EveDataPermissions.canView(module, nonMember),
        isFalse,
        reason: module.name,
      );
    }
  });

  test('any member can see the member list only', () {
    final plain = snapshot();
    expect(EveDataPermissions.visibleModules(plain), {EveDataModule.members});
    expect(EveDataPermissions.canView(EveDataModule.assets, plain), isFalse);
    expect(EveDataPermissions.canView(EveDataModule.wallets, plain), isFalse);
  });

  test('Accountant sees wallets but not assets', () {
    final accountant = snapshot(roles: [EveCorpRoleNames.accountant]);
    expect(
      EveDataPermissions.canView(EveDataModule.wallets, accountant),
      isTrue,
    );
    expect(
      EveDataPermissions.canView(
        EveDataModule.wallets,
        snapshot(roles: [EveCorpRoleNames.juniorAccountant]),
      ),
      isTrue,
    );
    expect(
      EveDataPermissions.canView(EveDataModule.assets, accountant),
      isFalse,
    );
    expect(
      EveDataPermissions.canView(EveDataModule.structures, accountant),
      isFalse,
    );
  });

  test('Station Manager sees structures without becoming Director', () {
    final stationManager = snapshot(roles: [EveCorpRoleNames.stationManager]);
    expect(
      EveDataPermissions.canView(EveDataModule.structures, stationManager),
      isTrue,
    );
    expect(
      EveDataPermissions.canView(EveDataModule.assets, stationManager),
      isFalse,
    );
  });

  test('Personnel Manager sees member roles but not titles', () {
    final personnel = snapshot(roles: [EveCorpRoleNames.personnelManager]);
    expect(
      EveDataPermissions.canView(EveDataModule.memberRoles, personnel),
      isTrue,
    );
    expect(
      EveDataPermissions.canView(EveDataModule.memberTitles, personnel),
      isFalse,
    );
  });

  test('Director includes every other role and CFO-equivalent access', () {
    final director = snapshot(roles: [EveCorpRoleNames.director]);
    expect(
      EveDataPermissions.visibleModules(director),
      EveDataModule.values.toSet(),
    );
  });

  test('CEO is treated like Director even when roles list omits Director', () {
    final ceo = snapshot(ceo: true);
    expect(
      EveDataPermissions.visibleModules(ceo),
      EveDataModule.values.toSet(),
    );
  });

  test('manual allow overrides missing game role; deny overrides Director', () {
    final plain = snapshot();
    expect(
      EveDataPermissions.canView(
        EveDataModule.wallets,
        plain,
        overrides: {EveDataModule.wallets: EvePermissionEffect.allow},
      ),
      isTrue,
    );
    final director = snapshot(roles: [EveCorpRoleNames.director]);
    expect(
      EveDataPermissions.canView(
        EveDataModule.assets,
        director,
        overrides: {EveDataModule.assets: EvePermissionEffect.deny},
      ),
      isFalse,
    );
  });

  test('manual allow cannot bypass corporation membership', () {
    final nonMember = snapshot(member: false);
    expect(
      EveDataPermissions.canView(
        EveDataModule.wallets,
        nonMember,
        overrides: {EveDataModule.wallets: EvePermissionEffect.allow},
      ),
      isFalse,
    );
  });
}
