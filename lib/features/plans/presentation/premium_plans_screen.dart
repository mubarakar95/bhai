import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/colors.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/models/subscription_plan.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/utils/phone_helper.dart';
import '../../../core/widgets/replica_header_scaffold.dart';

/// What Premium gives, what it costs, and a way to ask for it. Plans are switched on by
/// the server only; asking sends a message to the Bhai App team, who call the owner.
class PremiumPlansScreen extends ConsumerStatefulWidget {
  const PremiumPlansScreen({super.key});

  @override
  ConsumerState<PremiumPlansScreen> createState() => _PremiumPlansScreenState();
}

class _PremiumPlansScreenState extends ConsumerState<PremiumPlansScreen> {
  String? _sendingPlanId;

  /// Apple refuses apps that show another way to pay for features than its own.
  bool get _canAskForPlan => defaultTargetPlatform != TargetPlatform.iOS;

  Future<void> _askFor(SubscriptionPlanConfig plan) async {
    final owner = ref.read(authProvider).value;
    if (owner == null) return;
    setState(() => _sendingPlanId = plan.id);
    var sent = false;
    try {
      await ref.read(dbServiceProvider).sendContactMessage(
            name: owner.fullName,
            contact: owner.mobileNo.isNotEmpty ? owner.mobileNo : owner.email,
            subject: 'Premium plan request',
            message: 'Wants ${plan.name} (Rs. ${plan.price}, ${plan.id}). Account: ${owner.email}',
          );
      sent = true;
    } catch (e) {
      debugPrint('Plan request not sent: $e');
    }
    if (!mounted) return;
    setState(() => _sendingPlanId = null);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        icon: Icon(
          sent ? Icons.check_circle_rounded : Icons.wifi_off_rounded,
          size: 52,
          color: sent ? AppColors.verifiedGreen : AppColors.alertRed,
        ),
        title: Text(
          sent ? tr('We got your request') : tr('Your request was not sent'),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
        ),
        content: Text(
          sent
              ? tr('We will contact you on {0}. Premium starts after your payment is confirmed.', [
                  owner.mobileNo.isNotEmpty
                      ? PhoneHelper.formatDisplayPhone(owner.mobileNo)
                      : owner.email,
                ])
              : tr('Please check your internet and try again.'),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 17, height: 1.4),
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('OK'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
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
            const SizedBox(height: 20),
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
            if (_canAskForPlan) ...[
              const SizedBox(height: 16),
              for (final plan in SubscriptionPlanConfig.paidPlans) ...[
                _PlanCard(
                  plan: plan,
                  isSending: _sendingPlanId == plan.id,
                  onAsk: _sendingPlanId == null ? () => _askFor(plan) : null,
                ),
                const SizedBox(height: 14),
              ],
            ],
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
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isFree ? const Color(0xFFFEF3C7) : AppColors.verifiedBg,
        borderRadius: BorderRadius.circular(20),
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

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.plan, required this.isSending, required this.onAsk});

  final SubscriptionPlanConfig plan;
  final bool isSending;
  final VoidCallback? onAsk;

  @override
  Widget build(BuildContext context) {
    final years = plan.durationYears;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.glassBorder, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  years == 1 ? tr('1 year') : tr('{0} years', [years]),
                  style: const TextStyle(
                      fontSize: 21, fontWeight: FontWeight.bold, color: AppColors.textMain),
                ),
              ),
              Text(
                '₹${plan.price}',
                style: const TextStyle(
                    fontSize: 26, fontWeight: FontWeight.bold, color: AppColors.primaryPill),
              ),
            ],
          ),
          if (years > 1)
            Text(
              tr('₹{0} for each year', [plan.pricePerYear]),
              style: const TextStyle(fontSize: 16, color: AppColors.textSecondary),
            ),
          const SizedBox(height: 14),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryPill,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(54),
            ),
            onPressed: onAsk,
            child: isSending
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 3),
                  )
                : Text(
                    tr('Ask for this plan'),
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
          ),
        ],
      ),
    );
  }
}
