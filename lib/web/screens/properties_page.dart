import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/colors.dart';
import '../../core/constants/indian_states.dart';
import '../../core/l10n/app_language.dart';
import '../../core/models/models.dart';
import '../data/web_store.dart';
import '../widgets/common.dart';
import '../widgets/shell.dart';
import 'guests_page.dart';

class PropertiesPage extends ConsumerWidget {
  const PropertiesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(webStoreProvider);
    return WebPage(
      title: tr('Properties'),
      actions: [
        ElevatedButton.icon(
          onPressed: () => showDialog<void>(
              context: context, barrierDismissible: false, builder: (_) => const _PropertyWindow(null)),
          icon: const Icon(Icons.add_business_rounded),
          label: Text(tr('Add New Property')),
        ),
      ],
      children: [
        Panel(
          padding: 0,
          child: WebTable(
            empty: tr('Start by adding your property and its rooms.'),
            columns: [
              TableColumnSpec(tr('Property'), flex: 5),
              TableColumnSpec(tr('Rooms')),
              TableColumnSpec(tr('Guests now')),
              TableColumnSpec(tr('Empty beds')),
            ],
            rowCount: store.properties.length,
            onOpen: (i) => Navigator.pushNamed(context, '/properties/${store.properties[i].id}'),
            row: (i) {
              final p = store.properties[i];
              final rooms = store.roomsOf(p.id);
              final text = Theme.of(context).textTheme;
              final free = rooms.fold(0, (sum, r) => sum + store.freeBeds(r));
              return [
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.name, style: text.titleLarge),
                  Text('${trCode(p.propertyType)} • ${p.city}', style: text.bodySmall),
                ]),
                Text('${rooms.length}', style: text.titleMedium),
                Text('${rooms.fold(0, (sum, r) => sum + store.occupancy(r.id))}', style: text.titleMedium),
                free > 0 ? Pill.good('$free') : Pill('$free'),
              ];
            },
          ),
        ),
      ],
    );
  }
}

class PropertyPage extends ConsumerWidget {
  const PropertyPage(this.propertyId, {super.key});

  final String propertyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(webStoreProvider);
    final p = store.property(propertyId);
    if (p == null) {
      return WebPage(title: tr('Properties'), back: true, children: [
        Panel(child: EmptyNote(tr('This property was not found.'))),
      ]);
    }
    final rooms = store.roomsOf(p.id);
    final text = Theme.of(context).textTheme;
    void open(Widget window) => showDialog<void>(context: context, barrierDismissible: false, builder: (_) => window);
    return WebPage(
      title: p.name,
      back: true,
      actions: [
        OutlinedButton.icon(
            onPressed: () => open(_PropertyWindow(p)),
            icon: const Icon(Icons.edit_rounded),
            label: Text(tr('Edit'))),
        OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.alertRed),
            onPressed: () => _delete(context, store, p),
            icon: const Icon(Icons.delete_rounded),
            label: Text(tr('Delete'))),
        ElevatedButton.icon(
            onPressed: () => open(_RoomWindow(p.id, null)),
            icon: const Icon(Icons.add_rounded),
            label: Text(tr('Add Room'))),
      ],
      children: [
        Text('${p.address}, ${p.city}, ${p.state} - ${p.pincode}${p.contactNo.isEmpty ? '' : ' • ${p.contactNo}'}',
            style: text.bodyLarge),
        const SizedBox(height: 20),
        if (rooms.isEmpty)
          Panel(child: EmptyNote(tr('No rooms registered yet')))
        else
          LayoutBuilder(builder: (context, size) {
            final perRow = (size.maxWidth / 340).floor().clamp(1, 3);
            final width = (size.maxWidth - 20 * (perRow - 1)) / perRow;
            return Wrap(spacing: 20, runSpacing: 20, children: [
              for (final r in rooms)
                SizedBox(width: width, child: _RoomCard(r, onEdit: () => open(_RoomWindow(p.id, r)))),
            ]);
          }),
        const SizedBox(height: 24),
        Panel(
          title: tr('Guests staying here'),
          padding: 0,
          child: Padding(
            padding: const EdgeInsets.only(top: 16),
            child: StayTable(store.activeStays.where((s) => s.propertyId == p.id).toList(),
                empty: tr('Nobody is staying here now')),
          ),
        ),
      ],
    );
  }

  Future<void> _delete(BuildContext context, WebStore store, Property p) async {
    final active = store.activeStays.where((s) => s.propertyId == p.id).length;
    if (active > 0) {
      showMessage(context, errorText(const RoomOccupiedException()), isError: true);
      return;
    }
    final yes = await confirm(context,
        title: tr('Delete Property?'),
        text: tr(
            'Are you sure you want to delete "{0}"?\n\nThis will remove all associated rooms and past check-in records under this property. This action cannot be undone.',
            [p.name]),
        action: tr('Delete property'));
    if (!yes || !context.mounted) return;
    final navigator = Navigator.of(context);
    final ok = await runAction(context, () => store.deleteProperty(p.id),
        done: tr('Property "{0}" deleted successfully.', [p.name]));
    if (ok) navigator.pop();
  }
}

class _RoomCard extends ConsumerWidget {
  const _RoomCard(this.room, {required this.onEdit});

  final Room room;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(webStoreProvider);
    final text = Theme.of(context).textTheme;
    final filled = store.occupancy(room.id);
    final free = store.freeBeds(room);
    final type = billingTypeOf(room);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.glassBorder)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(tr('Room {0}', [room.roomNumber]), style: text.headlineSmall)),
          IconButton(tooltip: tr('Edit Room'), onPressed: onEdit, icon: const Icon(Icons.edit_rounded)),
          IconButton(
              tooltip: tr('Delete Room'),
              onPressed: () => _delete(context, store),
              icon: const Icon(Icons.delete_outline_rounded)),
        ]),
        Text(rateText(roomRate(room, type), type), style: text.bodyLarge),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          free > 0
              ? Pill.good(free == 1 ? tr('1 bed is empty') : tr('{0} beds are empty', [free]))
              : Pill(tr('Full')),
          Text(tr('{0} of {1} filled', [filled, room.capacity]), style: text.bodyMedium),
        ]),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 48)),
          onPressed: free > 0 ? () => openSection(context, '/add-guest?room=${room.id}') : null,
          icon: const Icon(Icons.person_add_alt_1_rounded),
          label: Text(tr('Add Guest')),
        ),
      ]),
    );
  }

  Future<void> _delete(BuildContext context, WebStore store) async {
    if (store.occupancy(room.id) > 0) {
      showMessage(context, errorText(const RoomOccupiedException()), isError: true);
      return;
    }
    final past = store.stays.where((s) => s.roomId == room.id).length;
    final question = tr('Are you sure you want to delete "{0}"? This action cannot be undone.', [room.roomNumber]);
    final yes = await confirm(context,
        title: tr('Delete Room?'),
        text: past == 0
            ? question
            : '$question\n\n${tr('The records of {0} past stays in this room, with their payments, will also be deleted.', [past])}',
        action: tr('Delete room'));
    if (!yes || !context.mounted) return;
    await runAction(context, () => store.deleteRoom(room.id), done: tr('"{0}" removed.', [room.roomNumber]));
  }
}

class _PropertyWindow extends ConsumerStatefulWidget {
  const _PropertyWindow(this.property);

  final Property? property;

  @override
  ConsumerState<_PropertyWindow> createState() => _PropertyWindowState();
}

class _PropertyWindowState extends ConsumerState<_PropertyWindow> {
  late final _p = widget.property;
  late final _name = TextEditingController(text: _p?.name);
  late final _address = TextEditingController(text: _p?.address);
  late final _city = TextEditingController(text: _p?.city);
  late final _pincode = TextEditingController(text: _p?.pincode);
  late final _contact = TextEditingController(text: _p?.contactNo);
  late String _state = _p?.state ?? 'Kerala';
  late String _type = _p?.propertyType ?? 'PG';

  @override
  void dispose() {
    for (final c in [_name, _address, _city, _pincode, _contact]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FormWindow(
        width: 760,
        title: _p == null ? tr('Add New Property') : tr('Edit Property Details'),
        action: _p == null ? tr('Save property') : tr('Save changes'),
        onSave: () async {
          await ref.read(webStoreProvider).saveProperty(Property(
                id: _p?.id ?? '',
                ownerId: _p?.ownerId ?? '',
                name: _name.text.trim(),
                address: _address.text.trim(),
                city: _city.text.trim(),
                state: _state,
                pincode: _pincode.text.trim(),
                geoLatitude: _p?.geoLatitude,
                geoLongitude: _p?.geoLongitude,
                propertyType: _type,
                contactNo: digits(_contact.text),
                photos: _p?.photos ?? [],
                createdAt: _p?.createdAt ?? DateTime.now(),
              ));
          return _p == null ? tr('Property registered successfully.') : tr('Property details updated successfully.');
        },
        children: [
          FieldGrid([
            AppField(_name, tr('Property Name *'), validator: notEmpty),
            ChoiceField<String>(
                label: tr('Property Category *'),
                value: _type,
                options: {
                  for (final t in {'PG', 'hostel', 'guest_house', 'camp', _type}) t: trCode(t)
                },
                onChanged: (v) => setState(() => _type = v)),
            AppField(_address, tr('Street Address *'), validator: notEmpty),
            AppField(_city, tr('City *'), validator: notEmpty),
            ChoiceField<String>(
                label: tr('State *'),
                value: _state,
                options: {
                  for (final s in {...indianStatesAndUTs, _state}) s: tr(s)
                },
                onChanged: (v) => setState(() => _state = v)),
            AppField(_pincode, tr('Pincode *'), number: true, validator: notEmpty),
            AppField(_contact, tr('Contact Mobile Number (Optional)'),
                number: true, validator: (v) => (v ?? '').trim().isEmpty ? null : validMobile(v)),
          ]),
        ],
      );
}

class _RoomWindow extends ConsumerStatefulWidget {
  const _RoomWindow(this.propertyId, this.room);

  final String propertyId;
  final Room? room;

  @override
  ConsumerState<_RoomWindow> createState() => _RoomWindowState();
}

class _RoomWindowState extends ConsumerState<_RoomWindow> {
  late final _r = widget.room;
  late RentalBillingType _type = _r == null ? RentalBillingType.monthly : billingTypeOf(_r);
  late final _number = TextEditingController(text: _r?.roomNumber);
  late final _beds = TextEditingController(text: '${_r?.capacity ?? 1}');
  late final _rate = TextEditingController(text: _r == null ? '' : roomRate(_r, _type).toStringAsFixed(0));
  late final _minDays = TextEditingController(text: '${(_r?.minimumDays ?? 0) > 0 ? _r!.minimumDays : 15}');

  /// Blank means half the monthly rent, so it follows when the rent changes.
  late final _minCharge = TextEditingController(
      text: (_r?.minimumCharge ?? 0) > 0 && _r!.minimumCharge != _r.monthlyRate / 2
          ? _r.minimumCharge.toStringAsFixed(0)
          : '');

  @override
  void dispose() {
    for (final c in [_number, _beds, _rate, _minDays, _minCharge]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final monthly = _type == RentalBillingType.monthly;
    return FormWindow(
      width: 680,
      title: _r == null ? tr('Add room') : tr('Edit room'),
      action: _r == null ? tr('Save room') : tr('Save changes'),
      onSave: () async {
        final rate = double.parse(_rate.text.trim());
        final minCharge = double.tryParse(_minCharge.text.trim()) ?? 0;
        await ref.read(webStoreProvider).saveRoom(Room(
              id: _r?.id ?? '',
              propertyId: widget.propertyId,
              roomNumber: _number.text.trim(),
              capacity: int.parse(_beds.text.trim()),
              currentOccupancy: 0,
              rentalType: _type.name,
              dailyRate: _type == RentalBillingType.daily ? rate : 0,
              hourlyRate: _type == RentalBillingType.hourly ? rate : 0,
              monthlyRate: monthly ? rate : 0,
              minimumDays: monthly ? int.parse(_minDays.text.trim()) : 0,
              minimumCharge: monthly ? (minCharge > 0 ? minCharge : rate / 2) : 0,
              status: _r?.status ?? RoomStatus.available,
              photos: _r?.photos ?? [],
              createdAt: _r?.createdAt ?? DateTime.now(),
            ));
        return _r == null
            ? tr('Room registered successfully under property.')
            : tr('Room "{0}" updated successfully.', [_number.text.trim()]);
      },
      children: [
        FieldGrid([
          AppField(_number, tr('Room number or name *'), validator: notEmpty),
          AppField(_beds, tr('Capacity (No. of Beds) *'),
              number: true, validator: (v) => (int.tryParse((v ?? '').trim()) ?? 0) > 0 ? null : tr('Must be > 0')),
          ChoiceField<RentalBillingType>(
              label: tr('Rent Calculation Type'),
              value: _type,
              options: billingTypeOptions(),
              onChanged: (v) => setState(() => _type = v)),
          AppField(_rate, tr('Agreed Rent (₹) *'), number: true, validator: (v) => validAmount(v, allowZero: true)),
          if (monthly) ...[
            AppField(_minDays, tr('Fewest days to stay'), number: true, helper: tr('Default 15'), validator: (v) {
              final days = int.tryParse((v ?? '').trim());
              return days == null || days < 0 || days > 30 ? tr('0 - 30 days') : null;
            }),
            AppField(_minCharge, tr('Lowest charge (₹)'),
                number: true,
                helper: tr('Default: half rent'),
                validator: (v) => (v ?? '').trim().isEmpty ? null : validAmount(v, allowZero: true)),
          ],
        ]),
      ],
    );
  }
}
