import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/constants/colors.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/models/subscription_plan.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/utils/phone_helper.dart';
import '../../../core/widgets/replica_header_scaffold.dart';
import '../../../core/constants/app_style.dart';

/// Payments are taken on this WhatsApp number until the payment gateway is ready.
const _whatsAppNumber = '919656399452';

String _yearsLabel(SubscriptionPlanConfig plan) =>
    plan.durationYears == 1 ? tr('1 year') : tr('{0} years', [plan.durationYears]);

/// What Premium gives, what it costs, and a way to buy it. The Bhai App team takes the
/// payment on WhatsApp and then switches the plan on, which only the server can do.
class PremiumPlansScreen extends ConsumerStatefulWidget {
  const PremiumPlansScreen({super.key});

  @override
  ConsumerState<PremiumPlansScreen> createState() => _PremiumPlansScreenState();
}

class _PremiumPlansScreenState extends ConsumerState<PremiumPlansScreen> {
  /// Apple refuses apps that show another way to pay for features than its own.
  bool get _canBuy => defaultTargetPlatform != TargetPlatform.iOS;

  /// Opens WhatsApp with a message about [plan] ready to send. The request is also kept
  /// on the server, for the Bhai App team's list of who asked.
  Future<void> _buyOnWhatsApp(SubscriptionPlanConfig plan) async {
    final owner = ref.read(authProvider).value;
    if (owner == null) return;
    final contact = owner.mobileNo.isNotEmpty ? owner.mobileNo : owner.email;
    ref
        .read(dbServiceProvider)
        .sendContactMessage(
          name: owner.fullName,
          contact: contact,
          subject: 'Premium plan request',
          message: 'Wants ${plan.name} (Rs. ${plan.price}, ${plan.id}). Account: ${owner.email}',
        )
        .catchError((Object e) => debugPrint('Plan request not saved: $e'));

    final message = [
      tr('Hello Bhai App! 😊'),
      tr('I would like Premium for my rooms. 🏠'),
      '',
      '📅 ${tr('Plan')}: ${_yearsLabel(plan)}',
      '💰 ${tr('Price')}: ${plan.priceLabel}',
      '👤 ${tr('Name')}: ${owner.fullName}',
      '📧 ${owner.email}',
      '',
      tr('Please tell me how to pay. Thank you! 🙏'),
    ].join('\n');
    var opened = false;
    try {
      opened = await launchUrl(
        Uri.parse('https://wa.me/$_whatsAppNumber?text=${Uri.encodeComponent(message)}'),
        mode: LaunchMode.externalApplication,
      );
    } catch (e) {
      debugPrint('WhatsApp did not open: $e');
    }
    if (opened || !mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(styled(24, 14))),
        title: Text(
          tr('Could not open WhatsApp app.'),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
        ),
        content: Text(
          tr('Please send us a WhatsApp message on this number: {0}',
              [PhoneHelper.formatDisplayPhone('+$_whatsAppNumber')]),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 18, height: 1.4),
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(minimumSize: Size.fromHeight(styled(52, 44))),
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
            if (_canBuy) ...[
              const SizedBox(height: 16),
              Text(
                tr('Choose a plan. WhatsApp opens with a message ready for you. Just press send. Premium starts after we get your payment.'),
                style: const TextStyle(
                    fontSize: 17, height: 1.4, fontWeight: FontWeight.w600, color: AppColors.textMain),
              ),
              const SizedBox(height: 14),
              for (final plan in SubscriptionPlanConfig.paidPlans) ...[
                _PlanCard(
                  plan: plan,
                  onBuy: () => _buyOnWhatsApp(plan),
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

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.plan, required this.onBuy});

  final SubscriptionPlanConfig plan;
  final VoidCallback onBuy;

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
          Row(
            children: [
              Expanded(
                child: Text(
                  _yearsLabel(plan),
                  style: const TextStyle(
                      fontSize: 21, fontWeight: FontWeight.bold, color: AppColors.textMain),
                ),
              ),
              Text(
                plan.priceLabel,
                style: const TextStyle(
                    fontSize: 26, fontWeight: FontWeight.bold, color: AppColors.primaryPill),
              ),
            ],
          ),
          if (plan.durationYears > 1)
            Text(
              tr('About {0} for each year', [SubscriptionPlanConfig.rupees(plan.pricePerYear)]),
              style: const TextStyle(fontSize: 16, color: AppColors.textSecondary),
            ),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0B7A4B),
              foregroundColor: Colors.white,
              minimumSize: Size.fromHeight(styled(56, 44)),
            ),
            onPressed: onBuy,
            icon: const Icon(Icons.chat_rounded, size: 24),
            label: Text(
              tr('Buy on WhatsApp'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }
}
