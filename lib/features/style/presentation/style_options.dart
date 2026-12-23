import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_style.dart';
import '../../../core/constants/colors.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/widgets/fit_text.dart';

/// Name of [style] in the chosen language.
String styleName(AppStyle style) => switch (style) {
      AppStyle.elderly => tr('Elderly style'),
      AppStyle.youth => tr('Youth style'),
    };

String _styleDetail(AppStyle style) => switch (style) {
      AppStyle.elderly => tr('Big words and big buttons'),
      AppStyle.youth => tr('Regular buttons, more on one screen'),
    };

/// The two styles, each with a small picture of its home screen.
class StyleOptions extends StatelessWidget {
  const StyleOptions({super.key, required this.selected, required this.onSelected});

  final AppStyle selected;
  final ValueChanged<AppStyle> onSelected;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final style in AppStyle.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: _StyleCard(
              style: style,
              isSelected: style == selected,
              onTap: () => onSelected(style),
            ),
          ),
      ],
    );
  }
}

class _StyleCard extends StatelessWidget {
  const _StyleCard({required this.style, required this.isSelected, required this.onTap});

  final AppStyle style;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: isSelected,
      child: Material(
        color: isSelected ? const Color(0xFFE8F0FD) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: isSelected ? AppColors.primary : AppColors.glassBorder,
            width: isSelected ? 2.5 : 1.2,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                _HomePicture(style),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FitText(styleName(style), style: textTheme.titleLarge),
                      const SizedBox(height: 4),
                      Text(
                        _styleDetail(style),
                        style: textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  isSelected ? Icons.check_circle_rounded : Icons.circle_outlined,
                  color: isSelected ? AppColors.primary : AppColors.inputBorder,
                  size: 32,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Tiny drawing of the home screen in [style].
class _HomePicture extends StatelessWidget {
  const _HomePicture(this.style);

  final AppStyle style;

  Widget _block(double height, Color color, {double radius = 4}) => Container(
        height: height,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(radius)),
      );

  Widget _row(int count, double height, Color color) => Row(
        spacing: 4,
        children: [for (var i = 0; i < count; i++) Expanded(child: _block(height, color))],
      );

  @override
  Widget build(BuildContext context) {
    final isYouth = style == AppStyle.youth;
    const soft = Color(0xFFC9DBF7);
    return ExcludeSemantics(
      child: Container(
        width: 74,
        height: 116,
        padding: EdgeInsets.all(isYouth ? 7 : 6),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.inputBorder, width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: isYouth ? 5 : 6,
          children: isYouth
              ? [
                  _row(2, 20, AppColors.primary),
                  _row(3, 14, soft),
                  _block(16, soft),
                  _block(8, soft, radius: 3),
                  _block(8, soft, radius: 3),
                  _block(8, soft, radius: 3),
                ]
              : [
                  _block(28, soft, radius: 6),
                  _block(28, soft, radius: 6),
                  _block(28, AppColors.primary, radius: 6),
                ],
        ),
      ),
    );
  }
}

/// Lets someone change the style later. The change applies on the first tap.
Future<void> showStyleSheet(BuildContext context, WidgetRef ref) async {
  final picked = await showModalBottomSheet<AppStyle>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.background,
    constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.9),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (sheetContext) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    tr('Choose your style'),
                    style: Theme.of(sheetContext).textTheme.headlineSmall,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 28),
                  tooltip: MaterialLocalizations.of(sheetContext).closeButtonTooltip,
                  onPressed: () => Navigator.pop(sheetContext),
                ),
              ],
            ),
            const SizedBox(height: 12),
            StyleOptions(
              selected: currentStyle,
              onSelected: (style) => Navigator.pop(sheetContext, style),
            ),
          ],
        ),
      ),
    ),
  );
  if (picked != null) {
    await ref.read(appStyleProvider.notifier).setStyle(picked);
  }
}
