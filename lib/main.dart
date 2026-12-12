import 'package:flutter/material.dart';
import 'ads_service.dart';
import 'app_strings.dart';
import 'app_theme.dart';
import 'local_store.dart';
import 'main_navigation_screen.dart';
import 'notification_service.dart';
import 'welcome_screen.dart';

final AppThemeController appThemeController = AppThemeController();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LocalStore.init();
  appThemeController.loadSaved();
  try {
    await NotificationService.init();
  } catch (_) {
    // Web gibi desteklenmeyen platformlarda bildirimler sessizce atlanır.
  }
  runApp(const BecomeApp());
  // Reklam onayı ve SDK başlatma: açılışı bekletmeden arka planda.
  AdsService.init();
}

typedef ZirvApp = BecomeApp;

class BecomeApp extends StatelessWidget {
  const BecomeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: appThemeController,
      builder: (context, _) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'ZİRV',
          theme: buildLightTheme(),
          darkTheme: buildDarkTheme(),
          themeMode: appThemeController.themeMode,
          home: LocalStore.hasStarted
              ? MainNavigationScreen(
                  initialLanguage: LocalStore.languageCode == 'en'
                      ? AppLanguage.en
                      : AppLanguage.tr,
                )
              : const WelcomeScreen(),
        );
      },
    );
  }
}