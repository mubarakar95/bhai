import 'package:flutter/material.dart';
import '../../features/plans/presentation/premium_plans_screen.dart';
import '../constants/colors.dart';
import '../l10n/app_language.dart';
import '../models/models.dart';
import '../models/subscription_plan.dart';
import '../constants/app_style.dart';

/// Tells a free owner, after something was saved, that it is only on this phone.
/// Does nothing on a premium plan.
///
/// Takes the navigator because the screen that did the saving is usually closed by then.
Future<void> remindFreeOwner(NavigatorState navigator, Owner? owner) async {
  if (owner == null || !SubscriptionPlanConfig.isFreeTier(owner)) return;
  await showPlanNotice(
    navigator,
    icon: Icons.phone_android_rounded,
    title: tr('Saved only on this phone'),
    message: tr('If this phone is lost or broken, your records are lost too. With Premium, they are also saved online.'),
  );
}

/// A message with a large way to the plans and an equally large way to carry on.
Future<void> showPlanNotice(
  NavigatorState navigator, {
  required IconData icon,
  required String title,
  required String message,
}) async {
  final seePlans = await showDialog<bool>(
    context: navigator.context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(styled(24, 14))),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      icon: Icon(icon, size: 48, color: const Color(0xFFB45309)),
      title: Text(
        title,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold, color: AppColors.textMain),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, height: 1.4, color: AppColors.textMain),
            ),
            SizedBox(height: styled(20, 14)),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryPill,
                foregroundColor: Colors.white,
                minimumSize: Size.fromHeight(styled(54, 44)),
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(
                tr('See Premium plans'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.textMain,
                minimumSize: Size.fromHeight(styled(54, 44)),
              ),
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(
                tr('Continue'),
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  if (seePlans == true && navigator.mounted) {
    navigator.push(MaterialPageRoute(builder: (_) => const PremiumPlansScreen()));
  }
}
