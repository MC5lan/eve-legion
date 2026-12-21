import 'dart:io';

import 'package:eve_core/eve_core.dart';

/// Manual smoke test for the public Fuzzwork Jita aggregate price source.
Future<void> main() async {
  final source = FuzzworkPriceSource(userAgent: 'EveLegionSmoke/0.1');
  try {
    final prices = await source.fetchPrices([34, 35]);
    if (prices[34]?.sellMin == null || prices[35]?.buyMax == null) {
      throw StateError('Fuzzwork response did not include expected prices.');
    }
    stdout.writeln(
      'fuzzwork prices: Tritanium sell ${prices[34]!.sellMin}, '
      'Pyerite buy ${prices[35]!.buyMax}',
    );
  } finally {
    source.close();
  }
}
