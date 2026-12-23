import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;

import '../l10n/l10n.dart';
import 'web_base.dart';

/// One bundled item type from the EVE Static Data Export.
class EveTypeInfo {
  const EveTypeInfo({
    required this.id,
    required this.enName,
    required this.zhName,
    required this.groupId,
    required this.categoryId,
    required this.thumbOffset,
    required this.thumbLength,
    required this.thumbKind,
    required this.descriptionEn,
    required this.descriptionZh,
  });

  final int id;
  final String enName;
  final String zhName;
  final int groupId;
  final int categoryId;
  final int thumbOffset;
  final int thumbLength;

  /// 0 none, 1 official icon, 2 ship/structure render, 3 blueprint image.
  final int thumbKind;
  final String descriptionEn;
  final String descriptionZh;

  bool get hasThumb => thumbKind != 0;
  bool get isRender => thumbKind == 2;
  bool get isBlueprint => thumbKind == 3;
}

/// Offline catalog of EVE item names, descriptions and thumbnails for the
/// browser build. The catalog is a static asset; thumbnails are read on demand
/// from `thumbs.bin` using HTTP range requests (Nginx serves byte ranges), so
/// the 37 MB blob is never downloaded as a whole.
class EveCatalog {
  EveCatalog._();

  static final EveCatalog instance = EveCatalog._();

  static const String catalogAsset = 'assets/eve_data/catalog.json.gz';
  static const String thumbsAsset = 'assets/eve_data/thumbs.bin';

  final Map<int, EveTypeInfo> _types = <int, EveTypeInfo>{};
  final Map<int, String> _groupsEn = <int, String>{};
  final Map<int, String> _groupsZh = <int, String>{};
  final Map<int, String> _categoriesEn = <int, String>{};
  final Map<int, String> _categoriesZh = <int, String>{};
  bool _loaded = false;
  Future<void>? _loadFuture;
  final LinkedHashMap<int, Uint8List> _thumbCache =
      LinkedHashMap<int, Uint8List>();
  Uint8List? _fullBlob;

  bool get loaded => _loaded;
  int get typeCount => _types.length;

  Future<void> load() => _loadFuture ??= _load();

  Future<void> _load() async {
    final data = await rootBundle.load(catalogAsset);
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    final decoded = jsonDecode(
      utf8.decode(GZipDecoder().decodeBytes(bytes)),
    ) as Map<String, dynamic>;
    for (final raw in (decoded['groups'] as Map<String, dynamic>).entries) {
      final value = raw.value as List<dynamic>;
      _groupsEn[int.parse(raw.key)] = value[0] as String;
      _groupsZh[int.parse(raw.key)] = value[1] as String;
    }
    for (final raw in (decoded['categories'] as Map<String, dynamic>).entries) {
      final value = raw.value as List<dynamic>;
      _categoriesEn[int.parse(raw.key)] = value[0] as String;
      _categoriesZh[int.parse(raw.key)] = value[1] as String;
    }
    for (final raw in (decoded['types'] as Map<String, dynamic>).entries) {
      final value = raw.value as List<dynamic>;
      final id = int.parse(raw.key);
      _types[id] = EveTypeInfo(
        id: id,
        enName: (value[0] as String?) ?? '',
        zhName: (value[1] as String?) ?? '',
        groupId: (value[2] as num).toInt(),
        categoryId: (value[3] as num).toInt(),
        thumbOffset: (value[4] as num).toInt(),
        thumbLength: (value[5] as num).toInt(),
        thumbKind: (value[6] as num).toInt(),
        descriptionEn: value.length > 7 ? (value[7] as String?) ?? '' : '',
        descriptionZh: value.length > 8 ? (value[8] as String?) ?? '' : '',
      );
    }
    _loaded = true;
  }

  EveTypeInfo? info(int id) => _types[id];

  bool get isChinese => L10n.current == AppLanguage.zh;

  String displayName(int id, {String? fallback, String? prefix}) {
    final entry = _types[id];
    final preferred = entry == null
        ? ''
        : (isChinese ? entry.zhName : entry.enName).trim();
    final secondary = entry == null
        ? ''
        : (isChinese ? entry.enName : entry.zhName).trim();
    final provided = fallback?.trim() ?? '';
    if (preferred.isNotEmpty) return preferred;
    if (provided.isNotEmpty) return provided;
    if (secondary.isNotEmpty) return secondary;
    return '${prefix ?? tr('类型')} #$id';
  }

  String? description(int id) {
    final entry = _types[id];
    if (entry == null) return null;
    final preferred = (isChinese ? entry.descriptionZh : entry.descriptionEn)
        .trim();
    final fallback = (isChinese ? entry.descriptionEn : entry.descriptionZh)
        .trim();
    if (preferred.isNotEmpty) return preferred;
    if (fallback.isNotEmpty) return fallback;
    return null;
  }

  String? groupName(int id) {
    final entry = _types[id];
    if (entry == null) return null;
    final name = isChinese
        ? (_groupsZh[entry.groupId] ?? '')
        : (_groupsEn[entry.groupId] ?? '');
    return name.isEmpty ? null : name;
  }

  String? categoryName(int id) {
    final entry = _types[id];
    if (entry == null) return null;
    final name = isChinese
        ? (_categoriesZh[entry.categoryId] ?? '')
        : (_categoriesEn[entry.categoryId] ?? '');
    return name.isEmpty ? null : name;
  }

  /// Reads one bundled WebP thumbnail by HTTP byte range. Nginx serves the
  /// asset with range support; if a server ignores Range and returns the full
  /// blob we keep it in memory and slice locally.
  Future<Uint8List?> thumbBytes(int id) async {
    if (!_loaded) {
      try {
        await load();
      } on Object {
        return null;
      }
    }
    final entry = _types[id];
    if (entry == null || !entry.hasThumb || entry.thumbLength <= 0) return null;
    final cached = _thumbCache.remove(id);
    if (cached != null) {
      _thumbCache[id] = cached;
      return cached;
    }
    try {
      final full = _fullBlob;
      if (full != null) {
        return _sliceAndCache(id, entry, full);
      }
      final uri = webAssetUri('assets/$thumbsAsset');
      final response = await http
          .get(
            uri,
            headers: {
              'Range':
                  'bytes=${entry.thumbOffset}-${entry.thumbOffset + entry.thumbLength - 1}',
            },
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 206) {
        final bytes = response.bodyBytes;
        if (bytes.length == entry.thumbLength) {
          _remember(id, bytes);
          return bytes;
        }
        return null;
      }
      if (response.statusCode == 200) {
        _fullBlob = response.bodyBytes;
        return _sliceAndCache(id, entry, _fullBlob!);
      }
      return null;
    } on Object {
      return null;
    }
  }

  Uint8List? _sliceAndCache(int id, EveTypeInfo entry, Uint8List blob) {
    final start = entry.thumbOffset;
    final end = start + entry.thumbLength;
    if (start < 0 || end > blob.length) return null;
    final bytes = Uint8List.sublistView(blob, start, end);
    _remember(id, bytes);
    return bytes;
  }

  void _remember(int id, Uint8List bytes) {
    _thumbCache[id] = bytes;
    while (_thumbCache.length > 240) {
      _thumbCache.remove(_thumbCache.keys.first);
    }
  }
}
