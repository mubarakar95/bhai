import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/constants/app_style.dart';
import '../../../core/constants/colors.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/models/subscription_plan.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/utils/phone_helper.dart';
import 'plan_card.dart';

/// Payments are taken on this WhatsApp number until the payment gateway is ready.
const _whatsAppNumber = '919656399452';

/// The plans, bought by sending a WhatsApp message. The Bhai App team takes the payment and
/// then switches the plan on, which only the server can do.
///
/// Must never be in the iPhone app: use it only behind `isIPhoneApp`. Its texts are in
/// whatsapp_payment_texts.dart for the same reason.
class WhatsAppPlans extends ConsumerWidget {
  const WhatsAppPlans({super.key});

  /// Opens WhatsApp with a message about [plan] ready to send. The request is also kept
  /// on the server, for the Bhai App team's list of who asked.
  Future<void> _buy(BuildContext context, WidgetRef ref, SubscriptionPlanConfig plan) async {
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
      '📅 ${tr('Plan')}: ${yearsLabel(plan)}',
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
    if (opened || !context.mounted) return;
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
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          tr('Choose a plan. WhatsApp opens with a message ready for you. Just press send. Premium starts after we get your payment.'),
          style: const TextStyle(
              fontSize: 17, height: 1.4, fontWeight: FontWeight.w600, color: AppColors.textMain),
        ),
        const SizedBox(height: 14),
        for (final plan in SubscriptionPlanConfig.paidPlans) ...[
          PlanCard(
            plan: plan,
            price: plan.priceLabel,
            pricePerYear: SubscriptionPlanConfig.rupees(plan.pricePerYear),
            buyLabel: tr('Buy on WhatsApp'),
            buyIcon: Icons.chat_rounded,
            onBuy: () => _buy(context, ref, plan),
            newEnd: SubscriptionPlanConfig.endAfterBuying(plan, ref.watch(authProvider).value),
          ),
          const SizedBox(height: 14),
        ],
      ],
    );
  }
}
