import 'package:flutter/material.dart';

import 'core/auth/auth_store.dart';
import 'core/auth/session_guard.dart';
import 'core/config.dart';
import 'core/locale_controller.dart';
import 'core/theme/app_theme.dart';
import 'l10n/gen/app_localizations.dart';
import 'ui/login_page.dart';
import 'ui/root_page.dart';

/// 全局导航器：SessionGuard 收到会话失效错误时，用它清空登录态并强制跳回登录页。
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Restore the saved language before the first frame so no text flickers.
  await LocaleController.instance.load();
  // Load the persisted backend base URL (if any).
  await AppConfig.instance.loadBaseUrl();
  SessionGuard.instance.attach(
    navigatorKey: navigatorKey,
    loginPageBuilder: (context) => const LoginPage(),
  );
  runApp(const LifeStoryApp());
}

class LifeStoryApp extends StatelessWidget {
  const LifeStoryApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Locale>(
      valueListenable: LocaleController.instance.valueListenable,
      builder: (context, locale, child) => MaterialApp(
        title: 'Life Story',
        navigatorKey: navigatorKey,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: LocaleController.supported,
        home: child,
      ),
      child: const BootPage(),
    );
  }
}

/// 启动页：读取本地 Token，已登录进主页，否则进登录页。
class BootPage extends StatefulWidget {
  const BootPage({super.key});

  @override
  State<BootPage> createState() => _BootPageState();
}

class _BootPageState extends State<BootPage> {
  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    await AuthStore.instance.load();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute(
      builder: (_) =>
          AuthStore.instance.isLoggedIn ? const RootPage() : const LoginPage(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}