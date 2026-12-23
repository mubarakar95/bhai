import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/colors.dart';
import '../../core/l10n/app_language.dart';
import '../data/web_store.dart';
import 'common.dart';

enum WebSection {
  home('/', Icons.home_rounded),
  guests('/guests', Icons.people_alt_rounded),
  properties('/properties', Icons.business_rounded),
  payments('/payments', Icons.payments_rounded),
  blacklist('/blacklist', Icons.gpp_bad_rounded),
  reports('/reports', Icons.description_rounded),
  settings('/settings', Icons.tune_rounded);

  const WebSection(this.path, this.icon);
  final String path;
  final IconData icon;

  String get label => switch (this) {
        home => tr('Home'),
        guests => tr('Guests'),
        properties => tr('Properties'),
        payments => tr('Payments'),
        blacklist => tr('Blacklist'),
        reports => tr('Reports'),
        settings => tr('Settings'),
      };
}

/// Opens a page from the menu. The browser's back button then leads to Home.
void openSection(BuildContext context, String path) {
  final navigator = Navigator.of(context)..popUntil((route) => route.isFirst);
  if (path != '/') navigator.pushNamed(path);
}

/// The menu on the left with the page beside it. In a narrow window the menu
/// is behind a button.
class WebShell extends StatelessWidget {
  const WebShell({super.key, required this.section, required this.child});

  final WebSection section;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, size) {
      final wide = size.maxWidth >= 1000;
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: wide ? null : AppBar(backgroundColor: Colors.white, title: Text(section.label)),
        drawer: wide ? null : Drawer(width: 280, backgroundColor: Colors.white, child: _Menu(section)),
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (wide) SizedBox(width: 270, child: Material(color: Colors.white, child: _Menu(section))),
            if (wide) const VerticalDivider(width: 1),
            Expanded(child: SelectionArea(child: child)),
          ],
        ),
      );
    });
  }
}

class _Menu extends ConsumerWidget {
  const _Menu(this.section);

  final WebSection section;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(webStoreProvider);
    final text = Theme.of(context).textTheme;
    final business = store.owner?.businessName?.trim() ?? '';
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(children: [
          Image.asset('assets/logo.png', width: 48, height: 48),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Bhai App', style: text.titleLarge),
              Text(business.isEmpty ? store.owner?.fullName ?? '' : business,
                  style: text.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
            ]),
          ),
        ]),
        const SizedBox(height: 20),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(minimumSize: const Size(0, 56)),
          onPressed: () => openSection(context, '/add-guest'),
          icon: const Icon(Icons.person_add_alt_1_rounded),
          label: Text(tr('Add new guest'), textAlign: TextAlign.center),
        ),
        const SizedBox(height: 16),
        for (final s in WebSection.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: ListTile(
              selected: s == section,
              selectedTileColor: AppColors.gradientStart,
              selectedColor: AppColors.primary,
              textColor: AppColors.textMain,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              minTileHeight: 54,
              leading: Icon(s.icon, size: 26),
              title: Text(s.label, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              onTap: () => openSection(context, s.path),
            ),
          ),
        const Divider(height: 28),
        const _SavedOnline(),
        const SizedBox(height: 8),
        TextButton.icon(
          style: TextButton.styleFrom(alignment: Alignment.centerLeft, foregroundColor: AppColors.textSecondary),
          onPressed: () => runAction(context, store.signOut),
          icon: const Icon(Icons.logout_rounded),
          label: Text(tr('Log out')),
        ),
      ],
    );
  }
}

class _SavedOnline extends ConsumerStatefulWidget {
  const _SavedOnline();

  @override
  ConsumerState<_SavedOnline> createState() => _SavedOnlineState();
}

class _SavedOnlineState extends ConsumerState<_SavedOnline> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(webStoreProvider);
    final at = store.updatedAt;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const SizedBox(width: 12),
        const Icon(Icons.cloud_done_rounded, color: AppColors.verifiedGreen, size: 22),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            at == null ? tr('Saved online') : tr('Saved online. Updated at {0}', [trDate('h:mm a', at)]),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ]),
      const SizedBox(height: 4),
      TextButton.icon(
        onPressed: _busy
            ? null
            : () async {
                setState(() => _busy = true);
                await runAction(context, store.reload);
                if (mounted) setState(() => _busy = false);
              },
        icon: const Icon(Icons.refresh_rounded),
        label: Text(_busy ? tr('Updating...') : tr('Update now')),
      ),
    ]);
  }
}
