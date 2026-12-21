import 'translations_en.dart';

/// Supported UI languages. English is rendered from a lookup table keyed by the
/// Chinese source string, so any missing entry falls back to Chinese.
enum AppLanguage { zh, en }

/// Global translation state. Widgets rebuild when the language provider
/// changes, and formatting helpers read [current] so plain functions such as
/// alert formatters return translated text too.
abstract final class L10n {
  static AppLanguage current = AppLanguage.zh;

  static String t(String zh) {
    if (current == AppLanguage.zh) return zh;
    return translationsEn[zh] ?? zh;
  }

  static String trf(String template, List<Object?> args) {
    final translated = current == AppLanguage.zh
        ? template
        : translationsEn[template] ?? template;
    if (args.isEmpty) return translated;
    return translated.replaceAllMapped(RegExp(r'\{(\d+)\}'), (match) {
      final index = int.tryParse(match.group(1)!) ?? -1;
      if (index < 0 || index >= args.length) return match.group(0)!;
      return '${args[index]}';
    });
  }
}

/// Translates a literal UI string.
String tr(String zh) => L10n.t(zh);

/// Translates a literal template containing `{0}`, `{1}`, ... placeholders and
/// substitutes the runtime arguments.
String trf(String template, List<Object?> args) => L10n.trf(template, args);
