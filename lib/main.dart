import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:onesignal_flutter/onesignal_flutter.dart';
import 'package:provider/provider.dart';

import 'core/theme/app_theme.dart';
import 'core/theme/theme_provider.dart';
import 'services/storage_service.dart';
import 'services/localizer.dart';
import 'services/match_notification_service.dart';
import 'screens/splash/splash_screen.dart';
import 'screens/onboarding/welcome_view.dart';
import 'screens/onboarding/follow_teams_view.dart';
import 'screens/onboarding/follow_players_view.dart';
import 'screens/main_tab_view.dart';

typedef L = Localizer;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await dotenv.load(fileName: '.env');

  await SystemChrome.setPreferredOrientations(const [
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarBrightness: Brightness.dark,
      statusBarIconBrightness: Brightness.light,
    ),
  );

  await Firebase.initializeApp();

  await StorageService.instance.init();
  await MatchNotificationService.instance.init();
  Localizer.instance.loadFromStorage(StorageService.instance.selectedLanguage);

  OneSignal.Debug.setLogLevel(OSLogLevel.warn);
  OneSignal.initialize("7faa9d60-28b3-48c4-a971-3a9b6735f56b");

  runApp(const BetRepublicApp());
}

class BetRepublicApp extends StatelessWidget {
  const BetRepublicApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: StorageService.instance),
        ChangeNotifierProvider.value(value: Localizer.instance),
        ChangeNotifierProvider(
          create: (_) {
            final provider = ThemeProvider();
            provider.loadTheme(StorageService.instance.selectedTheme);
            return provider;
          },
        ),
      ],
      child: Consumer2<ThemeProvider, Localizer>(
        builder: (context, themeProvider, localizer, _) {
          return MaterialApp(
            title: 'Bet Republic',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.darkTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: ThemeMode.dark,
            locale: localizer.locale,
            supportedLocales: const [
              Locale('en'),
              Locale('de'),
              Locale('it'),
              Locale('es'),
            ],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: const AppRouter(),
          );
        },
      ),
    );
  }
}

class AppRouter extends StatefulWidget {
  const AppRouter({super.key});

  @override
  State<AppRouter> createState() => _AppRouterState();
}

class _AppRouterState extends State<AppRouter> with WidgetsBindingObserver {
  bool _showSplash = true;
  int _onboardingStep = 0; // 0 = welcome, 1 = teams, 2 = players

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    MatchNotificationService.instance.startPolling();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    MatchNotificationService.instance.stopPolling();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        MatchNotificationService.instance.startPolling();
        break;
      case AppLifecycleState.paused:
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
        MatchNotificationService.instance.stopPolling();
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final storage = context.watch<StorageService>();

    if (_showSplash) {
      return SplashScreen(
        onComplete: () {
          setState(() => _showSplash = false);
        },
      );
    }

    if (!storage.isOnboardingComplete) {
      switch (_onboardingStep) {
        case 0:
          return WelcomeView(
            onContinue: () => setState(() => _onboardingStep = 1),
          );
        case 1:
          return FollowTeamsView(
            onContinue: () => setState(() => _onboardingStep = 2),
            onBack: () => setState(() => _onboardingStep = 0),
          );
        case 2:
          return FollowPlayersView(
            onComplete: () {
              storage.completeOnboarding();
            },
            onBack: () => setState(() => _onboardingStep = 1),
          );
      }
    }

    return const MainTabView();
  }
}
