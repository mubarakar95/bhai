import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:room_rental/core/l10n/app_language.dart';
import 'package:room_rental/core/models/models.dart';
import 'package:room_rental/core/models/subscription_plan.dart';
import 'package:room_rental/core/providers/app_providers.dart';
import 'package:room_rental/core/services/app_update_service.dart';
import 'package:room_rental/core/services/supabase_service.dart';
import 'package:room_rental/core/widgets/free_plan_reminder.dart';
import 'package:room_rental/core/widgets/online_storage_bar.dart';
import 'package:room_rental/features/plans/presentation/premium_plans_screen.dart';
import 'package:room_rental/features/settings/presentation/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockDb extends Mock implements SupabaseService {}

class _Auth extends AuthNotifier {
  _Auth(Owner owner, SupabaseService db) : super(service: db) {
    state = AsyncValue.data(owner);
  }
}

Owner owner({String plan = 'free', Duration? endsIn}) => Owner(
      id: 'o', fullName: 'Rahman', mobileNo: '9876543210', email: 'r@example.com',
      subscriptionPlan: plan,
      planExpiresAt: endsIn == null ? null : DateTime.now().add(endsIn),
      createdAt: DateTime(2026),
    );

void main() {
  late _MockDb db;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await loadSavedLanguage();
    db = _MockDb();
    when(() => db.isUsingMock).thenReturn(true);
    when(() => db.getOwnerProfile()).thenAnswer((_) async => null);
  });
  tearDown(() => currentLanguage = AppLanguage.english);

  Future<void> show(WidgetTester tester, Owner who, Widget child, {double textScale = 1}) async {
    await tester.binding.setSurfaceSize(const Size(360, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(ProviderScope(
      key: UniqueKey(),
      overrides: [
        authProvider.overrideWith((ref) => _Auth(who, db)),
        dbServiceProvider.overrideWithValue(db),
      ],
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: child,
      ),
    ));
    // The mocked profile load answers "signed out" first.
    await tester.pump();
    final container = ProviderScope.containerOf(tester.element(find.byWidget(child)));
    container.read(authProvider.notifier).state = AsyncValue.data(who);
    await tester.pumpAndSettle();
  }

  const bar = Scaffold(bottomNavigationBar: OnlineStorageBar());

  test('days left are told only in the last 30 days of a plan', () {
    int? days(Duration d) =>
        SubscriptionPlanConfig.daysUntilPlanEnds(owner(plan: 'plan_699', endsIn: d));
    expect(days(const Duration(days: 40)), isNull);
    expect(days(const Duration(days: 30)), 30);
    expect(days(const Duration(hours: 3)), 1);
    expect(days(const Duration(hours: -3)), isNull);
    expect(SubscriptionPlanConfig.daysUntilPlanEnds(owner()), isNull);
  });

  testWidgets('the bar warns free owners and opens the plans', (tester) async {
    await show(tester, owner(), bar);
    await tester.tap(find.text('Your data is not being saved online'));
    await tester.pumpAndSettle();
    expect(find.byType(PremiumPlansScreen), findsOneWidget);
  });

  testWidgets('the bar counts down a plan that is ending and is hidden otherwise', (tester) async {
    await show(tester, owner(plan: 'plan_699', endsIn: const Duration(days: 12)), bar);
    expect(find.text('Days left for online saving: 12'), findsOneWidget);
    await show(tester, owner(plan: 'plan_699', endsIn: const Duration(days: 300)), bar);
    expect(find.byIcon(Icons.info_rounded), findsNothing);
  });

  testWidgets('only free owners are reminded after saving', (tester) async {
    for (final (who, shown) in [(owner(), true), (owner(plan: 'plan_699'), false)]) {
      final button = Builder(
        builder: (context) => TextButton(
          onPressed: () => remindFreeOwner(Navigator.of(context), who),
          child: const Text('save'),
        ),
      );
      await show(tester, who, button);
      await tester.tap(find.text('save'));
      await tester.pumpAndSettle();
      expect(find.text('Saved only on this phone'), shown ? findsOneWidget : findsNothing);
    }
  });

  testWidgets('buying opens WhatsApp with the plan and keeps the request', (tester) async {
    final opened = <String>[];
    var whatsAppWorks = true;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/url_launcher'), (call) async {
      if (call.method == 'launch') opened.add((call.arguments as Map)['url'] as String);
      return whatsAppWorks;
    });
    Future<void> send() => db.sendContactMessage(
        name: any(named: 'name'), contact: any(named: 'contact'),
        subject: any(named: 'subject'), message: any(named: 'message'));
    when(send).thenAnswer((_) async {});
    await show(tester, owner(), const PremiumPlansScreen());
    for (final price in ['₹799', '₹1,449', '₹1,999']) {
      expect(find.text(price), findsOneWidget);
    }
    final buy = find.text('Buy on WhatsApp').at(1);
    await tester.ensureVisible(buy);
    await tester.tap(buy);
    await tester.pumpAndSettle();
    final url = Uri.parse(opened.single);
    expect('${url.host}${url.path}', 'wa.me/919656399452');
    expect(url.queryParameters['text'], allOf(contains('2 years'), contains('₹1,449'), contains('Rahman')));
    verify(() => db.sendContactMessage(
        name: 'Rahman', contact: '9876543210', subject: 'Premium plan request',
        message: 'Wants Premium 2 years (Rs. 1449, plan_1299). Account: r@example.com')).called(1);

    // Offline and without WhatsApp, the owner is given the number instead.
    whatsAppWorks = false;
    when(send).thenAnswer((_) async => throw const SocketException('offline'));
    await tester.tap(buy);
    await tester.pumpAndSettle();
    expect(find.textContaining('96563'), findsOneWidget);
  });

  testWidgets('iPhones say nothing about plans and treat every owner the same', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final free = owner();
    final ending = owner(plan: 'plan_699', endsIn: const Duration(days: 5));
    final ended = owner(plan: 'plan_699', endsIn: const Duration(days: -5));
    for (final who in [free, ending, ended]) {
      expect(SubscriptionPlanConfig.isFreeTier(who), isFalse);
      expect(SubscriptionPlanConfig.daysUntilPlanEnds(who), isNull);
      await show(tester, who, bar);
      expect(find.byType(InkWell), findsNothing);
      await show(tester, who, Builder(builder: (context) => TextButton(
          onPressed: () => remindFreeOwner(Navigator.of(context), who),
          child: const Text('save'))));
      await tester.tap(find.text('save'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      await show(tester, who, const SettingsScreen());
      expect(find.textContaining(RegExp('premium|free plan', caseSensitive: false)), findsNothing);
    }
    debugDefaultTargetPlatformOverride = null;
  });

  for (final language in AppLanguage.values) {
    testWidgets('screens fit a small phone with the largest text in ${language.englishName}',
        (tester) async {
      currentLanguage = language;
      await tester.runAsync(() async {
        final font = File(
            '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf');
        await (FontLoader('Roboto')
              ..addFont(font.readAsBytes().then((b) => b.buffer.asByteData())))
            .load();
      });
      await show(tester, owner(), const PremiumPlansScreen(), textScale: 1.3);
      await show(tester, owner(), bar, textScale: 1.3);
      final home = Builder(builder: (context) => TextButton(
          onPressed: () => AppUpdateService.showUpdateRequired(
              context, const RequiredUpdate(version: '9.9.9', storeUrl: 'https://example.com')),
          child: const Text('open')));
      await show(tester, owner(), home, textScale: 1.3);
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text(tr('Update the app')), findsOneWidget);
      // Neither tapping outside nor the back button closes it.
      await tester.tapAt(const Offset(5, 5));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text(tr('Update the app')), findsOneWidget);
    });
  }

  test('versions are compared as numbers', () {
    expect(AppUpdateService.isOlderVersion('1.2.9', '1.2.10'), isTrue);
    expect(AppUpdateService.isOlderVersion('1.3', '1.2.10'), isFalse);
    expect(AppUpdateService.isOlderVersion('1.3.0', '1.3'), isFalse);
  });
}
