import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../l10n/l10n.dart';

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

/// Offline catalog of EVE item names (Chinese + English), descriptions and
/// bundled thumbnails.
///
/// `assets/eve_data/catalog.json.gz` and `assets/eve_data/thumbs.bin` are
/// generated from the SDE by `tooling/eve_data/build_catalog.py`. On first run
/// the thumbnail blob is copied to the app support directory; individual
/// images are read by offset so 20k files never need to be extracted.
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
  int _thumbBytesTotal = 0;
  bool _loaded = false;
  Future<void>? _loadFuture;
  Future<File?>? _thumbsFuture;

  bool get loaded => _loaded;
  int get typeCount => _types.length;

  Future<void> load() => _loadFuture ??= _load();

  Future<void> _load() async {
    final data = await rootBundle.load(catalogAsset);
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    final decoded =
        jsonDecode(utf8.decode(gzip.decode(bytes))) as Map<String, dynamic>;
    _thumbBytesTotal = (decoded['thumbBytes'] as num?)?.toInt() ?? 0;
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

  /// Localized item name, falling back to the host-provided name or an id
  /// label when the type is unknown or untranslated.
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

  Future<File?> _prepareThumbs() async {
    if (_thumbBytesTotal <= 0) return null;
    final support = await getApplicationSupportDirectory();
    final folder = Directory(p.join(support.path, 'eve_legion', 'eve_data'));
    final file = File(p.join(folder.path, 'thumbs.bin'));
    if (await file.exists() && await file.length() == _thumbBytesTotal) {
      return file;
    }
    await folder.create(recursive: true);
    final data = await rootBundle.load(thumbsAsset);
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    final tmp = File('${file.path}.tmp');
    final sink = tmp.openWrite();
    try {
      const chunk = 1024 * 1024;
      for (var offset = 0; offset < bytes.length; offset += chunk) {
        final end = offset + chunk < bytes.length
            ? offset + chunk
            : bytes.length;
        sink.add(Uint8List.sublistView(bytes, offset, end));
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
    await tmp.rename(file.path);
    return file;
  }

  /// Reads one bundled WebP thumbnail by byte range. Returns null when the
  /// type has no bundled image or the local copy is unavailable.
  Future<Uint8List?> thumbBytes(int id) async {
    if (!_loaded) {
      try {
        await load();
      } catch (_) {
        return null;
      }
    }
    final entry = _types[id];
    if (entry == null || !entry.hasThumb || entry.thumbLength <= 0) return null;
    File? file;
    try {
      file = await (_thumbsFuture ??= _prepareThumbs());
    } on Object {
      _thumbsFuture = null;
      return null;
    }
    if (file == null) return null;
    RandomAccessFile? raf;
    try {
      raf = await file.open(mode: FileMode.read);
      await raf.setPosition(entry.thumbOffset);
      final bytes = await raf.read(entry.thumbLength);
      return bytes.length == entry.thumbLength ? bytes : null;
    } on Object {
      return null;
    } finally {
      await raf?.close();
    }
  }
}
