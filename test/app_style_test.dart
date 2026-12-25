import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:room_rental/core/constants/app_style.dart';
import 'package:room_rental/core/l10n/app_language.dart';
import 'package:room_rental/core/models/models.dart';
import 'package:room_rental/core/providers/app_providers.dart';
import 'package:room_rental/features/auth/presentation/auth_screen.dart';
import 'package:room_rental/features/dashboard/presentation/youth_home.dart';
import 'package:room_rental/features/language/presentation/language_screen.dart';
import 'package:room_rental/features/style/presentation/style_options.dart';
import 'package:room_rental/features/style/presentation/style_screen.dart';
import 'package:room_rental/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SignedOutAuthNotifier extends AuthNotifier {
  _SignedOutAuthNotifier() : super() {
    state = const AsyncValue<Owner?>.data(null);
  }
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await loadSavedLanguage();
    await loadSavedStyle();
  });
  tearDown(() {
    currentLanguage = AppLanguage.english;
    currentStyle = AppStyle.elderly;
  });

  Widget signedOutApp(AppLanguage? language) => ProviderScope(
        overrides: [
          authProvider.overrideWith((ref) => _SignedOutAuthNotifier()),
          appLanguageProvider.overrideWith((ref) => AppLanguageNotifier(language)),
        ],
        child: const RoomRentalApp(),
      );

  testWidgets('a new phone asks for the style after the language', (tester) async {
    await tester.pumpWidget(signedOutApp(null));
    expect(find.byType(LanguageScreen), findsOneWidget);
    await tester.tap(find.byType(ElevatedButton));
    await tester.pumpAndSettle();

    expect(find.byType(StyleScreen), findsOneWidget);
    await tester.tap(find.text('Youth style'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(find.byType(AuthScreen), findsOneWidget);
    expect(currentStyle, AppStyle.youth);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(AppStyleNotifier.prefKey), 'youth');
  });

  testWidgets('continuing without choosing keeps the elderly style', (tester) async {
    await tester.pumpWidget(signedOutApp(AppLanguage.english));
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.byType(AuthScreen), findsOneWidget);
    expect(currentStyle, AppStyle.elderly);
  });

  test('the saved style is loaded when the app opens', () async {
    SharedPreferences.setMockInitialValues({AppStyleNotifier.prefKey: 'youth'});
    expect(await loadSavedStyle(), AppStyle.youth);
    expect(isYouthStyle, isTrue);
  });

  testWidgets('the style can be changed later', (tester) async {
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        home: Consumer(
          builder: (context, ref, _) => TextButton(
            onPressed: () => showStyleSheet(context, ref),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Youth style'));
    await tester.pumpAndSettle();
    expect(currentStyle, AppStyle.youth);
    expect(find.byType(StyleOptions), findsNothing);
  });

  for (final language in AppLanguage.values) {
    testWidgets('the youth home fits a small phone in ${language.englishName}', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      currentLanguage = language;
      currentStyle = AppStyle.youth;
      final tapped = <String>[];
      await tester.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            child: YouthHome(
              data: YouthHomeData(
                toReceive: '₹12,34,567',
                toReceiveDetail: '12',
                toReturn: '₹0',
                toReturnDetail: '0',
                guestsToPay: [
                  for (var i = 0; i < 6; i++)
                    (
                      name: 'Guest with a long name $i',
                      place: 'A property with a long name, Room $i',
                      amount: '₹1,20,000',
                      photo: null,
                      onTap: () => tapped.add('guest $i'),
                    ),
                ],
                guests: 12,
                properties: 3,
                occupiedBeds: 12,
                totalBeds: 20,
                month: 'December',
                cameIn: 2,
                left: 1,
              ),
              onToReceive: () => tapped.add('receive'),
              onToReturn: () => tapped.add('return'),
              onAddGuest: () => tapped.add('add'),
              onAddProperty: () {},
              onReport: () {},
              onGuests: () {},
              onProperties: () {},
            ),
          ),
        ),
      ));
      expect(tester.takeException(), isNull);
      expect(find.text('Guest with a long name 3'), findsOneWidget);
      expect(find.text('Guest with a long name 4'), findsNothing, reason: 'only the first four are listed');

      await tester.tap(find.byIcon(Icons.person_add_rounded));
      await tester.tap(find.byIcon(Icons.north_east_rounded));
      expect(tapped, ['add', 'return']);
    });
  }
}
