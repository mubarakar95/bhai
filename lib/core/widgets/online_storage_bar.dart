import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/plans/presentation/premium_plans_screen.dart';
import '../constants/app_style.dart';
import '../l10n/app_language.dart';
import '../models/subscription_plan.dart';
import '../providers/app_providers.dart';

/// Strip above the menu saying that records are not saved online, or will soon stop
/// being. Tapping it opens the plans. Takes no space for other owners.
class OnlineStorageBar extends ConsumerWidget {
  const OnlineStorageBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final owner = ref.watch(authProvider).value;
    if (owner == null) return const SizedBox.shrink();
    final isFree = SubscriptionPlanConfig.isFreeTier(owner);
    final daysLeft = SubscriptionPlanConfig.daysUntilPlanEnds(owner);
    if (!isFree && daysLeft == null) return const SizedBox.shrink();

    const ink = Color(0xFF7C2D12);
    return Semantics(
      button: true,
      child: Material(
        color: const Color(0xFFFEF3C7),
        child: InkWell(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const PremiumPlansScreen()),
          ),
          child: Container(
            constraints: BoxConstraints(minHeight: styled(52, 44)),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: Color(0xFFF59E0B))),
            ),
            child: Row(
              children: [
                Icon(isFree ? Icons.cloud_off_rounded : Icons.schedule_rounded, color: ink, size: styled(26, 20)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    isFree
                        ? tr('Your data is not being saved online')
                        : tr('Days left for online saving: {0}', [daysLeft]),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: ink),
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.info_rounded, color: ink, size: styled(28, 20)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
