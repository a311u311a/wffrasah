import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config/supabase_config.dart';
import 'localization/app_localizations.dart';
import 'providers/favorites_provider.dart';
import 'providers/locale_provider.dart';
import 'providers/notification_provider.dart';
import 'providers/theme_provider.dart';
import 'providers/user_provider.dart';
import 'screens/change_password_screen.dart';
import 'screens/splash_screen.dart';
import 'services/notification_service.dart';
import 'widgets/bottom_navigation_bar.dart';
import 'web_app.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    if (kIsWeb) {
      usePathUrlStrategy();
    }

    const envSupabaseUrl = String.fromEnvironment('SUPABASE_URL');
    const envSupabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

    final String supabaseUrl =
        envSupabaseUrl.isNotEmpty ? envSupabaseUrl : SupabaseConfig.url;
    final String supabasePublishableKey = envSupabaseAnonKey.isNotEmpty
        ? envSupabaseAnonKey
        : SupabaseConfig.publishableKey;

    if (supabaseUrl.isEmpty || supabasePublishableKey.isEmpty) {
      throw Exception(
        'Missing SUPABASE_URL or SUPABASE_ANON_KEY. '
        'Set them in Vercel Project Settings -> Environment Variables.',
      );
    }

    await Supabase.initialize(
      url: supabaseUrl,
      publishableKey: supabasePublishableKey,
    );

    runApp(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => FavoriteProvider()),
          ChangeNotifierProvider(create: (_) => LocaleProvider()),
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider(create: (_) => UserProvider()),
          ChangeNotifierProvider(create: (_) => NotificationProvider()),
        ],
        child: const MyApp(),
      ),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(NotificationService.initFirebase());
    });
  } catch (e, st) {
    debugPrint('App bootstrap failed: $e\n$st');
    runApp(BootstrapErrorApp(message: e.toString()));
  }
}

class BootstrapErrorApp extends StatelessWidget {
  const BootstrapErrorApp({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              message,
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  bool _handledSignedInRedirect = false;

  @override
  void initState() {
    super.initState();

    Supabase.instance.client.auth.onAuthStateChange.listen((data) {
      final AuthChangeEvent event = data.event;

      if (event == AuthChangeEvent.passwordRecovery) {
        navigatorKey.currentState?.pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const ChangePasswordScreen()),
          (route) => false,
        );
        return;
      }

      if (!kIsWeb &&
          data.session != null &&
          (event == AuthChangeEvent.signedIn ||
              event == AuthChangeEvent.initialSession)) {
        unawaited(NotificationService.initFirebase().then(
          (_) => NotificationService.registerCurrentDeviceToken(),
        ));
      }

      if (!kIsWeb &&
          data.session != null &&
          (event == AuthChangeEvent.signedIn ||
              event == AuthChangeEvent.initialSession) &&
          !_handledSignedInRedirect) {
        _handledSignedInRedirect = true;
        navigatorKey.currentState?.pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const BottomNavBar()),
          (route) => false,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) {
      return const WebApp();
    }

    final localeProvider = Provider.of<LocaleProvider>(context);
    final themeProvider = Provider.of<ThemeProvider>(context);

    return MaterialApp(
      navigatorKey: navigatorKey,
      title: localeProvider.locale.languageCode == 'ar'
          ? 'وفرها صح'
          : 'Wffrha Sah',
      debugShowCheckedModeBanner: false,
      theme: themeProvider.getTheme,
      locale: localeProvider.locale,
      supportedLocales: const [Locale('en'), Locale('ar')],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const SplashScreen(),
    );
  }
}
