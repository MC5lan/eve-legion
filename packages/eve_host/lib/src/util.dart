import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

String randomToken({int bytes = 32, Random? random}) {
  final rng = random ?? Random.secure();
  return base64Url
      .encode(List<int>.generate(bytes, (_) => rng.nextInt(256)))
      .replaceAll('=', '');
}

int epochMillis(DateTime value) => value.toUtc().millisecondsSinceEpoch;

DateTime fromEpochMillis(int value) =>
    DateTime.fromMillisecondsSinceEpoch(value, isUtc: true);

String hashToken(String value) => sha256.convert(utf8.encode(value)).toString();
