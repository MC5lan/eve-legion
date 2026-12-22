import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalMaterialLocalizations, GlobalCupertinoLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/navigation/app_navigator.dart';
import 'core/theme/app_theme.dart';
import 'l10n/l10n.dart';
import 'l10n/language_controller.dart';
import 'ui/screens/root_gate.dart';

class EveLegionApp extends ConsumerWidget {
  const EveLegionApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final language = ref.watch(appLanguageProvider);
    L10n.current = language;
    return MaterialApp(
      title: tr('EVE 军团管理系统'),
      navigatorKey: appNavigatorKey,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      themeMode: ThemeMode.light,
      locale: localeForLanguage(language),
      supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      home: KeyedSubtree(key: ValueKey(language.name), child: const RootGate()),
    );
  }
}
