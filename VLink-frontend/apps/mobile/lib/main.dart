import 'dart:async';
import 'dart:ui' as ui;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vlink_core/vlink_core.dart';
import 'package:vlink_mobile/core/auth/session_controller.dart';
import 'package:vlink_mobile/core/router/app_router.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';

final localeProvider = NotifierProvider<LocaleNotifier, Locale>(
  LocaleNotifier.new,
);

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

class ThemeModeNotifier extends Notifier<ThemeMode> {
  static const _prefKey = 'vlink_theme_mode';

  @override
  ThemeMode build() {
    Future.microtask(_load);
    return ThemeMode.system;
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefKey);
      if (saved == 'light') state = ThemeMode.light;
      if (saved == 'dark') state = ThemeMode.dark;
      if (saved == 'system') state = ThemeMode.system;
    } catch (_) {}
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, mode.name);
    } catch (_) {}
  }

  void setDark(bool dark) =>
      unawaited(setThemeMode(dark ? ThemeMode.dark : ThemeMode.light));
}

class LocaleNotifier extends Notifier<Locale> {
  static const _prefKey = 'vlink_locale';

  @override
  Locale build() {
    Future.microtask(_load);
    final code = ui.PlatformDispatcher.instance.locale.languageCode;
    return switch (code) {
      'ta' => const Locale('ta'),
      'te' => const Locale('te'),
      _ => const Locale('en'),
    };
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefKey);
      if (saved == 'en' || saved == 'ta' || saved == 'te') {
        state = Locale(saved!);
      }
    } catch (_) {}
  }

  Future<void> setLocale(Locale locale) async {
    final code = switch (locale.languageCode) {
      'ta' => 'ta',
      'te' => 'te',
      _ => 'en',
    };
    state = Locale(code);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, code);
    } catch (_) {}
  }

  void toggle() {
    final next = switch (state.languageCode) {
      'en' => const Locale('ta'),
      'ta' => const Locale('te'),
      _ => const Locale('en'),
    };
    unawaited(setLocale(next));
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    if (EnvConfig.hasSentryDsn) {
      unawaited(
        Sentry.captureException(details.exception, stackTrace: details.stack),
      );
    }
  };
  ui.PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('Uncaught platform error: $error\n$stack');
    if (EnvConfig.hasSentryDsn) {
      unawaited(Sentry.captureException(error, stackTrace: stack));
    }
    return true;
  };
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarColor: StitchColors.surface,
      systemNavigationBarIconBrightness: Brightness.dark,
      systemNavigationBarDividerColor: StitchColors.outlineVariant,
    ),
  );

  if (EnvConfig.hasSupabaseConfig) {
    await Supabase.initialize(
      url: EnvConfig.supabaseUrl,
      publishableKey: EnvConfig.supabaseAnonKey,
    );
  }

  if (EnvConfig.hasMapboxToken) {
    MapboxOptions.setAccessToken(EnvConfig.mapboxPublicToken);
  }

  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
    await FirebaseMessaging.instance.getInitialMessage();
  } catch (_) {
    // Firebase plugin skipped when google-services resources are absent (e.g. dev).
  }

  if (EnvConfig.hasSentryDsn) {
    await SentryFlutter.init(
      (options) => options.dsn = EnvConfig.sentryDsn,
      appRunner: () => runApp(const ProviderScope(child: VLinkMobileApp())),
    );
  } else {
    runApp(const ProviderScope(child: VLinkMobileApp()));
  }
}

class VLinkMobileApp extends ConsumerStatefulWidget {
  const VLinkMobileApp({super.key});

  @override
  ConsumerState<VLinkMobileApp> createState() => _VLinkMobileAppState();
}

class _VLinkMobileAppState extends ConsumerState<VLinkMobileApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(ref.read(sessionControllerProvider.notifier).refresh());
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = ref.watch(localeProvider);
    final themeMode = ref.watch(themeModeProvider);
    final router = ref.watch(mobileRouterProvider);

    return MaterialApp.router(
      title: 'VLink',
      debugShowCheckedModeBanner: false,
      theme: VLinkStitchTheme.light(),
      darkTheme: VLinkStitchTheme.dark(),
      themeMode: themeMode,
      locale: locale,
      supportedLocales: VLinkLocalizations.supportedLocales,
      localizationsDelegates: VLinkLocalizations.localizationsDelegates,
      routerConfig: router,
    );
  }
}
