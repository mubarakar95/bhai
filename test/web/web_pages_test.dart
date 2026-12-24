import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:room_rental/core/l10n/app_language.dart';
import 'package:room_rental/main_web.dart';
import 'package:room_rental/web/screens/entry_pages.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_web_api.dart';

Future<void> open(WidgetTester tester, FakeWebApi api,
    {String path = '/', AppLanguage language = AppLanguage.english, Size size = const Size(1440, 900), double scale = 1}) async {
  SharedPreferences.setMockInitialValues({'app_text_scale_factor': scale});
  await loadSavedLanguage();
  currentLanguage = language;
  addTearDown(() => currentLanguage = AppLanguage.english);
  tester.platformDispatcher.defaultRouteNameTestValue = path;
  addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(webAppScope(api, language));
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Removes the app, which stops its refresh timer.
Future<void> close(WidgetTester tester) => tester.pumpWidget(const SizedBox());

void main() {
  const paths = [
    '/', '/guests', '/guests/s0', '/guests/s5', '/guests/gone', '/add-guest', '/properties',
    '/properties/p1', '/payments', '/blacklist', '/reports', '/settings',
  ];
  for (final path in paths) {
    testWidgets('$path fits, also with the largest text, long words and a small window', (tester) async {
      await open(tester, FakeWebApi(), path: path);
      expect(tester.takeException(), isNull);
      expect(find.byType(SignInPage), findsNothing);
      await close(tester);
      for (final language in [AppLanguage.malayalam, AppLanguage.tamil]) {
        await open(tester, FakeWebApi(), path: path, language: language, size: const Size(1024, 700), scale: 1.3);
        expect(tester.takeException(), isNull, reason: language.englishName);
        await close(tester);
      }
    });
  }

  testWidgets('an account without a plan sees no records', (tester) async {
    await open(tester, FakeWebApi(plan: 'free'), path: '/guests/s0');
    expect(find.byType(NeedsPremiumPage), findsOneWidget);
    expect(find.text('Suresh Das'), findsNothing);
    await close(tester);
  });

  testWidgets('signing in opens the page that was asked for', (tester) async {
    await open(tester, FakeWebApi(signedIn: false), path: '/guests/s0');
    expect(find.text('Suresh Das'), findsNothing);
    await tester.enterText(find.byType(TextFormField).at(0), 'rajan@example.com');
    await tester.enterText(find.byType(TextFormField).at(1), 'secret');
    await tester.tap(find.text('Sign In'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Suresh Das'), findsWidgets);
    await close(tester);
  });

  testWidgets("another owner's reported guest is warned about when their Aadhaar is entered", (tester) async {
    await open(tester, FakeWebApi(), path: '/add-guest');
    await tester.enterText(find.byType(TextFormField), '999988887777');
    await tester.tap(find.text('Next'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Reason: Left without paying two months of rent'), findsOneWidget);
    await tester.tap(find.text('Stop'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Step 1 of 4'), findsOneWidget);
    await close(tester);
  });
}
