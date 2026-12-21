import 'package:eve_legion_app/l10n/l10n.dart';
import 'package:eve_legion_app/l10n/translations_en.dart';
import 'package:test/test.dart';

final _placeholder = RegExp(r'\{\d+\}');
final _cjk = RegExp(r'[\u3400-\u9fff]');

void main() {
  tearDown(() => L10n.current = AppLanguage.zh);

  test('English dictionary preserves every placeholder and has no Chinese', () {
    expect(translationsEn, isNotEmpty);
    translationsEn.forEach((zh, en) {
      expect(
        _placeholder.allMatches(zh).map((m) => m.group(0)).toList()..sort(),
        _placeholder.allMatches(en).map((m) => m.group(0)).toList()..sort(),
        reason: 'placeholder mismatch for "$zh"',
      );
      expect(_cjk.hasMatch(en), isFalse, reason: 'untranslated value "$en"');
      expect(en.trim(), isNotEmpty, reason: 'empty translation for "$zh"');
    });
  });

  test('language switch changes strings and placeholder values', () {
    L10n.current = AppLanguage.zh;
    expect(tr('军团成员'), '军团成员');
    expect(trf('已授权 {0} 个数据源角色。', [2]), '已授权 2 个数据源角色。');

    L10n.current = AppLanguage.en;
    expect(tr('军团成员'), 'Corporation members');
    expect(trf('已授权 {0} 个数据源角色。', [2]), '2 characters authorized.');
    expect(tr('指挥舱'), 'Dashboard');
    expect(tr('搜索成员、角色、头衔或 ID'), 'Search members, roles, titles or ID');
    expect(tr('未翻译的词'), '未翻译的词');
  });
}
