import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/constants/app_style.dart';
import 'core/constants/colors.dart';
import 'core/constants/theme.dart';
import 'core/providers/app_providers.dart';
import 'core/services/supabase_service.dart';
import 'core/utils/phone_helper.dart';
import 'features/auth/presentation/auth_screen.dart';
import 'features/auth/presentation/update_phone_number_screen.dart';
import 'features/home_shell.dart';
import 'features/language/presentation/language_screen.dart';
import 'features/style/presentation/style_screen.dart';
import 'core/l10n/app_language.dart';

void main() async {
  final widgetsBinding = WidgetsFlutterBinding.ensureInitialized();
  FlutterNativeSplash.preserve(widgetsBinding: widgetsBinding);

  // Enable edge-to-edge mode with transparent system navigation bar
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness: Brightness.dark,
      systemNavigationBarContrastEnforced: false,
    ),
  );

  final savedLanguage = await loadSavedLanguage();
  final savedStyle = await loadSavedStyle();

  // Initialize SupabaseService.
  // The publishable key is public by design (it ships in every build); data access
  // is enforced by Row Level Security on the server, never by hiding this key.
  try {
    await SupabaseService.instance.initialize(
      url: 'https://dsminsgahrnwzskmwsvn.supabase.co',
      anonKey: 'sb_publishable_Jf1BIZCrl_l2zP0xcD0OGQ_wxYu06Z2',
    );
  } catch (e) {
    FlutterNativeSplash.remove();
    runApp(const _StartupErrorApp());
    return;
  }

  runApp(
    ProviderScope(
      overrides: [
        appLanguageProvider.overrideWith((ref) => AppLanguageNotifier(savedLanguage)),
        appStyleProvider.overrideWith((ref) => AppStyleNotifier(savedStyle)),
      ],
      child: const RoomRentalApp(),
    ),
  );
}

class _StartupErrorApp extends StatelessWidget {
  const _StartupErrorApp();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              tr('Bhai App could not start.\nPlease check your connection and reopen the app.'),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}

class RoomRentalApp extends ConsumerWidget {
  const RoomRentalApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(authProvider, (previous, next) {
      if (!next.isLoading) {
        FlutterNativeSplash.remove();
      }
    });

    final authState = ref.watch(authProvider);
    if (!authState.isLoading) {
      FlutterNativeSplash.remove();
    }
    final textScaleFactor = ref.watch(textScaleFactorProvider);
    final language = ref.watch(appLanguageProvider);
    final style = ref.watch(appStyleProvider);
    // A new key rebuilds every screen, so all of them switch language or style at once.
    final screenKey = ValueKey((language, currentStyle));
    // Asked on a new phone only. Owners already signed in choose in Settings.
    final signedOutScreen = language == null
        ? const LanguageScreen()
        : style == null
            ? const StyleScreen()
            : const AuthScreen();

    return MaterialApp(
      title: 'Bhai App',
      theme: getAppTheme(),
      locale: currentLanguage.locale,
      supportedLocales: [for (final l in AppLanguage.values) l.locale],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScaleFactor * styleTextScale),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
      debugShowCheckedModeBanner: false,
      home: authState.when(
        data: (owner) {
          if (owner != null) {
            if (PhoneHelper.isPlaceholderPhoneNumber(owner.mobileNo)) {
              return UpdatePhoneNumberScreen(key: screenKey);
            }
            return HomeShell(key: screenKey);
          }
          return signedOutScreen;
        },
        loading: () => Container(
          decoration: AppColors.backgroundGradient,
          child: const Scaffold(
            backgroundColor: Colors.transparent,
            body: Center(
              child: CircularProgressIndicator(color: AppColors.primaryPill),
            ),
          ),
        ),
        error: (err, stack) => signedOutScreen,
      ),
    );
  }
}
