import 'dart:convert';
import 'dart:io';

import 'type_names.g.dart';

/// Whether [text] contains CJK characters (used to decide when the bundled
/// localized catalog should contribute to a server-side search).
bool containsCjk(String text) {
  for (final rune in text.runes) {
    if ((rune >= 0x4E00 && rune <= 0x9FFF) ||
        (rune >= 0x3400 && rune <= 0x4DBF) ||
        (rune >= 0xF900 && rune <= 0xFAFF)) {
      return true;
    }
  }
  return false;
}

/// Bundled EVE type/group/category names in English and Chinese.
///
/// The data is generated from the SDE by
/// `tooling/eve_data/build_catalog.py` and shipped inside the package so the
/// host can search Chinese item names and resolve type names without network
/// access.
class LocalizedCatalog {
  LocalizedCatalog._(this._types, this._groups, this._categories);

  static LocalizedCatalog? _instance;

  static LocalizedCatalog get instance =>
      _instance ??= LocalizedCatalog._decode();

  /// type id -> [enName, zhName, groupId, categoryId]
  final Map<int, List<dynamic>> _types;
  final Map<int, List<dynamic>> _groups;
  final Map<int, List<dynamic>> _categories;

  static LocalizedCatalog _decode() {
    final bytes = base64Decode(localizedNamesGzipBase64.join());
    final decoded =
        jsonDecode(utf8.decode(gzip.decode(bytes))) as Map<String, dynamic>;
    Map<int, List<dynamic>> convert(Object? value) {
      final map = value as Map<String, dynamic>;
      return {
        for (final entry in map.entries)
          int.parse(entry.key): List<dynamic>.from(entry.value as List),
      };
    }

    return LocalizedCatalog._(
      convert(decoded['t']),
      convert(decoded['g']),
      convert(decoded['c']),
    );
  }

  String? englishName(int id) {
    final entry = _types[id];
    return entry == null ? null : entry[0] as String;
  }

  String? chineseName(int id) {
    final entry = _types[id];
    if (entry == null) return null;
    final name = entry[1] as String;
    return name.isEmpty ? null : name;
  }

  /// Resolves ids to their English names, omitting unknown ids.
  Map<int, String> englishNames(Iterable<int> ids) {
    final result = <int, String>{};
    for (final id in ids) {
      final name = englishName(id);
      if (name != null && name.isNotEmpty) result[id] = name;
    }
    return result;
  }

  /// Returns type ids matching a localized query. Every whitespace-separated
  /// token must match the type name, group name or category name in either
  /// English or Chinese. Results are capped to keep SQL parameters bounded.
  List<int> matchTypeIds(String query, {int maxIds = 20000}) {
    final tokens = query
        .trim()
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((token) => token.isNotEmpty)
        .toList();
    if (tokens.isEmpty) return const <int>[];
    Set<int>? result;
    for (final token in tokens) {
      final matchedGroups = <int>{
        for (final entry in _groups.entries)
          if ((entry.value[0] as String).toLowerCase().contains(token) ||
              (entry.value[1] as String).toLowerCase().contains(token))
            entry.key,
      };
      final matchedCategories = <int>{
        for (final entry in _categories.entries)
          if ((entry.value[0] as String).toLowerCase().contains(token) ||
              (entry.value[1] as String).toLowerCase().contains(token))
            entry.key,
      };
      final matched = <int>{};
      for (final entry in _types.entries) {
        final value = entry.value;
        final en = (value[0] as String).toLowerCase();
        final zh = (value[1] as String).toLowerCase();
        final groupId = value[2] as int;
        final categoryId = value[3] as int;
        if (en.contains(token) ||
            (zh.isNotEmpty && zh.contains(token)) ||
            matchedGroups.contains(groupId) ||
            matchedCategories.contains(categoryId)) {
          matched.add(entry.key);
          if (matched.length > maxIds) break;
        }
      }
      result = result == null ? matched : result.intersection(matched);
      if (result.isEmpty) return const <int>[];
    }
    return result!.take(maxIds).toList()..sort();
  }

  /// Maps an exact group or category name (English or Chinese, case
  /// insensitive) to all member type ids. Used so English queries such as
  /// "Frigate" or "Mineral" work as well as Chinese group/category names,
  /// without expanding broad substring queries into thousands of ids.
  List<int> matchGroupCategoryIds(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const <int>[];
    final groupIds = <int>{
      for (final entry in _groups.entries)
        if ((entry.value[0] as String).toLowerCase() == q ||
            (entry.value[1] as String).toLowerCase() == q)
          entry.key,
    };
    final categoryIds = <int>{
      for (final entry in _categories.entries)
        if ((entry.value[0] as String).toLowerCase() == q ||
            (entry.value[1] as String).toLowerCase() == q)
          entry.key,
    };
    if (groupIds.isEmpty && categoryIds.isEmpty) return const <int>[];
    return [
      for (final entry in _types.entries)
        if (groupIds.contains(entry.value[2] as int) ||
            categoryIds.contains(entry.value[3] as int))
          entry.key,
    ]..sort();
  }
}
