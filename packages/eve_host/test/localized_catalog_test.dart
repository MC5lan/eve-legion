import 'package:eve_host/eve_host.dart';
import 'package:test/test.dart';

void main() {
  test('bundled catalog provides Chinese and English type names', () {
    final catalog = LocalizedCatalog.instance;
    expect(catalog.englishName(34), 'Tritanium');
    expect(catalog.chineseName(34), '三钛合金');
    expect(catalog.englishName(587), 'Rifter');
    expect(catalog.chineseName(587), isNotEmpty);
    expect(catalog.englishNames(const [34, 587, 99999999]), {
      34: 'Tritanium',
      587: 'Rifter',
    });
  });

  test('localized search matches names, groups and categories', () {
    final catalog = LocalizedCatalog.instance;
    expect(catalog.matchTypeIds('三钛合金'), contains(34));
    expect(catalog.matchTypeIds('护卫舰'), contains(587));
    expect(catalog.matchTypeIds('Tritanium'), contains(34));
    expect(catalog.matchTypeIds('不存在的物品名xyz'), isEmpty);
    expect(containsCjk('护卫舰'), isTrue);
    expect(containsCjk('Rifter'), isFalse);
  });
}
