import 'dart:convert';

import 'package:eve_core/eve_core.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

void main() {
  test('public character and corporation lookups parse correctly', () async {
    final client = EsiClient(
      baseUri: Uri.parse('https://example.test/latest'),
      httpClient: MockClient((request) async {
        expect(request.headers['user-agent'], 'EveLegion/0.1');
        if (request.url.path == '/latest/characters/42/') {
          return http.Response(
            jsonEncode({
              'name': 'Pilot One',
              'corporation_id': 7,
              'alliance_id': 9,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/latest/corporations/7/') {
          return http.Response(
            jsonEncode({
              'name': 'Example Corp',
              'ticker': 'EXAMPLE',
              'ceo_id': 42,
              'member_count': 12,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      }),
    );

    final character = await client.getCharacter(42);
    expect(character.name, 'Pilot One');
    expect(character.corporationId, 7);
    expect(character.allianceId, 9);

    final corporation = await client.getCorporation(7);
    expect(corporation.name, 'Example Corp');
    expect(corporation.ceoId, 42);
    expect(corporation.memberCount, 12);
    client.close();
  });

  test(
    'role lookup sends the bearer token and unions location roles',
    () async {
      final client = EsiClient(
        baseUri: Uri.parse('https://example.test/latest'),
        httpClient: MockClient((request) async {
          expect(request.url.path, '/latest/characters/42/roles/');
          expect(request.headers['authorization'], 'Bearer evetoken');
          return http.Response(
            jsonEncode({
              'roles': ['Director'],
              'roles_at_base': ['Accountant'],
              'roles_at_hq': <String>[],
              'roles_at_other': ['Station_Manager'],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      final roles = await client.getCharacterRoles(42, accessToken: 'evetoken');
      expect(roles.roles, {'Director'});
      expect(roles.allRoles, {'Director', 'Accountant', 'Station_Manager'});
      client.close();
    },
  );

  test('ESI HTTP errors expose error-limit headers', () async {
    final client = EsiClient(
      baseUri: Uri.parse('https://example.test/latest'),
      httpClient: MockClient(
        (_) async => http.Response(
          '{}',
          420,
          headers: {
            'x-esi-error-limit-remain': '0',
            'x-esi-error-limit-reset': '60',
          },
        ),
      ),
    );
    await expectLater(
      client.getCharacter(42),
      throwsA(
        isA<EsiApiException>()
            .having((e) => e.statusCode, 'statusCode', 420)
            .having((e) => e.errorLimitRemain, 'remaining', 0),
      ),
    );
    client.close();
  });

  test('raw request returns 304 and page headers without an error', () async {
    final client = EsiClient(
      baseUri: Uri.parse('https://example.test/latest'),
      httpClient: MockClient((request) async {
        expect(request.headers['if-none-match'], '"etag-1"');
        return http.Response(
          '',
          304,
          headers: {
            'etag': '"etag-1"',
            'x-pages': '3',
            'expires': 'Tue, 01 Jan 2030 00:00:00 GMT',
          },
        );
      }),
    );
    final response = await client.request(
      'GET',
      '/corporations/7/assets/',
      headers: {'if-none-match': '"etag-1"'},
    );
    expect(response.notModified, isTrue);
    expect(response.pages, 3);
    expect(response.etag, '"etag-1"');
    client.close();
  });
}
