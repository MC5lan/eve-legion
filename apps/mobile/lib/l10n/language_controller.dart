import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/storage/secret_store.dart';
import 'l10n.dart';

final _languageStore = SecretStore();

/// Loads the saved UI language before the first frame.
Future<void> loadSavedLanguage() async {
  try {
    final code = (await _languageStore.read(SecretKeys.language))?.trim();
    if (code != null && code.isNotEmpty) {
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
      await _languageStore.write(SecretKeys.language, language.name);
    } catch (_) {
      // The in-memory switch still applies even if persistence fails.
    }
  }
}

Locale localeForLanguage(AppLanguage language) =>
    language == AppLanguage.en ? const Locale('en') : const Locale('zh', 'CN');
