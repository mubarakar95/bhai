import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../core/constants/colors.dart';
import '../core/constants/theme.dart';
import '../core/l10n/app_language.dart';
import '../core/providers/app_providers.dart' show textScaleFactorProvider;
import 'data/web_store.dart';
import 'screens/add_guest_page.dart';
import 'screens/blacklist_page.dart';
import 'screens/entry_pages.dart';
import 'screens/guest_page.dart';
import 'screens/guests_page.dart';
import 'screens/home_page.dart';
import 'screens/payments_page.dart';
import 'screens/properties_page.dart';
import 'screens/reports_page.dart';
import 'screens/settings_page.dart';
import 'widgets/shell.dart';

class BhaiWebApp extends ConsumerStatefulWidget {
  const BhaiWebApp({super.key});

  @override
  ConsumerState<BhaiWebApp> createState() => _BhaiWebAppState();
}

class _BhaiWebAppState extends ConsumerState<BhaiWebApp> {
  final _navigator = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    // Close open windows when the account is signed out or its plan ends.
    ref.listen(webStoreProvider.select((s) => s.phase), (before, now) {
      if (before == WebPhase.ready && now != WebPhase.ready) {
        _navigator.currentState?.popUntil((route) => route.isFirst);
      }
    });
    final scale = ref.watch(textScaleFactorProvider);
    ref.watch(appLanguageProvider);
    return MaterialApp(
      navigatorKey: _navigator,
      title: 'Bhai App',
      theme: _webTheme(),
      locale: currentLanguage.locale,
      supportedLocales: [for (final l in AppLanguage.values) l.locale],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      debugShowCheckedModeBanner: false,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
        child: child ?? const SizedBox.shrink(),
      ),
      onGenerateRoute: (settings) => PageRouteBuilder(
        settings: settings,
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (_, _, _) => _Gate(Uri.parse(settings.name ?? '/')),
      ),
    );
  }
}

/// Letters for each language, because a browser does not bring its own.
List<TextStyle> _scripts(FontWeight weight) => [
      GoogleFonts.notoSansMalayalam(fontWeight: weight),
      GoogleFonts.notoSansDevanagari(fontWeight: weight),
      GoogleFonts.notoSansTamil(fontWeight: weight),
    ];

/// Waits for the letters, so the first page never shows empty boxes. After a
/// few seconds the app opens anyway and the letters follow.
Future<void> loadWebFonts() async {
  try {
    await GoogleFonts.pendingFonts([
      for (final w in [FontWeight.w500, FontWeight.w700, FontWeight.w800]) GoogleFonts.nunito(fontWeight: w),
      for (final w in [FontWeight.w400, FontWeight.w700]) ..._scripts(w),
    ]).timeout(const Duration(seconds: 8));
  } catch (e) {
    debugPrint('Fonts are late: $e');
  }
}

ThemeData _webTheme() {
  final fallback = [
    for (final w in [FontWeight.w400, FontWeight.w700])
      for (final s in _scripts(w)) s.fontFamily!,
  ];
  final theme = getAppTheme();
  return theme.copyWith(
    textTheme: theme.textTheme.apply(fontFamilyFallback: fallback),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        side: const BorderSide(color: AppColors.inputBorder),
        minimumSize: const Size(48, 48),
        textStyle: GoogleFonts.nunito(fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
  );
}

/// Shows the page at [address] once a premium owner is signed in.
class _Gate extends ConsumerWidget {
  const _Gate(this.address);

  final Uri address;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final phase = ref.watch(webStoreProvider.select((s) => s.phase));
    final language = ref.watch(appLanguageProvider);
    // A new key rebuilds the page, so all of it switches language at once.
    return KeyedSubtree(
      key: ValueKey(language),
      child: switch (phase) {
        WebPhase.starting || WebPhase.loading => const LoadingPage(),
        WebPhase.signedOut => const SignInPage(),
        WebPhase.needsPremium => const NeedsPremiumPage(),
        WebPhase.failed => const LoadFailedPage(),
        WebPhase.ready => _page(),
      },
    );
  }

  Widget _page() {
    final parts = address.pathSegments;
    final id = parts.length > 1 ? parts[1] : null;
    return switch (parts.firstOrNull) {
      'guests' => WebShell(section: WebSection.guests, child: id == null ? const GuestsPage() : GuestPage(id)),
      'add-guest' => WebShell(
          section: WebSection.guests,
          child: AddGuestPage(roomId: address.queryParameters['room'])),
      'properties' => WebShell(
          section: WebSection.properties, child: id == null ? const PropertiesPage() : PropertyPage(id)),
      'payments' => const WebShell(section: WebSection.payments, child: PaymentsPage()),
      'blacklist' => const WebShell(section: WebSection.blacklist, child: BlacklistPage()),
      'reports' => const WebShell(section: WebSection.reports, child: ReportsPage()),
      'settings' => const WebShell(section: WebSection.settings, child: WebSettingsPage()),
      _ => const WebShell(section: WebSection.home, child: HomePage()),
    };
  }
}
