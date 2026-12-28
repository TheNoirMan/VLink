import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vlink_core/stitch_theme.dart';
import 'package:vlink_core/vlink_core.dart';

import 'admin_audit.dart';
import 'admin_dashboard.dart';
import 'admin_finance.dart';
import 'admin_forgot_password.dart';
import 'admin_login.dart';
import 'admin_records.dart';
import 'admin_services.dart';
import 'admin_settings.dart';
import 'admin_support.dart';

final adminThemeModeProvider =
    NotifierProvider<AdminThemeModeNotifier, ThemeMode>(
      AdminThemeModeNotifier.new,
    );

class AdminThemeModeNotifier extends Notifier<ThemeMode> {
  static const _prefKey = 'vlink_admin_theme_mode';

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
}

final adminLocaleProvider = NotifierProvider<AdminLocaleNotifier, Locale>(
  AdminLocaleNotifier.new,
);

class AdminLocaleNotifier extends Notifier<Locale> {
  static const _prefKey = 'vlink_admin_locale';

  @override
  Locale build() {
    Future.microtask(_load);
    return const Locale('en');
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
}

final adminRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/login',
    redirect: (_, state) {
      final signedIn = Supabase.instance.client.auth.currentSession != null;
      final loc = state.matchedLocation;
      if (!signedIn && loc != '/login' && loc != '/forgot-password') {
        return '/login';
      }
      if (signedIn && loc == '/login') return '/';
      return null;
    },
    routes: [
      GoRoute(path: '/login', builder: (_, _) => const AdminLogin()),
      GoRoute(
        path: '/forgot-password',
        builder: (_, _) => const AdminForgotPassword(),
      ),
      GoRoute(path: '/', builder: (_, _) => const AdminDashboard()),
      GoRoute(
        path: '/mechanics',
        builder: (_, _) => const AdminRecords(initialSection: AdminRecordSection.mechanics),
      ),
      GoRoute(
        path: '/requests',
        builder: (_, _) => const AdminRecords(initialSection: AdminRecordSection.requests),
      ),
      GoRoute(
        path: '/customers',
        builder: (_, _) => const AdminRecords(initialSection: AdminRecordSection.customers),
      ),
      GoRoute(
        path: '/reviews',
        builder: (_, _) => const AdminRecords(initialSection: AdminRecordSection.reviews),
      ),
      GoRoute(path: '/records', builder: (_, _) => const AdminRecords()),
      GoRoute(path: '/finance', builder: (_, _) => const AdminFinance()),
      GoRoute(
        path: '/mismatch',
        builder: (_, _) => const AdminFinance(initialMismatchOnly: true),
      ),
      GoRoute(path: '/audit', builder: (_, _) => const AdminAudit()),
      GoRoute(path: '/services', builder: (_, _) => const AdminServices()),
      GoRoute(path: '/settings', builder: (_, _) => const AdminSettings()),
      GoRoute(path: '/support', builder: (_, _) => const AdminSupport()),
    ],
  );
});

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (EnvConfig.hasSupabaseConfig) {
    await Supabase.initialize(
      url: EnvConfig.supabaseUrl,
      publishableKey: EnvConfig.supabaseAnonKey,
    );
  }

  if (EnvConfig.hasSentryDsn) {
    await SentryFlutter.init(
      (options) => options.dsn = EnvConfig.sentryDsn,
      appRunner: () => runApp(const ProviderScope(child: VLinkAdminApp())),
    );
  } else {
    runApp(const ProviderScope(child: VLinkAdminApp()));
  }
}

class VLinkAdminApp extends ConsumerWidget {
  const VLinkAdminApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(adminRouterProvider);
    final themeMode = ref.watch(adminThemeModeProvider);
    final locale = ref.watch(adminLocaleProvider);

    return MaterialApp.router(
      title: 'VLink Admin',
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
