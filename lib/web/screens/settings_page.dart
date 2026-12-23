import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_language.dart';
import '../../core/providers/app_providers.dart' show hidePdfLogoProvider, textScaleFactorProvider;
import '../../core/utils/phone_helper.dart';
import '../data/web_store.dart';
import '../widgets/common.dart';
import 'entry_pages.dart';

class WebSettingsPage extends ConsumerStatefulWidget {
  const WebSettingsPage({super.key});

  @override
  ConsumerState<WebSettingsPage> createState() => _WebSettingsPageState();
}

class _WebSettingsPageState extends ConsumerState<WebSettingsPage> {
  final _form = GlobalKey<FormState>();
  late final _owner = ref.read(webStoreProvider).owner;
  late final _name = TextEditingController(text: _owner?.fullName);
  late final _business = TextEditingController(text: _owner?.businessName);
  late final _address = TextEditingController(text: _owner?.businessAddress);
  late final _mobile = TextEditingController(text: _owner?.mobileNo);
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _business, _address, _mobile]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    await runAction(
      context,
      () => ref.read(webStoreProvider).updateProfile({
        'full_name': _name.text.trim(),
        'business_name': _business.text.trim(),
        'business_address': _address.text.trim(),
        'mobile_no': PhoneHelper.cleanPhoneNumber(_mobile.text),
      }),
      done: tr('Owner profile details updated!'),
    );
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final owner = ref.watch(webStoreProvider).owner;
    final scale = ref.watch(textScaleFactorProvider);
    final text = Theme.of(context).textTheme;
    return WebPage(title: tr('Settings'), children: [
      Panel(
        title: tr('Text size'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('Choose the size that is easy for you to read.'), style: text.bodyLarge),
          const SizedBox(height: 16),
          ChoiceRow<double>(
            options: {0.85: tr('Small'), 1.0: tr('Medium'), 1.15: tr('Large'), 1.3: tr('Extra large')},
            value: scale,
            onChanged: ref.read(textScaleFactorProvider.notifier).setScale,
          ),
        ]),
      ),
      Panel(
        title: tr('Language'),
        child: const Align(alignment: Alignment.centerLeft, child: LanguageRow()),
      ),
      Panel(
        title: tr('Reports'),
        child: SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('PDFs without our logo'), style: text.titleMedium),
          subtitle: Text(tr('Hide the Bhai App logo on your reports.'), style: text.bodyLarge),
          value: ref.watch(hidePdfLogoProvider),
          onChanged: ref.read(hidePdfLogoProvider.notifier).set,
        ),
      ),
      Panel(
        title: tr('Your details'),
        child: Form(
          key: _form,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            FieldGrid([
              AppField(_name, tr('Full Name *'), validator: notEmpty),
              AppField(_business, tr('Business / PG Name')),
              AppField(_mobile, tr('Mobile Number *'), validator: PhoneHelper.validateMobileNumber),
              AppField(_address, tr('Business / Official Address'),
                  lines: 3, helper: tr('Appears in PDF police reports and receipts')),
            ]),
            const SizedBox(height: 20),
            ElevatedButton(onPressed: _busy ? null : _save, child: Text(_busy ? tr('Saving...') : tr('Save changes'))),
          ]),
        ),
      ),
      if (owner?.planExpiresAt != null)
        Panel(
          title: tr('Your plan'),
          child: Text(tr('Premium until {0}. You can renew it in the phone app.', [shortDate(owner!.planExpiresAt!.toLocal())]),
              style: text.bodyLarge),
        ),
    ]);
  }
}
