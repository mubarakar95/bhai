import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase_platform_interface/in_app_purchase_platform_interface.dart';
import 'package:mocktail/mocktail.dart';
import 'package:room_rental/core/l10n/app_language.dart';
import 'package:room_rental/core/models/models.dart';
import 'package:room_rental/core/providers/app_providers.dart';
import 'package:room_rental/core/services/apple_purchases.dart';
import 'package:room_rental/core/services/supabase_service.dart';
import 'package:room_rental/features/plans/presentation/premium_plans_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FunctionException;

class _Store extends Mock implements AppleStore {}

class _MockDb extends Mock implements SupabaseService {}

class _Auth extends AuthNotifier {
  _Auth(Owner owner, SupabaseService db) : super(service: db) {
    state = AsyncValue.data(owner);
  }
}

ProductDetails _product(String id, String price, double raw) => ProductDetails(
    id: 'com.mubaraktech.bhaiapp.premium.$id', title: id, description: '', price: price,
    rawPrice: raw, currencyCode: 'INR', currencySymbol: '₹');

final _plans = [
  _product('1year', '₹799.00', 799),
  _product('2years', '₹1,449.00', 1449),
  _product('3years', '₹1,999.00', 1999),
];

PurchaseDetails _purchase(PurchaseStatus status, {String id = '7'}) => PurchaseDetails(
    purchaseID: status == PurchaseStatus.purchased ? id : null,
    productID: _plans[1].id,
    verificationData: PurchaseVerificationData(
        localVerificationData: '', serverVerificationData: 'signed $id', source: 'app_store'),
    transactionDate: null,
    status: status);

void main() {
  late _Store store;
  late StreamController<List<PurchaseDetails>> stream;
  late List<String> asked;
  late int planChanges;
  late FutureOr<String> Function() server;
  late ApplePurchases purchases;

  setUpAll(() => registerFallbackValue(_plans.first));
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await loadSavedLanguage();
    store = _Store();
    stream = StreamController.broadcast();
    asked = [];
    planChanges = 0;
    server = () => 'on';
    when(() => store.purchases).thenAnswer((_) => stream.stream);
    when(() => store.plans()).thenAnswer((_) async => _plans);
    when(() => store.unfinished()).thenAnswer((_) async => []);
    when(() => store.bought()).thenAnswer((_) async => []);
    when(() => store.sync()).thenAnswer((_) async {});
    when(() => store.finish(any())).thenAnswer((_) async {});
    purchases = ApplePurchases(
      store: store,
      confirm: (signed) async {
        asked.add(signed);
        return server();
      },
      onPlanChanged: () async => planChanges++,
    );
  });
  tearDown(() {
    purchases.dispose();
    currentLanguage = AppLanguage.english;
  });

  void appleAnswers(PurchaseStatus status) =>
      when(() => store.buy(any(), any())).thenAnswer((_) async => stream.add([_purchase(status)]));

  test('a purchase is closed with Apple only after our server switched the plan on', () async {
    await purchases.start();
    appleAnswers(PurchaseStatus.purchased);
    expect(await purchases.buy(_plans[1], 'o'), PurchaseNotice.on);
    expect(asked, ['signed 7']);
    expect(planChanges, 1);
    verify(() => store.buy(_plans[1], 'o')).called(1);
    verify(() => store.finish(7)).called(1);
  });

  test('without our server the payment stays open, and is not taken twice', () async {
    await purchases.start();
    appleAnswers(PurchaseStatus.purchased);
    server = () => throw const FunctionException(status: 500);
    expect(await purchases.buy(_plans[1], 'o'), PurchaseNotice.notStartedYet);
    verifyNever(() => store.finish(any()));

    when(() => store.unfinished()).thenAnswer((_) async => [(id: 7, signed: 'signed 7')]);
    expect(await purchases.buy(_plans[1], 'o'), PurchaseNotice.notStartedYet);
    verify(() => store.buy(any(), any())).called(1);

    server = () => 'on';
    expect(await purchases.settleUnfinished(), PurchaseNotice.on);
    verify(() => store.finish(7)).called(1);
  });

  test('closing the payment screen, waiting for approval and errors are told apart', () async {
    await purchases.start();
    appleAnswers(PurchaseStatus.canceled);
    expect(await purchases.buy(_plans[1], 'o'), isNull);
    appleAnswers(PurchaseStatus.pending);
    expect(await purchases.buy(_plans[1], 'o'), PurchaseNotice.waiting);
    when(() => store.buy(any(), any())).thenThrow(PlatformException(code: 'offline'));
    expect(await purchases.buy(_plans[1], 'o'), PurchaseNotice.failed);
    appleAnswers(PurchaseStatus.purchased);
    server = () => throw const FunctionException(status: 422);
    expect(await purchases.buy(_plans[1], 'o'), PurchaseNotice.refused);
    verifyNever(() => store.finish(any()));
    expect(planChanges, 0);
  });

  test('restoring finds a plan that is still on, and says so when there is none', () async {
    expect(await purchases.restore(), PurchaseNotice.nothingFound);
    verify(() => store.sync()).called(1);

    when(() => store.bought()).thenAnswer(
        (_) async => [(id: 1, signed: 'old'), (id: 2, signed: 'new')]);
    server = () => asked.last == 'new' ? 'on' : 'ended';
    expect(await purchases.restore(), PurchaseNotice.on);
    server = () => 'ended';
    expect(await purchases.restore(), PurchaseNotice.nothingFound);
    server = () => 'other_account';
    expect(await purchases.restore(), PurchaseNotice.otherAccount);
  });

  group('the iPhone plans page', () {
    late _MockDb db;
    Owner account({DateTime? premiumUntil}) => Owner(
        id: 'o', fullName: 'Rahman', mobileNo: '9876543210', email: 'r@example.com',
        subscriptionPlan: premiumUntil == null ? 'free' : 'plan_699',
        planExpiresAt: premiumUntil, createdAt: DateTime(2026));

    Future<void> show(WidgetTester tester, {double textScale = 1, DateTime? premiumUntil}) async {
      final owner = account(premiumUntil: premiumUntil);
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      db = _MockDb();
      when(() => db.isUsingMock).thenReturn(true);
      when(() => db.getOwnerProfile()).thenAnswer((_) async => owner);
      await tester.binding.setSurfaceSize(const Size(360, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(ProviderScope(
        overrides: [
          authProvider.overrideWith((ref) => _Auth(owner, db)),
          dbServiceProvider.overrideWithValue(db),
          applePurchasesProvider.overrideWithValue(purchases),
        ],
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!),
          home: const PremiumPlansScreen(),
        ),
      ));
      await tester.pumpAndSettle();
    }

    Future<void> tap(WidgetTester tester, Finder what) async {
      await tester.ensureVisible(what);
      await tester.tap(what);
      await tester.pumpAndSettle();
    }

    testWidgets("shows Apple's prices, buys, and never mentions WhatsApp", (tester) async {
      await purchases.start();
      appleAnswers(PurchaseStatus.purchased);
      await show(tester);
      for (final plan in _plans) {
        expect(find.text(plan.price), findsOneWidget);
      }
      expect(find.text('About ₹725 for each year'), findsOneWidget);
      expect(find.textContaining('WhatsApp'), findsNothing);
      expect(find.text('Add more time'), findsNothing);
      expect(find.textContaining('With this plan, Premium lasts until'), findsNothing);
      await tap(tester, find.text('Buy').at(1));
      expect(find.text('Premium is on'), findsOneWidget);
      verify(() => store.buy(_plans[1], 'o')).called(1);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('an owner with Premium sees that the days left are kept', (tester) async {
      final end = DateTime(DateTime.now().year + 1, 3, 5);
      await purchases.start();
      appleAnswers(PurchaseStatus.purchased);
      await show(tester, premiumUntil: end);
      expect(find.text('Add more time'), findsOneWidget);
      for (final years in [1, 2, 3]) {
        expect(find.text('With this plan, Premium lasts until 05 Mar ${end.year + years}'), findsOneWidget);
      }
      await tap(tester, find.text('Buy').at(1));
      expect(find.text('Thank you! You have Premium until 05 Mar ${end.year}.'), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('can be loaded again when Apple did not answer', (tester) async {
      when(() => store.plans()).thenThrow(PlatformException(code: 'offline'));
      await show(tester);
      expect(find.text('Buy'), findsNothing);
      when(() => store.plans()).thenAnswer((_) async => _plans);
      await tap(tester, find.text('Try again'));
      expect(find.text('Buy'), findsNWidgets(3));
      debugDefaultTargetPlatformOverride = null;
    });

    for (final language in AppLanguage.values) {
      testWidgets('fits a small phone with the largest text in ${language.englishName}',
          (tester) async {
        currentLanguage = language;
        await show(tester, textScale: 1.3, premiumUntil: DateTime.now().add(const Duration(days: 64)));
        await tap(tester, find.text(tr('Restore my purchase')));
        expect(find.text(tr('No Premium found')), findsOneWidget);
        debugDefaultTargetPlatformOverride = null;
      });
    }
  });
}
