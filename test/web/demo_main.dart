import 'package:flutter/material.dart';
import 'package:room_rental/core/l10n/app_language.dart';
import 'package:room_rental/main_web.dart';
import 'package:room_rental/web/web_app.dart';

import 'fake_web_api.dart';

/// The web app with made-up data and no server, for trying screens in a browser:
/// `flutter run -d chrome -t test/web/demo_main.dart`. Add `?lang=ml` for a
/// language, `?plan=free` for an account without a plan, `?out=1` for signed out.
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  WidgetsBinding.instance.ensureSemantics();
  final saved = await loadSavedLanguage();
  final q = Uri.base.queryParameters;
  final language = AppLanguage.fromCode(q['lang']) ?? saved;
  // ignore: invalid_use_of_visible_for_testing_member
  if (language != null) currentLanguage = language;
  await loadWebFonts();
  runApp(webAppScope(FakeWebApi(signedIn: q['out'] == null, plan: q['plan'] ?? 'plan_699'), language));
}
