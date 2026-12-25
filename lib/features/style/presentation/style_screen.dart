import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_style.dart';
import '../../../core/constants/colors.dart';
import '../../../core/l10n/app_language.dart';
import 'style_options.dart';

/// Second screen on a new phone, after the language: asks for the style.
/// Shown in the elderly style itself, so everyone can read the question.
class StyleScreen extends ConsumerStatefulWidget {
  const StyleScreen({super.key});

  @override
  ConsumerState<StyleScreen> createState() => _StyleScreenState();
}

class _StyleScreenState extends ConsumerState<StyleScreen> {
  // Most owners are elderly, and those who aren't will tap the other one.
  AppStyle _selected = AppStyle.elderly;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      decoration: AppColors.backgroundGradient,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                children: [
                  Expanded(
                    child: Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
                        child: Column(
                          children: [
                            Text(
                              tr('Choose your style'),
                              textAlign: TextAlign.center,
                              style: textTheme.displaySmall,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              tr('You can change this later in Settings.'),
                              textAlign: TextAlign.center,
                              style: textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary),
                            ),
                            const SizedBox(height: 24),
                            StyleOptions(
                              selected: _selected,
                              onSelected: (style) => setState(() => _selected = style),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                    child: ElevatedButton(
                      onPressed: () => ref.read(appStyleProvider.notifier).setStyle(_selected),
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size.fromHeight(60),
                        textStyle: textTheme.titleLarge,
                      ),
                      child: Text(tr('Continue')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
