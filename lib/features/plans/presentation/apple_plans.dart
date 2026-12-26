import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_purchase_platform_interface/in_app_purchase_platform_interface.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_style.dart';
import '../../../core/constants/colors.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/models/subscription_plan.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/services/apple_purchases.dart';
import 'plan_card.dart';

/// The plans in the iPhone app, bought with the owner's Apple Account.
class ApplePlans extends ConsumerStatefulWidget {
  const ApplePlans({super.key});

  @override
  ConsumerState<ApplePlans> createState() => _ApplePlansState();
}

class _ApplePlansState extends ConsumerState<ApplePlans> {
  List<ProductDetails> _plans = const [];
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final purchases = ref.read(applePurchasesProvider);
    setState(() => _loading = true);
    var plans = const <ProductDetails>[];
    try {
      plans = await purchases.store.plans();
    } on PlatformException catch (e) {
      debugPrint('Apple plans not loaded: $e');
    }
    if (!mounted) return;
    setState(() {
      _plans = plans;
      _loading = false;
    });
    // A payment from before may still have to start the plan.
    final notice = await purchases.settleUnfinished();
    if (notice != null && !_busy && mounted) await _tell(notice);
  }

  Future<void> _run(Future<PurchaseNotice?> Function(ApplePurchases purchases) action) async {
    setState(() => _busy = true);
    final notice = await action(ref.read(applePurchasesProvider));
    if (!mounted) return;
    setState(() => _busy = false);
    if (notice != null) await _tell(notice);
  }

  void _buy(ProductDetails plan) {
    final owner = ref.read(authProvider).value;
    if (owner != null) _run((purchases) => purchases.buy(plan, owner.id));
  }

  Future<void> _tell(PurchaseNotice notice) {
    final owner = ref.read(authProvider).value;
    final end = SubscriptionPlanConfig.isFreeTier(owner) ? null : owner?.planExpiresAt;
    final (icon, title, message) = switch (notice) {
      PurchaseNotice.on => (
          Icons.check_circle_rounded,
          tr('Premium is on'),
          end == null
              ? tr('Thank you! Your records are now saved online too.')
              : tr('Thank you! You have Premium until {0}.', [trDate('dd MMM yyyy', end.toLocal())]),
        ),
      PurchaseNotice.waiting => (
          Icons.hourglass_top_rounded,
          tr('Waiting for approval'),
          tr('Premium starts when the payment is approved. Do not pay again.'),
        ),
      PurchaseNotice.notStartedYet => (
          Icons.wifi_off_rounded,
          tr('Premium has not started yet'),
          tr('Your payment is safe. Check your internet and open this page again. Do not pay again.'),
        ),
      PurchaseNotice.refused => (
          Icons.error_outline_rounded,
          tr('Premium could not start'),
          tr('Please write to us from Contact Us in Settings. Do not pay again.'),
        ),
      PurchaseNotice.failed => (
          Icons.error_outline_rounded,
          tr('The payment did not go through'),
          tr('Please check your internet and try again.'),
        ),
      PurchaseNotice.otherAccount => (
          Icons.person_search_rounded,
          tr('Bought with another account'),
          tr('This Premium belongs to a different Bhai App account. Sign in with that account to use it.'),
        ),
      PurchaseNotice.nothingFound => (
          Icons.search_off_rounded,
          tr('No Premium found'),
          tr('We found no active Premium bought with this Apple Account.'),
        ),
    };
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(styled(24, 14))),
        icon: Icon(icon,
            size: 48,
            color: notice == PurchaseNotice.on ? const Color(0xFF0B7A4B) : const Color(0xFFB45309)),
        title: Text(title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
        content: SingleChildScrollView(
          child: Text(message,
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, height: 1.4)),
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(minimumSize: Size.fromHeight(styled(52, 44))),
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('OK'),
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator(color: AppColors.primaryPill)),
      );
    }
    const words = TextStyle(
        fontSize: 17, height: 1.4, fontWeight: FontWeight.w600, color: AppColors.textMain);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_plans.isEmpty) ...[
          Text(tr('The plans could not be shown. Please check your internet.'), style: words),
          const SizedBox(height: 14),
          _WideButton(icon: Icons.refresh_rounded, label: tr('Try again'), onPressed: _load),
        ] else ...[
          Text(
            tr('Choose a plan and pay with your Apple Account. You pay only once. Premium ends by itself after that time.'),
            style: words,
          ),
          const SizedBox(height: 14),
          for (final product in _plans) ...[
            _card(product),
            const SizedBox(height: 14),
          ],
        ],
        if (_busy)
          const Padding(
            padding: EdgeInsets.only(bottom: 14),
            child: Center(child: CircularProgressIndicator(color: AppColors.primaryPill)),
          ),
        _WideButton(
          icon: Icons.restore_rounded,
          label: tr('Restore my purchase'),
          onPressed: _busy ? null : () => _run((purchases) => purchases.restore()),
        ),
      ],
    );
  }

  Widget _card(ProductDetails product) {
    final plan = SubscriptionPlanConfig.getPlan(applePlanIds[product.id]);
    return PlanCard(
      plan: plan,
      price: product.price,
      pricePerYear: NumberFormat.currency(
        locale: 'en_IN',
        symbol: product.currencySymbol,
        decimalDigits: product.currencyCode == 'INR' ? 0 : 2,
      ).format(product.rawPrice / plan.durationYears),
      buyLabel: tr('Buy'),
      buyIcon: Icons.workspace_premium_rounded,
      onBuy: _busy ? null : () => _buy(product),
      newEnd: SubscriptionPlanConfig.endAfterBuying(plan, ref.watch(authProvider).value),
    );
  }
}

class _WideButton extends StatelessWidget {
  const _WideButton({required this.icon, required this.label, required this.onPressed});

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.textMain,
        minimumSize: Size.fromHeight(styled(54, 44)),
        shape: buttonShape(),
      ),
      onPressed: onPressed,
      icon: Icon(icon, size: 24),
      label: Text(label,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
    );
  }
}
