import 'package:flutter/material.dart';

import 'core/config.dart';
import 'core/locale_controller.dart';
import 'core/theme/app_theme.dart';
import 'l10n/gen/app_localizations.dart';
import 'ui/vpn_page.dart';

/// 全局导航器。
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Restore the saved language before the first frame so no text flickers.
  try {
    await LocaleController.instance.load();
  } catch (e) {
    print('Locale load error: $e');
  }
  // Load the persisted backend base URL (if any).
  try {
    await AppConfig.instance.loadBaseUrl();
  } catch (e) {
    print('Config load error: $e');
  }
  runApp(const LifeStoryApp());
}

class LifeStoryApp extends StatelessWidget {
  const LifeStoryApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Locale>(
      valueListenable: LocaleController.instance.valueListenable,
      builder: (context, locale, child) => MaterialApp(
        title: 'VPN',
        navigatorKey: navigatorKey,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: LocaleController.supported,
        home: const VpnPage(),
      ),
      child: const VpnPage(),
    );
  }
}