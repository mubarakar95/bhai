import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/colors.dart';
import '../../core/l10n/app_language.dart';
import '../data/web_store.dart';
import '../widgets/common.dart';

/// Logo and language choice around a card, for pages outside the menu.
class _EntryFrame extends ConsumerWidget {
  const _EntryFrame({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      decoration: AppColors.backgroundGradient,
      child: Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(children: [
                Image.asset('assets/logo.png', width: 88, height: 88),
                const SizedBox(height: 12),
                Text('Bhai App', style: Theme.of(context).textTheme.displayLarge),
                const SizedBox(height: 20),
                const LanguageRow(),
                const SizedBox(height: 20),
                Panel(
                  padding: 32,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// The languages side by side, each in its own script.
class LanguageRow extends ConsumerWidget {
  const LanguageRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => ChoiceRow<AppLanguage>(
        options: {for (final l in AppLanguage.values) l: l.nativeName},
        value: currentLanguage,
        onChanged: ref.read(appLanguageProvider.notifier).setLanguage,
      );
}

class LoadingPage extends StatelessWidget {
  const LoadingPage({super.key});

  @override
  Widget build(BuildContext context) => Container(
        decoration: AppColors.backgroundGradient,
        child: Scaffold(
          body: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const CircularProgressIndicator(color: AppColors.primary),
              const SizedBox(height: 20),
              Text(tr('Opening your records...'), style: Theme.of(context).textTheme.titleLarge),
            ]),
          ),
        ),
      );
}

class SignInPage extends ConsumerStatefulWidget {
  const SignInPage({super.key});

  @override
  ConsumerState<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends ConsumerState<SignInPage> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _hidden = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(webStoreProvider).signIn(_email.text.trim(), _password.text);
    } catch (e) {
      _error = errorText(e);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return _EntryFrame(children: [
      Text(tr('Sign in on your computer'), style: text.headlineLarge),
      const SizedBox(height: 6),
      Text(tr('Use the same email and password as in the phone app.'), style: text.bodyLarge),
      const SizedBox(height: 24),
      Form(
        key: _form,
        child: AutofillGroup(
          child: Column(children: [
            TextFormField(
              controller: _email,
              autofillHints: const [AutofillHints.username],
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(labelText: tr('Email Address'), prefixIcon: const Icon(Icons.email_outlined)),
              validator: (v) => v == null || !v.contains('@') ? tr('Invalid email') : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _password,
              autofillHints: const [AutofillHints.password],
              obscureText: _hidden,
              onFieldSubmitted: (_) => _signIn(),
              decoration: InputDecoration(
                labelText: tr('Password'),
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                suffixIcon: IconButton(
                  tooltip: _hidden ? tr('Show password') : tr('Hide password'),
                  onPressed: () => setState(() => _hidden = !_hidden),
                  icon: Icon(_hidden ? Icons.visibility_rounded : Icons.visibility_off_rounded),
                ),
              ),
              validator: (v) => v == null || v.isEmpty ? tr('Required') : null,
            ),
          ]),
        ),
      ),
      if (_error != null) ...[
        const SizedBox(height: 16),
        Text(_error!, style: text.titleMedium?.copyWith(color: AppColors.alertRed)),
      ],
      const SizedBox(height: 24),
      ElevatedButton(
        style: ElevatedButton.styleFrom(minimumSize: const Size(0, 56)),
        onPressed: _busy ? null : _signIn,
        child: Text(_busy ? tr('Checking...') : tr('Sign In')),
      ),
    ]);
  }
}

class NeedsPremiumPage extends ConsumerWidget {
  const NeedsPremiumPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(webStoreProvider);
    final text = Theme.of(context).textTheme;
    return _EntryFrame(children: [
      const Icon(Icons.workspace_premium_rounded, size: 64, color: AppColors.primary),
      const SizedBox(height: 12),
      Text(tr('The computer version is for premium members'),
          textAlign: TextAlign.center, style: text.headlineLarge),
      const SizedBox(height: 12),
      Text(tr('Your account does not have a premium plan now. You can see the plans in the phone app. Your records on the phone are not affected.'),
          textAlign: TextAlign.center, style: text.bodyLarge),
      const SizedBox(height: 8),
      Text(tr('Signed in as {0}', [store.owner?.email ?? '']),
          textAlign: TextAlign.center, style: text.bodySmall),
      const SizedBox(height: 24),
      ElevatedButton(onPressed: store.open, child: Text(tr('I have a plan. Check again'))),
      const SizedBox(height: 8),
      TextButton(onPressed: () => runAction(context, store.signOut), child: Text(tr('Log out'))),
    ]);
  }
}

class LoadFailedPage extends ConsumerWidget {
  const LoadFailedPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(webStoreProvider);
    final text = Theme.of(context).textTheme;
    return _EntryFrame(children: [
      const Icon(Icons.cloud_off_rounded, size: 64, color: AppColors.textSecondary),
      const SizedBox(height: 12),
      Text(tr('Could not reach the server. Please check your internet and try again.'),
          textAlign: TextAlign.center, style: text.titleLarge),
      const SizedBox(height: 24),
      ElevatedButton(onPressed: store.open, child: Text(tr('Try again'))),
      const SizedBox(height: 8),
      TextButton(onPressed: () => runAction(context, store.signOut), child: Text(tr('Log out'))),
    ]);
  }
}
