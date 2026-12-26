import 'package:flutter/material.dart';
import '../../../core/constants/app_style.dart';
import '../../../core/constants/colors.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/models/subscription_plan.dart';

String yearsLabel(SubscriptionPlanConfig plan) =>
    plan.durationYears == 1 ? tr('1 year') : tr('{0} years', [plan.durationYears]);

/// One plan with its price and a large button to buy it.
class PlanCard extends StatelessWidget {
  const PlanCard({
    super.key,
    required this.plan,
    required this.price,
    required this.pricePerYear,
    required this.buyLabel,
    required this.buyIcon,
    required this.onBuy,
    this.newEnd,
  });

  final SubscriptionPlanConfig plan;
  final String price;
  final String pricePerYear;
  final String buyLabel;
  final IconData buyIcon;

  /// Null while something is being bought.
  final VoidCallback? onBuy;

  /// Until when the owner has Premium after buying this, if they have it already.
  final DateTime? newEnd;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(styled(18, 14)),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(styled(24, 14)),
        border: Border.all(color: AppColors.glassBorder, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The price goes under the plan when both don't fit beside each other.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            children: [
              Text(
                yearsLabel(plan),
                style: const TextStyle(
                    fontSize: 21, fontWeight: FontWeight.bold, color: AppColors.textMain),
              ),
              Text(
                price,
                style: const TextStyle(
                    fontSize: 26, fontWeight: FontWeight.bold, color: AppColors.primaryPill),
              ),
            ],
          ),
          if (plan.durationYears > 1)
            Text(
              tr('About {0} for each year', [pricePerYear]),
              style: const TextStyle(fontSize: 16, color: AppColors.textSecondary),
            ),
          if (newEnd != null) ...[
            const SizedBox(height: 6),
            Text(
              tr('With this plan, Premium lasts until {0}', [trDate('dd MMM yyyy', newEnd!)]),
              style: const TextStyle(
                  fontSize: 17, height: 1.35, fontWeight: FontWeight.w600, color: Color(0xFF14532D)),
            ),
          ],
          const SizedBox(height: 14),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0B7A4B),
              foregroundColor: Colors.white,
              minimumSize: Size.fromHeight(styled(56, 44)),
            ),
            onPressed: onBuy,
            icon: Icon(buyIcon, size: 24),
            label: Text(
              buyLabel,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }
}
