import 'package:flutter/material.dart';
import '../../../core/constants/colors.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/widgets/fit_text.dart';

/// One guest who has to pay, as the home screen lists them.
typedef GuestToPay = ({String name, String place, String amount, ImageProvider? photo, VoidCallback onTap});

/// What the youth home screen shows, with money already written out.
class YouthHomeData {
  const YouthHomeData({
    required this.toReceive,
    required this.toReceiveDetail,
    required this.toReturn,
    required this.toReturnDetail,
    required this.guestsToPay,
    required this.guests,
    required this.properties,
    required this.occupiedBeds,
    required this.totalBeds,
    required this.month,
    required this.cameIn,
    required this.left,
  });

  final String toReceive;
  final String toReceiveDetail;
  final String toReturn;
  final String toReturnDetail;

  /// Highest amount first.
  final List<GuestToPay> guestsToPay;
  final int guests;
  final int properties;
  final int occupiedBeds;
  final int totalBeds;
  final String month;
  final int cameIn;
  final int left;
}

/// Home screen of the youth style: money, shortcuts, beds and who has to pay,
/// all without much scrolling.
class YouthHome extends StatelessWidget {
  const YouthHome({
    super.key,
    required this.data,
    required this.onToReceive,
    required this.onToReturn,
    required this.onAddGuest,
    required this.onAddProperty,
    required this.onReport,
    required this.onGuests,
    required this.onProperties,
  });

  final YouthHomeData data;
  final VoidCallback onToReceive;
  final VoidCallback onToReturn;
  final VoidCallback onAddGuest;
  final VoidCallback onAddProperty;
  final VoidCallback onReport;
  final VoidCallback onGuests;
  final VoidCallback onProperties;

  static const _guestsListed = 4;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _MoneyCard(data: data, onToReceive: onToReceive, onToReturn: onToReturn),
        const SizedBox(height: 14),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              _Shortcut(icon: Icons.person_add_rounded, label: tr('Add guest'), onTap: onAddGuest),
              _Shortcut(icon: Icons.add_home_work_rounded, label: tr('Add property'), onTap: onAddProperty),
              _Shortcut(icon: Icons.picture_as_pdf_rounded, label: tr('Report'), onTap: onReport),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _OverviewCard(data: data, onGuests: onGuests, onProperties: onProperties),
        if (data.guestsToPay.isNotEmpty) ...[
          const SizedBox(height: 14),
          _guestsToPay(context),
        ],
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _guestsToPay(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final listed = data.guestsToPay.take(_guestsListed).toList();
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 4, 0),
            child: Row(
              children: [
                Expanded(child: Text(tr('To collect'), style: textTheme.titleMedium)),
                TextButton(onPressed: onToReceive, child: Text(tr('See all'))),
              ],
            ),
          ),
          for (final (i, guest) in listed.indexed) ...[
            if (i > 0) const Divider(height: 1, indent: 64),
            InkWell(
              onTap: guest.onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 19,
                      backgroundColor: AppColors.gradientStart,
                      // In front of the icon, which stays when the photo can't be loaded.
                      foregroundImage: guest.photo,
                      onForegroundImageError: guest.photo == null ? null : (_, _) {},
                      child: const Icon(Icons.person_rounded, color: AppColors.primary, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(guest.name,
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: textTheme.titleSmall),
                          if (guest.place.isNotEmpty)
                            Text(guest.place,
                                maxLines: 1, overflow: TextOverflow.ellipsis, style: textTheme.bodySmall),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      guest.amount,
                      style: textTheme.titleMedium?.copyWith(
                        color: AppColors.verifiedGreen,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          side: const BorderSide(color: AppColors.glassBorder),
          borderRadius: BorderRadius.circular(16),
        ),
        clipBehavior: Clip.antiAlias,
        child: onTap == null ? child : InkWell(onTap: onTap, child: child),
      );
}

/// Blue card with both amounts side by side. Each half opens its own list.
class _MoneyCard extends StatelessWidget {
  const _MoneyCard({required this.data, required this.onToReceive, required this.onToReturn});

  final YouthHomeData data;
  final VoidCallback onToReceive;
  final VoidCallback onToReturn;

  Widget _half(BuildContext context, IconData icon, String label, String amount, String detail, VoidCallback onTap) {
    final textTheme = Theme.of(context).textTheme;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, color: Colors.white, size: 18),
                  const SizedBox(width: 6),
                  Expanded(
                    // Same height in both halves, however much the words had to shrink.
                    child: SizedBox(
                      height: MediaQuery.textScalerOf(context).scale(24),
                      child: FitText(label, style: textTheme.labelLarge?.copyWith(color: Colors.white)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              FitText(
                amount,
                style: textTheme.displayMedium?.copyWith(
                  color: Colors.white,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 2),
              Text(detail, style: textTheme.bodySmall?.copyWith(color: Colors.white)),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.primary, Color(0xFF3B3FB6)],
          ),
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _half(context, Icons.south_west_rounded, tr('To collect'), data.toReceive, data.toReceiveDetail,
                  onToReceive),
              const VerticalDivider(width: 1, indent: 14, endIndent: 14, color: Colors.white38),
              _half(context, Icons.north_east_rounded, tr('To return'), data.toReturn, data.toReturnDetail,
                  onToReturn),
            ],
          ),
        ),
      ),
    );
  }
}

class _Shortcut extends StatelessWidget {
  const _Shortcut({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Semantics(
        button: true,
        child: _Card(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
            child: Column(
              children: [
                Icon(icon, color: AppColors.primary, size: 24),
                const SizedBox(height: 6),
                Text(label, textAlign: TextAlign.center, style: Theme.of(context).textTheme.labelLarge),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Beds as a ring, with guests, properties and this month's movement beside it.
class _OverviewCard extends StatelessWidget {
  const _OverviewCard({required this.data, required this.onGuests, required this.onProperties});

  final YouthHomeData data;
  final VoidCallback onGuests;
  final VoidCallback onProperties;

  Widget _line(BuildContext context, IconData icon, String label, int count, VoidCallback onTap) {
    final textTheme = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            Icon(icon, color: AppColors.primary, size: 20),
            const SizedBox(width: 10),
            Expanded(child: FitText(label, style: textTheme.bodyMedium)),
            const SizedBox(width: 8),
            Text('$count', style: textTheme.titleMedium),
            const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted, size: 20),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final total = data.totalBeds;
    final empty = total > data.occupiedBeds ? total - data.occupiedBeds : 0;
    return _Card(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            child: Row(
              children: [
                InkWell(
                  onTap: onProperties,
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    // Room for the longest Tamil word at the chosen text size.
                    width: MediaQuery.textScalerOf(context).scale(112).clamp(100, 140),
                    child: Column(
                      children: [
                        SizedBox.square(
                          dimension: 74,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              CircularProgressIndicator(
                                value: total == 0 ? 0 : (data.occupiedBeds / total).clamp(0.0, 1.0),
                                strokeWidth: 8,
                                strokeCap: StrokeCap.round,
                                backgroundColor: AppColors.primary.withValues(alpha: 0.14),
                                color: AppColors.primary,
                              ),
                              Padding(
                                padding: const EdgeInsets.all(14),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text('${data.occupiedBeds}/$total', style: textTheme.titleLarge),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          total == 0
                              ? tr('No beds added yet')
                              : empty == 0
                                  ? tr('All beds are full')
                                  : empty == 1
                                      ? tr('1 bed is empty')
                                      : tr('{0} beds are empty', [empty]),
                          textAlign: TextAlign.center,
                          style: textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    children: [
                      _line(context, Icons.people_alt_rounded, tr('Guests now'), data.guests, onGuests),
                      const Divider(height: 1),
                      _line(context, Icons.business_rounded, tr('Properties'), data.properties, onProperties),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: double.infinity,
            color: AppColors.neutralPill,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Text(
              tr('{0}: {1} came, {2} left', [data.month, data.cameIn, data.left]),
              style: textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}
