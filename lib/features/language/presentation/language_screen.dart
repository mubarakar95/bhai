import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/colors.dart';
import '../../../core/l10n/app_language.dart';
import 'language_options.dart';

/// First screen on a new phone: asks for the language before sign in or
/// registration, so nobody has to read a language they don't know.
class LanguageScreen extends ConsumerStatefulWidget {
  const LanguageScreen({super.key});

  @override
  ConsumerState<LanguageScreen> createState() => _LanguageScreenState();
}

class _LanguageScreenState extends ConsumerState<LanguageScreen> {
  // Starts on the phone's own language when the app has it.
  AppLanguage _selected = AppLanguage.fromCode(
        WidgetsBinding.instance.platformDispatcher.locale.languageCode,
      ) ??
      AppLanguage.english;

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
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
                      child: Column(
                        children: [
                          Container(
                            width: 84,
                            height: 84,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(color: Color(0x33347AE2), blurRadius: 24, offset: Offset(0, 8)),
                              ],
                            ),
                            child: ClipOval(child: Image.asset('assets/logo.png', fit: BoxFit.cover)),
                          ),
                          const SizedBox(height: 18),
                          Text(
                            trIn(_selected, 'Choose your language'),
                            textAlign: TextAlign.center,
                            style: textTheme.displaySmall,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            trIn(_selected, 'You can change this later in Settings.'),
                            textAlign: TextAlign.center,
                            style: textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary),
                          ),
                          const SizedBox(height: 22),
                          LanguageOptions(
                            selected: _selected,
                            onSelected: (language) => setState(() => _selected = language),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                    child: SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () =>
                            ref.read(appLanguageProvider.notifier).setLanguage(_selected),
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size.fromHeight(60),
                          textStyle: textTheme.titleLarge,
                        ),
                        child: Text(trIn(_selected, 'Continue')),
                      ),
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
