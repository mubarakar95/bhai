import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/l10n/app_language.dart';
import 'web/data/web_api.dart';
import 'web/data/web_store.dart';
import 'web/web_app.dart';

/// The desktop web app for premium owners. See docs/web-app.md.
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final savedLanguage = await loadSavedLanguage();
  // The publishable key is public by design; Row Level Security protects the data.
  await Supabase.initialize(
    url: 'https://dsminsgahrnwzskmwsvn.supabase.co',
    anonKey: 'sb_publishable_Jf1BIZCrl_l2zP0xcD0OGQ_wxYu06Z2',
  );
  await loadWebFonts();
  runApp(webAppScope(SupabaseWebApi(Supabase.instance.client), savedLanguage));
}

Widget webAppScope(WebApi api, AppLanguage? language) => ProviderScope(
      overrides: [
        webStoreProvider.overrideWith((ref) => WebStore(api)),
        appLanguageProvider.overrideWith((ref) => AppLanguageNotifier(language)),
      ],
      child: const BhaiWebApp(),
    );
