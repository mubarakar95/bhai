import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_language.dart';
import '../../core/models/models.dart';
import '../data/web_store.dart';
import 'common.dart';

/// Choose a property, then a room in it that has an empty bed.
class RoomChoice extends ConsumerStatefulWidget {
  const RoomChoice({super.key, this.propertyId, required this.room, this.except, required this.onChanged});

  final String? propertyId;
  final Room? room;

  /// The room the guest is in now.
  final String? except;
  final ValueChanged<Room?> onChanged;

  @override
  ConsumerState<RoomChoice> createState() => _RoomChoiceState();
}

class _RoomChoiceState extends ConsumerState<RoomChoice> {
  late String? _property = widget.room?.propertyId ?? widget.propertyId;

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(webStoreProvider);
    final property = _property ?? (store.properties.length == 1 ? store.properties.first.id : null);
    final rooms = property == null
        ? const <Room>[]
        : store.roomsOf(property).where((r) => r.id != widget.except && store.freeBeds(r) > 0).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ChoiceField<String>(
        label: tr('Property *'),
        value: property,
        options: {for (final p in store.properties) p.id: p.name},
        validator: (v) => v == null ? tr('Required') : null,
        onChanged: (v) {
          setState(() => _property = v);
          widget.onChanged(null);
        },
      ),
      const SizedBox(height: 16),
      if (property != null && rooms.isEmpty)
        Text(tr('No empty beds in this property.'), style: Theme.of(context).textTheme.titleMedium),
      ChoiceField<String>(
        label: tr('Room *'),
        value: widget.room?.id,
        options: {
          for (final r in rooms)
            r.id: '${r.roomNumber} • ${tr('{0} of {1} filled', [store.occupancy(r.id), r.capacity])}'
                ' • ${rateText(roomRate(r, billingTypeOf(r)), billingTypeOf(r))}',
        },
        validator: (v) => v == null ? tr('Please select a room') : null,
        onChanged: (id) => widget.onChanged(store.room(id)),
      ),
    ]);
  }
}
