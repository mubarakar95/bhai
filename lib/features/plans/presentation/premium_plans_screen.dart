import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/colors.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/models/subscription_plan.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/utils/iphone_app.dart';
import '../../../core/widgets/replica_header_scaffold.dart';
import '../../../core/constants/app_style.dart';
import 'apple_plans.dart';
import 'whatsapp_plans.dart';

/// What Premium gives, what it costs, and a way to buy it.
class PremiumPlansScreen extends ConsumerWidget {
  const PremiumPlansScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final owner = ref.watch(authProvider).value;
    final isFree = SubscriptionPlanConfig.isFreeTier(owner);
    final end = owner?.planExpiresAt;

    return ReplicaHeaderScaffold(
      title: tr('Premium plans'),
      showBackButton: true,
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _StatusCard(
              isFree: isFree,
              text: isFree
                  ? tr('You use the free plan. Your records are only on this phone. If the phone is lost, they are lost too.')
                  : end == null
                      ? tr('You have Premium. Your records are saved online.')
                      : tr('You have Premium until {0}. After that, new records are saved only on this phone.',
                          [trDate('dd MMM yyyy', end.toLocal())]),
            ),
            SizedBox(height: styled(20, 14)),
            Text(
              tr('What you get with Premium'),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.textMain),
            ),
            const SizedBox(height: 8),
            _Benefit(Icons.cloud_done_rounded, tr('Your records are saved online'),
                tr('They stay safe even if you lose your phone. It also works without internet.')),
            _Benefit(Icons.computer_rounded, tr('Use it on a computer'),
                tr('Manage everything from a big screen.')),
            _Benefit(Icons.gpp_maybe_rounded, tr('Warning about fraud guests'),
                tr('See if other owners have reported a guest before you give a room.')),
            _Benefit(Icons.picture_as_pdf_rounded, tr('PDFs without our logo'),
                tr('Hide the Bhai App logo on your reports.')),
            const SizedBox(height: 16),
            if (!isFree && end != null) ...[
              Text(
                tr('Add more time'),
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.textMain),
              ),
              const SizedBox(height: 6),
              Text(
                tr('You can buy a plan again at any time. The days you have left are kept, and the new time is added after them.'),
                style: const TextStyle(fontSize: 17, height: 1.4, color: AppColors.textMain),
              ),
              const SizedBox(height: 14),
            ],
            if (isIPhoneApp) const ApplePlans() else const WhatsAppPlans(),
          ],
        ),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.isFree, required this.text});

  final bool isFree;
  final String text;

  @override
  Widget build(BuildContext context) {
    final color = isFree ? const Color(0xFF7C2D12) : const Color(0xFF14532D);
    return Container(
      padding: EdgeInsets.all(styled(16, 12)),
      decoration: BoxDecoration(
        color: isFree ? const Color(0xFFFEF3C7) : AppColors.verifiedBg,
        borderRadius: BorderRadius.circular(styled(20, 14)),
      ),
      child: Row(
        children: [
          Icon(isFree ? Icons.phone_android_rounded : Icons.cloud_done_rounded, size: 34, color: color),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 17, height: 1.35, fontWeight: FontWeight.w600, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

class _Benefit extends StatelessWidget {
  const _Benefit(this.icon, this.title, this.detail);

  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 32, color: AppColors.primaryPill),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 17.5, fontWeight: FontWeight.bold, color: AppColors.textMain)),
                Text(detail,
                    style: const TextStyle(fontSize: 16, height: 1.35, color: AppColors.textSecondary)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
