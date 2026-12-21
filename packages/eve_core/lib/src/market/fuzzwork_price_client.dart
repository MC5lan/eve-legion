import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// Independent market price source used for approximate asset valuation.
abstract interface class MarketPriceSource {
  Future<Map<int, MarketPrice>> fetchPrices(Iterable<int> typeIds);
}

class MarketPrice {
  const MarketPrice({
    required this.typeId,
    this.buyMax,
    this.sellMin,
    this.buyWeightedAverage,
    this.sellWeightedAverage,
  });

  final int typeId;
  final double? buyMax;
  final double? sellMin;
  final double? buyWeightedAverage;
  final double? sellWeightedAverage;
}

class MarketPriceException implements Exception {
  const MarketPriceException(this.message);

  final String message;

  @override
  String toString() => 'MarketPriceException: $message';
}

/// Fuzzwork aggregate prices for The Forge / Jita (region 10000002).
class FuzzworkPriceSource implements MarketPriceSource {
  FuzzworkPriceSource({
    http.Client? httpClient,
    Uri? baseUri,
    this.regionId = 10000002,
    this.userAgent = 'EveLegion/0.1',
    this.timeout = const Duration(seconds: 20),
    this.batchSize = 100,
  }) : _http = httpClient ?? http.Client(),
       baseUri =
           baseUri ?? Uri.parse('https://market.fuzzwork.co.uk/aggregates/');

  final http.Client _http;
  final Uri baseUri;
  final int regionId;
  final String userAgent;
  final Duration timeout;
  final int batchSize;

  @override
  Future<Map<int, MarketPrice>> fetchPrices(Iterable<int> typeIds) async {
    final ids = typeIds.where((id) => id > 0).toSet().toList()..sort();
    final result = <int, MarketPrice>{};
    for (var offset = 0; offset < ids.length; offset += batchSize) {
      final chunk = ids.sublist(
        offset,
        offset + batchSize > ids.length ? ids.length : offset + batchSize,
      );
      final uri = baseUri.replace(
        queryParameters: {'region': '$regionId', 'types': chunk.join(',')},
      );
      http.Response response;
      try {
        response = await _http
            .get(
              uri,
              headers: {'Accept': 'application/json', 'User-Agent': userAgent},
            )
            .timeout(timeout);
      } on Object catch (error) {
        throw MarketPriceException('价格源请求失败（${error.runtimeType}）');
      }
      if (response.statusCode != 200) {
        throw MarketPriceException('价格源返回 HTTP ${response.statusCode}');
      }
      final Object? decoded;
      try {
        decoded = jsonDecode(response.body);
      } on FormatException {
        throw const MarketPriceException('价格源返回无效 JSON');
      }
      if (decoded is! Map) {
        throw const MarketPriceException('价格源返回了意外的 JSON 结构');
      }
      for (final entry in decoded.entries) {
        final typeId = int.tryParse('${entry.key}');
        final value = entry.value;
        if (typeId == null || value is! Map) continue;
        final buy = value['buy'];
        final sell = value['sell'];
        result[typeId] = MarketPrice(
          typeId: typeId,
          buyMax: _number(buy is Map ? buy['max'] : null),
          sellMin: _number(sell is Map ? sell['min'] : null),
          buyWeightedAverage: _number(
            buy is Map ? buy['weightedAverage'] : null,
          ),
          sellWeightedAverage: _number(
            sell is Map ? sell['weightedAverage'] : null,
          ),
        );
      }
    }
    return result;
  }

  void close() => _http.close();
}

double? _number(Object? raw) {
  if (raw is num) return raw.toDouble();
  if (raw is String) return double.tryParse(raw);
  return null;
}
