import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/colors.dart';
import '../../core/l10n/app_language.dart';
import '../../core/models/models.dart';
import '../data/web_store.dart';
import '../widgets/common.dart';
import '../widgets/shell.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(webStoreProvider);
    final active = store.activeStays;
    final unpaid = active.where((s) => store.billing(s).pendingAmount > 0).toList()
      ..sort((a, b) => store.billing(b).pendingAmount.compareTo(store.billing(a).pendingAmount));
    final total = unpaid.fold(0.0, (sum, s) => sum + store.billing(s).pendingAmount);
    final free = store.rooms.fold(0, (sum, r) => sum + store.freeBeds(r));
    final firstName = (store.owner?.fullName ?? '').trim().split(' ').first;
    String guests(int n) => n == 1 ? tr('1 guest') : tr('{0} guests', [n]);

    return WebPage(
      title: firstName.isEmpty ? tr('Home') : tr('Hello, {0}', [firstName]),
      children: [
        LayoutBuilder(builder: (context, size) {
          final width = size.maxWidth < 760 ? size.maxWidth : (size.maxWidth - 40) / 3;
          return Wrap(spacing: 20, runSpacing: 20, children: [
            for (final tile in [
              _Tile(
                  icon: Icons.payments_rounded,
                  color: AppColors.alertRed,
                  label: tr('Guests have to pay you'),
                  value: money(total),
                  note: unpaid.isEmpty ? tr('Nobody has to pay now') : guests(unpaid.length),
                  path: '/payments'),
              _Tile(
                  icon: Icons.people_alt_rounded,
                  color: AppColors.primary,
                  label: tr('Guests now'),
                  value: '${active.length}',
                  note: tr('Click to see everyone'),
                  path: '/guests'),
              _Tile(
                  icon: Icons.single_bed_rounded,
                  color: AppColors.verifiedGreen,
                  label: tr('Empty beds'),
                  value: '$free',
                  note: tr('Click to see the rooms'),
                  path: '/properties'),
            ])
              SizedBox(width: width, child: tile),
          ]);
        }),
        const SizedBox(height: 24),
        if (store.properties.isEmpty)
          Panel(
            child: Column(children: [
              EmptyNote(tr('Start by adding your property and its rooms.')),
              ElevatedButton(
                  onPressed: () => openSection(context, '/properties'), child: Text(tr('Add New Property'))),
            ]),
          )
        else
          Panel(
            title: tr('Who has to pay'),
            trailing: unpaid.length > 8
                ? TextButton(onPressed: () => openSection(context, '/payments'), child: Text(tr('See all')))
                : null,
            padding: 0,
            child: Padding(
              padding: const EdgeInsets.only(top: 16),
              child: UnpaidTable(unpaid.take(8).toList()),
            ),
          ),
      ],
    );
  }
}

/// Stays with money owed; a row opens the guest.
class UnpaidTable extends ConsumerWidget {
  const UnpaidTable(this.stays, {super.key});

  final List<Stay> stays;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(webStoreProvider);
    return WebTable(
      empty: tr('Nobody has to pay now'),
      columns: [
        TableColumnSpec(tr('Guest'), flex: 4),
        TableColumnSpec(tr('Room'), flex: 3),
        TableColumnSpec(tr('Checked in')),
        TableColumnSpec(tr('Has to pay'), right: true),
      ],
      rowCount: stays.length,
      onOpen: (i) => Navigator.pushNamed(context, '/guests/${stays[i].id}'),
      row: (i) {
        final s = stays[i];
        return [
          PersonCell(s.person),
          Text('${store.room(s.roomId)?.roomNumber ?? ''} • ${store.property(s.propertyId)?.name ?? ''}'),
          Text(shortDate(s.checkInDate)),
          balanceText(store.billing(s)),
        ];
      },
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.icon, required this.color, required this.label, required this.value, required this.note, required this.path});

  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final String note;
  final String path;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20), side: const BorderSide(color: AppColors.glassBorder)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openSection(context, path),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(icon, color: color, size: 30),
              const SizedBox(width: 12),
              Expanded(child: Text(label, style: text.titleMedium)),
            ]),
            const SizedBox(height: 14),
            Text(value, style: text.displayLarge?.copyWith(color: color, fontSize: 38)),
            const SizedBox(height: 4),
            Text(note, style: text.bodyMedium?.copyWith(color: AppColors.textSecondary)),
          ]),
        ),
      ),
    );
  }
}
