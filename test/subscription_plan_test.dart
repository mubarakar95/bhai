import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:room_rental/core/models/models.dart';
import 'package:room_rental/core/models/subscription_plan.dart';
import 'package:room_rental/core/providers/app_providers.dart';
import 'package:room_rental/core/services/supabase_service.dart';
import 'package:room_rental/features/settings/presentation/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockSupabaseService extends Mock implements SupabaseService {}

class _TestAuthNotifier extends AuthNotifier {
  _TestAuthNotifier(Owner owner, SupabaseService service) : super(service: service) {
    state = AsyncValue.data(owner);
  }
}

void main() {
  group('Owner & SubscriptionPlanConfig locked plans', () {
    test('Owner serializes and parses plan_expires_at', () {
      final expiry = DateTime.utc(2027, 12, 15, 0, 0, 0);
      final owner = Owner(
        id: 'owner-1',
        fullName: 'Abdul Rahiman',
        businessName: 'AR',
        mobileNo: '9961735672',
        email: 'arrahiman968@gmail.com',
        subscriptionPlan: 'plan_699',
        planExpiresAt: expiry,
        createdAt: DateTime.utc(2026, 12, 15),
      );

      final roundTripped = Owner.fromJson(owner.toJson());
      expect(roundTripped.subscriptionPlan, 'plan_699');
      expect(roundTripped.planExpiresAt, expiry);

      final cleared = roundTripped.copyWith(
        subscriptionPlan: 'free',
        clearPlanExpiresAt: true,
      );
      expect(cleared.subscriptionPlan, 'free');
      expect(cleared.planExpiresAt, isNull);
    });

    test('new free users stay on Free plan without automatic 60-day trial', () {
      final now = DateTime.utc(2026, 12, 15);
      final newUser = Owner(
        id: 'owner-new',
        fullName: 'New User',
        mobileNo: '9876543210',
        email: 'new@example.com',
        subscriptionPlan: 'free',
        createdAt: now,
      );

      expect(SubscriptionPlanConfig.isTrialActive(newUser, now: now), isFalse);
      expect(SubscriptionPlanConfig.daysUntilPlanEnds(newUser, now: now), isNull);
      expect(SubscriptionPlanConfig.isPaidPlanActive(newUser, now: now), isFalse);
      expect(SubscriptionPlanConfig.isFreeTier(newUser, now: now), isTrue);
      expect(SubscriptionPlanConfig.getEffectivePlan(newUser, now: now).id, 'free');
    });

    test('existing users on 1-year plan remain Pro until planExpiresAt and revert after', () {
      final today = DateTime.utc(2026, 12, 15);
      final expiry = DateTime.utc(2027, 12, 15);
      final existingUser = Owner(
        id: 'owner-existing',
        fullName: 'Abdul Rahiman',
        mobileNo: '9961735672',
        email: 'arrahiman968@gmail.com',
        subscriptionPlan: 'plan_699',
        planExpiresAt: expiry,
        createdAt: DateTime.utc(2026, 12, 14),
      );

      expect(SubscriptionPlanConfig.isPaidPlanActive(existingUser, now: today), isTrue);
      expect(SubscriptionPlanConfig.isFreeTier(existingUser, now: today), isFalse);
      expect(
        SubscriptionPlanConfig.getEffectivePlan(existingUser, now: today).id,
        'plan_699',
      );

      final afterExpiry = DateTime.utc(2027, 12, 16);
      expect(SubscriptionPlanConfig.isPaidPlanActive(existingUser, now: afterExpiry), isFalse);
      expect(SubscriptionPlanConfig.isFreeTier(existingUser, now: afterExpiry), isTrue);
      expect(
        SubscriptionPlanConfig.getEffectivePlan(existingUser, now: afterExpiry).id,
        'free',
      );
    });

    test('manually upgraded user without expiry date has active paid plan', () {
      final manualPaidUser = Owner(
        id: 'owner-manual',
        fullName: 'Offline Paid',
        mobileNo: '9876543210',
        email: 'paid@example.com',
        subscriptionPlan: 'plan_699',
        createdAt: DateTime.utc(2026, 12, 15),
      );

      expect(SubscriptionPlanConfig.isPaidPlanActive(manualPaidUser), isTrue);
      expect(SubscriptionPlanConfig.isFreeTier(manualPaidUser), isFalse);
    });
  });

  group('SettingsScreen locked plan UI', () {
    late _MockSupabaseService mockDb;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      mockDb = _MockSupabaseService();
      when(() => mockDb.isUsingMock).thenReturn(true);
      when(() => mockDb.getOwnerProfile()).thenAnswer((_) async => null);
    });

    testWidgets('shows FREE PLAN badge and hides plan list/switching for free user',
        (WidgetTester tester) async {
      final freeOwner = Owner(
        id: 'owner-free',
        fullName: 'New Owner',
        businessName: 'City PG',
        mobileNo: '9876543210',
        email: 'new@example.com',
        subscriptionPlan: 'free',
        createdAt: DateTime.now(),
      );
      when(() => mockDb.getOwnerProfile()).thenAnswer((_) async => freeOwner);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith((ref) => _TestAuthNotifier(freeOwner, mockDb)),
          ],
          child: const MaterialApp(home: SettingsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('FREE PLAN'), findsOneWidget);
      expect(find.text('Offline Device Storage'), findsOneWidget);

      // Plan cards and upgrade/switching controls are removed
      expect(find.text('PLAN QUOTAS & CAPACITY'), findsNothing);
      expect(find.text('PURCHASE PRO PLAN'), findsNothing);
      expect(find.text('CHANGE / UPGRADE PLAN'), findsNothing);
      expect(find.textContaining('PRO TRIAL'), findsNothing);
    });

    testWidgets('shows PREMIUM badge with expiry date for 1-year user and hides plan switching',
        (WidgetTester tester) async {
      final proOwner = Owner(
        id: 'owner-pro',
        fullName: 'Abdul Rahiman',
        businessName: 'AR',
        mobileNo: '9961735672',
        email: 'arrahiman968@gmail.com',
        subscriptionPlan: 'plan_699',
        planExpiresAt: DateTime(2027, 12, 15),
        createdAt: DateTime(2026, 12, 14),
      );
      when(() => mockDb.getOwnerProfile()).thenAnswer((_) async => proOwner);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith((ref) => _TestAuthNotifier(proOwner, mockDb)),
          ],
          child: const MaterialApp(home: SettingsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('PREMIUM • Till 15 Dec 2027'), findsOneWidget);
      expect(find.text('Cloud Sync Engine'), findsOneWidget);

      expect(find.text('PLAN QUOTAS & CAPACITY'), findsNothing);
      expect(find.text('CHANGE / UPGRADE PLAN'), findsNothing);
      expect(find.text('UPGRADE / EXTEND PRO PLAN'), findsNothing);
    });
  });
}
