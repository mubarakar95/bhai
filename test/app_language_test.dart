import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:room_rental/core/constants/app_style.dart';
import 'package:room_rental/core/l10n/app_language.dart';
import 'package:room_rental/core/l10n/whatsapp_payment_texts.dart';
import 'package:room_rental/core/models/models.dart';
import 'package:room_rental/core/providers/app_providers.dart';
import 'package:room_rental/features/auth/presentation/auth_screen.dart';
import 'package:room_rental/features/language/presentation/language_options.dart';
import 'package:room_rental/features/language/presentation/language_screen.dart';
import 'package:room_rental/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SignedOutAuthNotifier extends AuthNotifier {
  _SignedOutAuthNotifier() : super() {
    state = const AsyncValue<Owner?>.data(null);
  }
}

Set<String> _placeholders(String text) =>
    RegExp(r'\{\d+\}').allMatches(text).map((m) => m[0]!).toSet();

/// Every text passed straight to tr() or trIn() in the app's code.
Set<String> _textsInCode() {
  const literal = r"""(?:'(?:[^'\\]|\\.)*'|"(?:[^"\\]|\\.)*")""";
  final call = RegExp('\\b(?:tr\\(|trIn\\([\\w.]+,)\\s*($literal(?:\\s*$literal)*)');
  final texts = <String>{};
  for (final file in Directory('lib').listSync(recursive: true).whereType<File>()) {
    if (!file.path.endsWith('.dart') || file.path.contains('/l10n/')) continue;
    for (final match in call.allMatches(file.readAsStringSync())) {
      // Long texts are written as several pieces, which Dart joins.
      final pieces = RegExp(literal).allMatches(match[1]!).map((m) => m[0]!);
      texts.add(pieces
          .map((p) => p.substring(1, p.length - 1))
          .join()
          .replaceAll(r'\n', '\n')
          .replaceAllMapped(RegExp(r'\\(.)'), (m) => m[1]!));
    }
  }
  return texts;
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await loadSavedLanguage();
  });
  tearDown(() => currentLanguage = AppLanguage.english);

  test('every text in the app is translated into every language', () {
    final texts = _textsInCode();
    expect(texts.length, greaterThan(500));
    for (final MapEntry(key: language, value: map) in translations.entries) {
      final all = {...map, ...whatsAppPaymentTexts[language]!};
      expect(texts.where((t) => !all.containsKey(t)), isEmpty, reason: language.englishName);
    }
  });

  test('translations keep the same changing parts as the English text', () {
    for (final MapEntry(key: language, value: map) in translations.entries) {
      final all = {...map, ...whatsAppPaymentTexts[language]!};
      for (final MapEntry(key: english, value: translated) in all.entries) {
        expect(translated.trim(), isNotEmpty, reason: '${language.englishName}: $english');
        expect(_placeholders(translated), _placeholders(english),
            reason: '${language.englishName}: $english');
      }
    }
  });

  test('tr fills in values and falls back to English', () {
    currentLanguage = AppLanguage.hindi;
    expect(tr('{0} guests', [3]), '3 किरायेदार');
    expect(tr('No translation for {0}', ['this']), 'No translation for this');
    expect(trDate('MMMM', DateTime(2026, 12, 23)), 'दिसंबर');
  });

  test('the saved language is loaded when the app opens', () async {
    SharedPreferences.setMockInitialValues({AppLanguageNotifier.prefKey: 'ta'});
    expect(await loadSavedLanguage(), AppLanguage.tamil);
    expect(currentLanguage, AppLanguage.tamil);
  });

  Widget signedOutApp(AppLanguage? saved) => ProviderScope(
        overrides: [
          authProvider.overrideWith((ref) => _SignedOutAuthNotifier()),
          appLanguageProvider.overrideWith((ref) => AppLanguageNotifier(saved)),
          appStyleProvider.overrideWith((ref) => AppStyleNotifier(AppStyle.elderly)),
        ],
        child: const RoomRentalApp(),
      );

  testWidgets('a new phone asks for the language, then opens sign in in it', (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(signedOutApp(null));
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(LanguageScreen), findsOneWidget);
    await tester.tap(find.text('മലയാളം'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text(trIn(AppLanguage.malayalam, 'Choose your language')), findsOneWidget);

    await tester.tap(find.text(trIn(AppLanguage.malayalam, 'Continue')));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(LanguageScreen), findsNothing);
    expect(find.byType(AuthScreen), findsOneWidget);
    expect(currentLanguage, AppLanguage.malayalam);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(AppLanguageNotifier.prefKey), 'ml');
  });

  testWidgets('a phone with a saved language goes straight to sign in', (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    currentLanguage = AppLanguage.tamil;
    await tester.pumpWidget(signedOutApp(AppLanguage.tamil));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(LanguageScreen), findsNothing);
    expect(find.byType(AuthScreen), findsOneWidget);
  });

  testWidgets('the settings language sheet switches the language', (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: Consumer(builder: (context, ref, _) {
            ref.watch(appLanguageProvider);
            return TextButton(
              onPressed: () => showLanguageSheet(context, ref),
              child: Text('open ${tr('Settings')}'),
            );
          }),
        ),
      ),
    ));
    await tester.tap(find.text('open Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('हिन्दी'));
    await tester.pumpAndSettle();
    expect(find.text('open ${trIn(AppLanguage.hindi, 'Settings')}'), findsOneWidget);
    expect(find.text('தமிழ்'), findsNothing);
  });
}
