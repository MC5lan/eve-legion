import 'dart:convert';

import 'package:eve_core/eve_core.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

void main() {
  test('Fuzzwork source batches ids and parses Jita aggregates', () async {
    final requests = <Uri>[];
    final source = FuzzworkPriceSource(
      batchSize: 2,
      httpClient: MockClient((request) async {
        requests.add(request.url);
        final ids = request.url.queryParameters['types']!.split(',');
        return http.Response(
          jsonEncode({
            for (final id in ids)
              id: {
                'buy': {'max': '1.5', 'weightedAverage': '1.2'},
                'sell': {'min': '2.0', 'weightedAverage': '2.1'},
              },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );

    final prices = await source.fetchPrices([34, 35, 36, 35, 0]);
    expect(prices.keys, containsAll([34, 35, 36]));
    expect(prices, hasLength(3));
    expect(prices[34]!.buyMax, 1.5);
    expect(prices[34]!.sellMin, 2.0);
    expect(prices[34]!.buyWeightedAverage, 1.2);
    expect(prices[34]!.sellWeightedAverage, 2.1);
    expect(requests, hasLength(2));
    expect(requests.first.queryParameters['region'], '10000002');
    expect(requests.first.queryParameters['types'], '34,35');
    expect(requests.last.queryParameters['types'], '36');
    source.close();
  });

  test('Fuzzwork source surfaces HTTP errors', () async {
    final source = FuzzworkPriceSource(
      httpClient: MockClient(
        (_) async => http.Response('service unavailable', 503),
      ),
    );
    await expectLater(
      source.fetchPrices([34]),
      throwsA(isA<MarketPriceException>()),
    );
    source.close();
  });
}
