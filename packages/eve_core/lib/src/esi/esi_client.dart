import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

/// ESI routes used by the host that can be swapped for a fake in tests.
abstract interface class EsiGateway {
  Future<EsiResponse> request(
    String method,
    String path, {
    Map<String, String>? query,
    String? accessToken,
    Map<String, String>? headers,
    Object? jsonBody,
  });

  Future<EveCharacterDetails> getCharacter(int characterId);

  Future<EveCorporationDetails> getCorporation(int corporationId);

  Future<EveCharacterRoles> getCharacterRoles(
    int characterId, {
    required String accessToken,
  });
}

/// Raw ESI response including cache and rate-limit headers.
class EsiResponse {
  const EsiResponse({
    required this.statusCode,
    required this.headers,
    required this.body,
  });

  final int statusCode;
  final Map<String, String> headers;
  final Object? body;

  bool get notModified => statusCode == 304;

  int? get pages {
    final raw = headers['x-pages'];
    return raw == null ? null : int.tryParse(raw);
  }

  String? get etag => headers['etag'];
  String? get expires => headers['expires'];
}

class EsiApiException implements Exception {
  const EsiApiException({
    required this.statusCode,
    required this.message,
    this.headers = const {},
  });

  final int statusCode;
  final String message;
  final Map<String, String> headers;

  int? get errorLimitRemain =>
      int.tryParse(headers['x-esi-error-limit-remain'] ?? '');
  int? get errorLimitReset =>
      int.tryParse(headers['x-esi-error-limit-reset'] ?? '');

  @override
  String toString() => 'EsiApiException($statusCode): $message';
}

/// Small, cache-aware-friendly ESI client for the endpoints EVE Legion uses.
///
/// This layer deliberately returns raw status/headers for the sync engine. It
/// has no background polling; callers decide how to persist ETags/Expires.
class EsiClient implements EsiGateway {
  EsiClient({
    http.Client? httpClient,
    Uri? baseUri,
    this.userAgent = 'EveLegion/0.1',
  }) : _http = httpClient ?? http.Client(),
       baseUri = baseUri ?? Uri.parse('https://esi.evetech.net/latest');

  final http.Client _http;
  final Uri baseUri;
  final String userAgent;

  Future<EsiResponse> request(
    String method,
    String path, {
    Map<String, String>? query,
    String? accessToken,
    Map<String, String>? headers,
    Object? jsonBody,
  }) async {
    final normalizedBase = baseUri.toString().replaceFirst(RegExp(r'/+$'), '');
    final normalizedPath = path.replaceFirst(RegExp(r'^/+'), '');
    final uri = Uri.parse('$normalizedBase/$normalizedPath')
        .replace(queryParameters: query);

    final request = http.Request(method, uri);
    request.headers['Accept'] = 'application/json';
    request.headers['User-Agent'] = userAgent;
    if (accessToken != null) {
      request.headers['Authorization'] = 'Bearer $accessToken';
    }
    if (headers != null) request.headers.addAll(headers);
    if (jsonBody != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(jsonBody);
    }

    final streamed = await _http
        .send(request)
        .timeout(const Duration(seconds: 30));
    final response = await http.Response.fromStream(streamed);
    final responseHeaders = <String, String>{
      for (final entry in response.headers.entries)
        entry.key.toLowerCase(): entry.value,
    };

    Object? body;
    if (response.body.isNotEmpty &&
        response.statusCode != 204 &&
        response.statusCode != 304) {
      final contentType = responseHeaders['content-type'] ?? '';
      if (contentType.contains('json')) {
        body = jsonDecode(response.body);
      } else {
        body = response.body;
      }
    }
    return EsiResponse(
      statusCode: response.statusCode,
      headers: responseHeaders,
      body: body,
    );
  }

  Future<Map<String, dynamic>> getJson(
    String path, {
    Map<String, String>? query,
    String? accessToken,
    Map<String, String>? headers,
  }) async {
    final response = await request(
      'GET',
      path,
      query: query,
      accessToken: accessToken,
      headers: headers,
    );
    if (response.statusCode != 200) {
      throw EsiApiException(
        statusCode: response.statusCode,
        message: 'ESI $path failed with HTTP ${response.statusCode}',
        headers: response.headers,
      );
    }
    final body = response.body;
    if (body is! Map<String, dynamic>) {
      throw EsiApiException(
        statusCode: response.statusCode,
        message: 'ESI $path returned an unexpected JSON shape',
        headers: response.headers,
      );
    }
    return body;
  }

  Future<EveCharacterDetails> getCharacter(int characterId) async {
    return EveCharacterDetails.fromJson(
      characterId,
      await getJson('/characters/$characterId/'),
    );
  }

  Future<EveCorporationDetails> getCorporation(int corporationId) async {
    return EveCorporationDetails.fromJson(
      corporationId,
      await getJson('/corporations/$corporationId/'),
    );
  }

  Future<EveCharacterRoles> getCharacterRoles(
    int characterId, {
    required String accessToken,
  }) async {
    return EveCharacterRoles.fromJson(
      await getJson(
        '/characters/$characterId/roles/',
        accessToken: accessToken,
      ),
    );
  }

  void close() => _http.close();
}
