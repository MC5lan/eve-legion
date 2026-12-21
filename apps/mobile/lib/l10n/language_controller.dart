import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'l10n.dart';

Future<File> _languageFile() async {
  final support = await getApplicationSupportDirectory();
  return File(p.join(support.path, 'eve_legion', 'language.txt'));
}

/// Loads the saved UI language before the first frame.
Future<void> loadSavedLanguage() async {
  try {
    final file = await _languageFile();
    if (await file.exists()) {
      final code = (await file.readAsString()).trim();
      L10n.current = code == 'en' ? AppLanguage.en : AppLanguage.zh;
    }
  } catch (_) {
    // Keep the default language when the preference cannot be read.
  }
}

final appLanguageProvider = NotifierProvider<AppLanguageNotifier, AppLanguage>(
  AppLanguageNotifier.new,
);

class AppLanguageNotifier extends Notifier<AppLanguage> {
  @override
  AppLanguage build() => L10n.current;

  Future<void> setLanguage(AppLanguage language) async {
    if (state == language) return;
    L10n.current = language;
    state = language;
    try {
      final file = await _languageFile();
      await file.parent.create(recursive: true);
      await file.writeAsString(language.name, flush: true);
    } catch (_) {
      // The in-memory switch still applies even if persistence fails.
    }
  }
}

Locale localeForLanguage(AppLanguage language) =>
    language == AppLanguage.en ? const Locale('en') : const Locale('zh', 'CN');
