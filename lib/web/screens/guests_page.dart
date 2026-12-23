import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_language.dart';
import '../../core/models/models.dart';
import '../data/web_store.dart';
import '../widgets/common.dart';
import '../widgets/shell.dart';

class GuestsPage extends ConsumerStatefulWidget {
  const GuestsPage({super.key});

  @override
  ConsumerState<GuestsPage> createState() => _GuestsPageState();
}

class _GuestsPageState extends ConsumerState<GuestsPage> {
  String _search = '';
  String _status = 'active';
  String _property = '';

  bool _matches(Stay s, WebStore store) {
    if (_status.isNotEmpty && s.status != _status) return false;
    if (_property.isNotEmpty && s.propertyId != _property) return false;
    final words = _search.trim().toLowerCase();
    if (words.isEmpty) return true;
    final p = s.person;
    return [
      p?.name ?? '',
      p?.mobileNo ?? '',
      p?.aadhaarNo ?? '',
      store.room(s.roomId)?.roomNumber ?? '',
    ].any((field) => field.toLowerCase().contains(words));
  }

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(webStoreProvider);
    final stays = store.stays.where((s) => _matches(s, store)).toList();
    return WebPage(
      title: tr('Guests'),
      actions: [
        ElevatedButton.icon(
          onPressed: () => openSection(context, '/add-guest'),
          icon: const Icon(Icons.person_add_alt_1_rounded),
          label: Text(tr('Add new guest')),
        ),
      ],
      children: [
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            FieldGrid([
              TextField(
                onChanged: (v) => setState(() => _search = v),
                decoration: InputDecoration(
                    labelText: tr('Search name, mobile, Aadhaar or room'),
                    prefixIcon: const Icon(Icons.search_rounded)),
              ),
              ChoiceField<String>(
                label: tr('Property'),
                value: _property,
                options: {'': tr('All properties'), for (final p in store.properties) p.id: p.name},
                onChanged: (v) => setState(() => _property = v),
              ),
            ]),
            const SizedBox(height: 16),
            ChoiceRow<String>(
              options: {'active': tr('Staying now'), 'checked_out': tr('Left'), '': tr('All Guests')},
              value: _status,
              onChanged: (v) => setState(() => _status = v),
            ),
          ]),
        ),
        Panel(
          padding: 0,
          child: StayTable(stays, key: ValueKey((_search, _status, _property)), empty: tr('No guests found')),
        ),
      ],
    );
  }
}

class StayTable extends ConsumerWidget {
  const StayTable(this.stays, {super.key, required this.empty});

  final List<Stay> stays;
  final String empty;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(webStoreProvider);
    return WebTable(
      empty: empty,
      columns: [
        TableColumnSpec(tr('Guest'), flex: 4),
        TableColumnSpec(tr('Room'), flex: 3),
        TableColumnSpec(tr('Checked in')),
        TableColumnSpec(tr('Status'), flex: 3),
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
          stayPill(s),
          balanceText(store.billing(s)),
        ];
      },
    );
  }
}
