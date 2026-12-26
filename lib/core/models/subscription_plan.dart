import 'package:intl/intl.dart';

import 'models.dart';

/// The free plan (records stay on the phone) and the premium plans (records are also
/// saved online). Every plan has unlimited properties, rooms and guests.
class SubscriptionPlanConfig {
  final String id;
  final String name;
  final int price;
  final int durationYears;

  const SubscriptionPlanConfig({
    required this.id,
    required this.name,
    required this.price,
    this.durationYears = 0,
  });

  /// What one year costs, in whole rupees.
  int get pricePerYear => durationYears == 0 ? 0 : (price / durationYears).round();

  /// The price as shown to owners, like ₹1,449.
  String get priceLabel => rupees(price);

  static String rupees(int amount) => '₹${NumberFormat.decimalPattern('en_IN').format(amount)}';

  static const freePlan = SubscriptionPlanConfig(id: 'free', name: 'Free', price: 0);

  // The numbers in the ids are old prices. Owners' accounts hold these ids, so they stay.
  static const pro1YearPlan =
      SubscriptionPlanConfig(id: 'plan_699', name: 'Premium 1 year', price: 799, durationYears: 1);

  static const pro2YearPlan =
      SubscriptionPlanConfig(id: 'plan_1299', name: 'Premium 2 years', price: 1449, durationYears: 2);

  static const pro3YearPlan =
      SubscriptionPlanConfig(id: 'plan_1899', name: 'Premium 3 years', price: 1999, durationYears: 3);

  static const trialPlan = SubscriptionPlanConfig(id: 'trial_60', name: 'Premium trial', price: 0);

  static const paidPlans = [pro1YearPlan, pro2YearPlan, pro3YearPlan];

  /// Owners are told about the end of their plan this many days before it.
  static const int endingNoticeDays = 30;

  /// Days until an active plan ends, counting today, once that is
  /// [endingNoticeDays] or less. Null when there is nothing to tell the owner.
  static int? daysUntilPlanEnds(Owner? owner, {DateTime? now}) {
    final end = owner?.planExpiresAt;
    if (end == null || isFreeTier(owner, now: now)) return null;
    final left = end.difference(now ?? DateTime.now());
    final days = (left.inMinutes / Duration.minutesPerDay).ceil();
    return days <= endingNoticeDays ? (days < 1 ? 1 : days) : null;
  }

  /// When Premium ends if the owner buys [plan] now, while they still have Premium: the new time
  /// comes after the days they have left. Null when they have none left. The server decides the
  /// real date in the same way, in next_plan_start().
  static DateTime? endAfterBuying(SubscriptionPlanConfig plan, Owner? owner, {DateTime? now}) {
    final end = owner?.planExpiresAt?.toLocal();
    if (end == null || isFreeTier(owner, now: now)) return null;
    final year = end.year + plan.durationYears;
    // 29 February becomes the 28th in a year without it.
    final lastDay = DateTime(year, end.month + 1, 0).day;
    return DateTime(year, end.month, end.day > lastDay ? lastDay : end.day, end.hour, end.minute);
  }

  static bool isPaidPlan(String? planId) {
    if (planId == null || planId.trim().isEmpty) return false;
    final normalized = planId.toLowerCase().trim();
    return normalized == 'plan_699' ||
        normalized == 'starter' ||
        normalized == '699' ||
        normalized == 'pro_1yr' ||
        normalized == 'plan_1299' ||
        normalized == '1299' ||
        normalized == 'pro_2yr' ||
        normalized == 'plan_1899' ||
        normalized == 'enterprise' ||
        normalized == '1899' ||
        normalized == 'premium' ||
        normalized == 'pro_3yr' ||
        normalized == 'pro';
  }

  static bool isTrialActive(Owner? owner, {DateTime? now}) {
    if (owner == null) return false;
    final normalized = owner.subscriptionPlan.toLowerCase().trim();
    if (normalized != 'trial' && normalized != 'trial_60') {
      return false;
    }
    if (owner.planExpiresAt != null) {
      return !(now ?? DateTime.now()).isAfter(owner.planExpiresAt!);
    }
    return false;
  }

  /// Returns true when the owner has an active paid plan (not expired).
  static bool isPaidPlanActive(Owner? owner, {DateTime? now}) {
    if (owner == null) return false;
    if (!isPaidPlan(owner.subscriptionPlan)) return false;
    if (owner.planExpiresAt != null) {
      return !(now ?? DateTime.now()).isAfter(owner.planExpiresAt!);
    }
    return true;
  }

  static bool isFreeTier(Owner? owner, {DateTime? now}) {
    return !isPaidPlanActive(owner, now: now) && !isTrialActive(owner, now: now);
  }

  static SubscriptionPlanConfig getEffectivePlan(Owner? owner, {DateTime? now}) {
    if (owner == null) return freePlan;
    if (isPaidPlanActive(owner, now: now)) {
      return getPlan(owner.subscriptionPlan);
    }
    if (isTrialActive(owner, now: now)) {
      return trialPlan;
    }
    // New users and expired paid users use the Free tier
    return freePlan;
  }

  static SubscriptionPlanConfig getPlan(String? planId) {
    if (planId == null || planId.trim().isEmpty) return freePlan;
    final normalized = planId.toLowerCase().trim();

    if (normalized == 'trial' || normalized == 'trial_60') {
      return trialPlan;
    }
    if (normalized == 'plan_699' || normalized == 'starter' || normalized == '699' || normalized == 'pro_1yr') {
      return pro1YearPlan;
    }
    if (normalized == 'plan_1299' || normalized == '1299' || normalized == 'pro_2yr') {
      return pro2YearPlan;
    }
    if (normalized == 'plan_1899' || normalized == 'enterprise' || normalized == '1899' || normalized == 'premium' || normalized == 'pro_3yr') {
      return pro3YearPlan;
    }
    if (normalized == 'pro') {
      return pro2YearPlan; // default to popular
    }
    return freePlan;
  }
}
