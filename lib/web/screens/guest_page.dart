import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/date_of_birth_field.dart';
import '../../core/constants/colors.dart';
import '../../core/l10n/app_language.dart';
import '../../core/models/models.dart';
import '../../core/services/supabase_service.dart';
import '../data/web_store.dart';
import '../widgets/common.dart';
import '../widgets/person_form.dart';
import '../widgets/room_choice.dart';
import 'blacklist_page.dart';
import 'payments_page.dart';

/// One guest's stay: details, money and everything that can be done.
class GuestPage extends ConsumerWidget {
  const GuestPage(this.stayId, {super.key});

  final String stayId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(webStoreProvider);
    final stay = store.stay(stayId);
    final person = stay?.person;
    if (stay == null || person == null) {
      return WebPage(title: tr('Guests'), back: true, children: [
        Panel(child: EmptyNote(tr('Guest record not found.'))),
      ]);
    }
    final room = store.room(stay.roomId);
    final property = store.property(stay.propertyId);
    final active = stay.status == 'active';
    final bill = store.billing(stay);
    final days = SupabaseService.stayDaysBetween(stay.checkInDate, stay.checkOutDate ?? DateTime.now());
    final text = Theme.of(context).textTheme;
    void open(Widget window) => showDialog<void>(context: context, barrierDismissible: false, builder: (_) => window);

    return WebPage(
      title: person.name,
      back: true,
      actions: [
        if (active)
          ElevatedButton.icon(
            onPressed: () => open(_CheckOutWindow(stay)),
            icon: const Icon(Icons.logout_rounded),
            label: Text(tr('Check out guest')),
          ),
      ],
      children: [
        if (person.isBlacklisted) ...[BlacklistNotice(person), const SizedBox(height: 20)],
        SideBySide(
          leftFlex: 6,
          rightFlex: 5,
          left: [
            Panel(
              title: tr('Stay details'),
              trailing: stayPill(stay),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _Line(tr('Property'), property?.name ?? ''),
                _Line(tr('Room'), room?.roomNumber ?? '',
                    action: active ? tr('Move') : null, onAction: () => open(_MoveWindow(stay))),
                _Line(tr('Checked in'), '${shortDate(stay.checkInDate)} (${tr('{0} days', [days])})',
                    action: active ? tr('Change') : null, onAction: () => open(_CheckInDateWindow(stay))),
                if (stay.checkOutDate != null) _Line(tr('Checked out'), shortDate(stay.checkOutDate!)),
                _Line(tr('Rent'), rateText(stay.agreedRate, stay.rentalTypeUsed),
                    action: active ? tr('Change') : null, onAction: () => open(_RentWindow(stay))),
              ]),
            ),
            Panel(
              title: tr('Guest details'),
              trailing: person.createdByOwnerId == store.owner?.id
                  ? TextButton.icon(
                      onPressed: () => open(_EditGuestWindow(person)),
                      icon: const Icon(Icons.edit_rounded),
                      label: Text(tr('Edit')))
                  : null,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Wrap(spacing: 16, runSpacing: 16, children: [
                  StoredPhoto(person.personPhoto, size: 130, canOpen: true),
                  StoredPhoto(person.aadhaarCardPhoto ?? '',
                      size: 130, width: 205, canOpen: true, icon: Icons.badge_rounded),
                ]),
                const SizedBox(height: 16),
                _Line(tr('Mobile No'), person.mobileNo),
                _Line(tr('Aadhaar No'), person.aadhaarNo),
                _Line(tr('DOB'), formatDateOfBirth(person.dob)),
                _Line(tr("Father's Name"), person.fatherName),
                if (person.motherName?.isNotEmpty ?? false) _Line(tr("Mother's Name"), person.motherName!),
                if (person.wifeName?.isNotEmpty ?? false)
                  _Line(tr('Spouse Name (Optional)'),
                      [person.wifeName, person.wifeMobileNo].whereType<String>().join(', ')),
                _Line(tr('Full Address'), '${person.address}, ${person.city}, ${person.state} - ${person.pincode}'),
                _Line(tr('Origin Police Circle'), person.policeStationCircle),
              ]),
            ),
          ],
          right: [
            Panel(
              title: tr('Money'),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(
                    bill.pendingAmount > 0
                        ? tr('Guest has to pay')
                        : bill.pendingAmount < 0
                            ? tr('You have to return')
                            : tr('All paid'),
                    style: text.titleMedium),
                Text(money(bill.pendingAmount.abs()),
                    style: text.displayLarge?.copyWith(
                        fontSize: 40,
                        color: bill.pendingAmount > 0
                            ? AppColors.alertRed
                            : bill.pendingAmount < 0
                                ? AppColors.primary
                                : AppColors.verifiedGreen)),
                const SizedBox(height: 12),
                _Line(tr('Total rent'), money(bill.totalAmountDue)),
                _Line(tr('Total paid'), money(bill.totalPaid)),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: () => open(_PaymentWindow(stay)),
                  icon: const Icon(Icons.add_rounded),
                  label: Text(tr('Add payment')),
                ),
              ]),
            ),
            Panel(
              title: tr('Payments'),
              padding: 0,
              child: _PaymentList(store.paymentsOf(stay.id)),
            ),
            _PastStays(personId: person.id, except: stay.id),
            Panel(
              title: tr('Problem with this guest?'),
              child: Wrap(spacing: 12, runSpacing: 12, children: [
                if (!person.isBlacklisted)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: AppColors.alertRed),
                    onPressed: () => open(_BlacklistWindow(person)),
                    icon: const Icon(Icons.gpp_bad_rounded),
                    label: Text(tr('Blacklist guest')),
                  )
                else if (person.blacklistedBy == store.owner?.id)
                  RemoveFromBlacklistButton(person),
                if (!person.isBlacklisted && person.createdByOwnerId == store.owner?.id)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: AppColors.alertRed),
                    onPressed: () => _delete(context, store, person),
                    icon: const Icon(Icons.delete_rounded),
                    label: Text(tr('Delete guest')),
                  ),
              ]),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _delete(BuildContext context, WebStore store, Person person) async {
    final yes = await confirm(context,
        title: tr('Delete Guest Profile?'),
        text: tr(
            'Are you sure you want to delete "{0}"?\n\nThis will permanently delete this guest\'s identity record and remove all associated stay and payment ledger history. This action cannot be undone.',
            [person.name]),
        action: tr('Delete guest'));
    if (!yes || !context.mounted) return;
    final navigator = Navigator.of(context);
    final ok = await runAction(context, () => store.deleteGuest(person),
        done: tr('Guest profile "{0}" deleted successfully.', [person.name]));
    if (ok) navigator.pop();
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value, {this.action, this.onAction});

  final String label;
  final String value;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Row(children: [
        Expanded(flex: 2, child: Text(label, style: text.bodyMedium?.copyWith(color: AppColors.textSecondary))),
        const SizedBox(width: 12),
        Expanded(flex: 3, child: Text(value, style: text.titleMedium)),
        SizedBox(
          width: 110,
          child: action == null
              ? null
              : Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(onPressed: onAction, child: Text(action!)),
                ),
        ),
      ]),
    );
  }
}

class _PaymentList extends StatelessWidget {
  const _PaymentList(this.payments);

  final List<Payment> payments;

  @override
  Widget build(BuildContext context) {
    if (payments.isEmpty) return EmptyNote(tr('No payments yet'));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(children: [
        for (final p in payments)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 24),
            title: Text('${trCode(p.paymentType.name)} • ${trCode(p.paymentMode)}',
                style: Theme.of(context).textTheme.titleMedium),
            subtitle: Text([shortDate(p.paidAt), if (p.notes?.isNotEmpty ?? false) p.notes!].join(' • ')),
            trailing: paymentAmount(p),
          ),
      ]),
    );
  }
}

class _PastStays extends ConsumerStatefulWidget {
  const _PastStays({required this.personId, required this.except});

  final String personId;
  final String except;

  @override
  ConsumerState<_PastStays> createState() => _PastStaysState();
}

class _PastStaysState extends ConsumerState<_PastStays> {
  late final _history = ref.read(webStoreProvider).api.stayHistory(widget.personId);

  @override
  Widget build(BuildContext context) => FutureBuilder<List<GuestStayHistory>>(
        future: _history,
        builder: (context, snapshot) {
          final stays = (snapshot.data ?? []).where((h) => h.stayId != widget.except).toList();
          if (stays.isEmpty) return const SizedBox.shrink();
          return Panel(
            title: tr('Past stays'),
            padding: 12,
            child: Column(children: [
              for (final h in stays)
                ListTile(
                  title: Text('${h.propertyName}, ${h.propertyCity} • ${h.roomNumber}',
                      style: Theme.of(context).textTheme.titleMedium),
                  subtitle: Text(tr('In: {0} • Out: {1}', [
                    shortDate(h.checkInDate),
                    h.checkOutDate == null ? tr('Active') : shortDate(h.checkOutDate!),
                  ])),
                ),
            ]),
          );
        },
      );
}

class _PaymentWindow extends ConsumerStatefulWidget {
  const _PaymentWindow(this.stay);

  final Stay stay;

  @override
  ConsumerState<_PaymentWindow> createState() => _PaymentWindowState();
}

class _PaymentWindowState extends ConsumerState<_PaymentWindow> {
  final _amount = TextEditingController();
  final _notes = TextEditingController();
  PaymentCategory _type = PaymentCategory.rent;
  String _mode = 'cash';
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    _amount.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FormWindow(
        title: tr('Add payment'),
        action: tr('Save payment'),
        onSave: () async {
          await ref.read(webStoreProvider).addPayment(widget.stay,
              type: _type,
              amount: double.parse(_amount.text.trim()),
              mode: _mode,
              paidAt: _date,
              notes: _notes.text.trim());
          return tr('Transaction recorded successfully.');
        },
        children: [
          AppField(_amount, tr('Amount (₹) *'), number: true, validator: validAmount),
          ChoiceField<PaymentCategory>(
              label: tr('Transaction Type'),
              value: _type,
              options: {
                for (final t in [
                  PaymentCategory.rent,
                  PaymentCategory.advance,
                  PaymentCategory.deposit,
                  PaymentCategory.refund
                ])
                  t: trCode(t.name)
              },
              onChanged: (v) => setState(() => _type = v)),
          ChoiceField<String>(
              label: tr('Payment Mode'),
              value: _mode,
              options: paymentModeOptions(),
              onChanged: (v) => setState(() => _mode = v)),
          DateField(
              label: tr('Date'),
              value: _date,
              first: DateTime(2000),
              last: DateTime.now(),
              onChanged: (d) => setState(() => _date = d)),
          AppField(_notes, tr('Notes / Description'), hint: tr('e.g. Rent for Sept 2026')),
        ],
      );
}

class _CheckOutWindow extends ConsumerStatefulWidget {
  const _CheckOutWindow(this.stay);

  final Stay stay;

  @override
  ConsumerState<_CheckOutWindow> createState() => _CheckOutWindowState();
}

class _CheckOutWindowState extends ConsumerState<_CheckOutWindow> {
  bool _settled = true;
  String _mode = 'cash';

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(webStoreProvider);
    final due = store.billing(widget.stay).pendingAmount;
    final text = Theme.of(context).textTheme;
    return FormWindow(
      title: tr('Check out guest'),
      action: tr('Check out'),
      onSave: () async {
        final settle = _settled && due != 0;
        final saved = await store.checkOut(widget.stay, at: DateTime.now(), settleMode: settle ? _mode : null);
        if (!saved) {
          return tr('The guest is checked out, but the payment was not saved. Please record it again from Payments.');
        }
        return settle
            ? tr('Checked out. The payment is saved.')
            : due == 0
                ? tr('Checked out. Nothing was owed.')
                : tr('Checked out. Balance of ₹{0} left open - record it later from Payments.', [due.abs().toStringAsFixed(2)]);
      },
      children: [
        Text(widget.stay.person?.name ?? '', style: text.titleLarge),
        if (due == 0)
          Text(tr('Nothing is owed either way.'), style: text.bodyLarge)
        else ...[
          Row(children: [
            Expanded(
                child: Text(due > 0 ? tr('Guest has to pay:') : tr('You have to return:'), style: text.titleMedium)),
            Text(money(due.abs()),
                style: text.displaySmall?.copyWith(color: due > 0 ? AppColors.alertRed : AppColors.primary)),
          ]),
          RadioGroup<bool>(
            groupValue: _settled,
            onChanged: (v) => setState(() => _settled = v ?? true),
            child: Column(children: [
              RadioListTile(
                  value: true,
                  title: Text(due > 0 ? tr('The guest paid me now') : tr('I returned the money now'),
                      style: text.titleMedium)),
              RadioListTile(
                  value: false,
                  title: Text(due > 0 ? tr('Not paid yet') : tr('I will return it later'), style: text.titleMedium)),
            ]),
          ),
          if (_settled)
            ChoiceField<String>(
                label: tr('Payment Mode'),
                value: _mode,
                options: paymentModeOptions(),
                onChanged: (v) => setState(() => _mode = v)),
        ],
      ],
    );
  }
}

class _RentWindow extends ConsumerStatefulWidget {
  const _RentWindow(this.stay);

  final Stay stay;

  @override
  ConsumerState<_RentWindow> createState() => _RentWindowState();
}

class _RentWindowState extends ConsumerState<_RentWindow> {
  late final _rate = TextEditingController(text: widget.stay.agreedRate.toStringAsFixed(0));
  late RentalBillingType _type = widget.stay.rentalTypeUsed;

  @override
  void dispose() {
    _rate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FormWindow(
        title: tr('Change rent'),
        action: tr('Save'),
        onSave: () async {
          await ref.read(webStoreProvider).changeRent(widget.stay, double.parse(_rate.text.trim()), _type);
          return tr('Rent tariff updated successfully!');
        },
        children: [
          Text(tr('The new rent is counted from the day the guest came to this room.'), style: Theme.of(context).textTheme.bodyLarge),
          ChoiceField<RentalBillingType>(
              label: tr('Billing Frequency'),
              value: _type,
              options: billingTypeOptions(),
              onChanged: (v) => setState(() => _type = v)),
          AppField(_rate, tr('Agreed Rent (₹) *'), number: true, validator: (v) => validAmount(v, allowZero: true)),
        ],
      );
}

class _CheckInDateWindow extends ConsumerStatefulWidget {
  const _CheckInDateWindow(this.stay);

  final Stay stay;

  @override
  ConsumerState<_CheckInDateWindow> createState() => _CheckInDateWindowState();
}

class _CheckInDateWindowState extends ConsumerState<_CheckInDateWindow> {
  late DateTime _date = widget.stay.checkInDate;

  @override
  Widget build(BuildContext context) => FormWindow(
        title: tr('Change check-in date'),
        action: tr('Save'),
        onSave: () async {
          final old = widget.stay.checkInDate;
          await ref.read(webStoreProvider).changeCheckInDate(
              widget.stay, DateTime(_date.year, _date.month, _date.day, old.hour, old.minute));
          return tr('Check-in date updated successfully!');
        },
        children: [
          Text(tr('Update the registered check-in date for this active stay. Dues and stay duration will automatically recalculate.'),
              style: Theme.of(context).textTheme.bodyLarge),
          DateField(
              label: tr('Checked in'),
              value: _date,
              first: DateTime(2000),
              last: DateTime.now(),
              onChanged: (d) => setState(() => _date = d)),
        ],
      );
}

class _MoveWindow extends ConsumerStatefulWidget {
  const _MoveWindow(this.stay);

  final Stay stay;

  @override
  ConsumerState<_MoveWindow> createState() => _MoveWindowState();
}

class _MoveWindowState extends ConsumerState<_MoveWindow> {
  final _rate = TextEditingController();
  late RentalBillingType _type = widget.stay.rentalTypeUsed;
  Room? _room;
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    _rate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FormWindow(
        title: tr('Move to another room'),
        action: tr('Move guest'),
        onSave: () async {
          await ref.read(webStoreProvider).moveRoom(widget.stay,
              to: _room!, rate: double.parse(_rate.text.trim()), billingType: _type, date: _date);
          return tr('Resident transferred to new room successfully!');
        },
        children: [
          RoomChoice(
            propertyId: widget.stay.propertyId,
            room: _room,
            except: widget.stay.roomId,
            onChanged: (r) => setState(() {
              _room = r;
              if (r == null) return;
              _type = billingTypeOf(r);
              _rate.text = roomRate(r, _type).toStringAsFixed(0);
            }),
          ),
          ChoiceField<RentalBillingType>(
              label: tr('Billing Frequency'),
              value: _type,
              options: billingTypeOptions(),
              onChanged: (v) => setState(() => _type = v)),
          AppField(_rate, tr('Agreed Rent (₹) *'), number: true, validator: (v) => validAmount(v, allowZero: true)),
          DateField(
              label: tr('Moving date'),
              value: _date,
              first: DateUtils.dateOnly(widget.stay.checkInDate),
              last: DateTime.now(),
              onChanged: (d) => setState(() => _date = d)),
          Text(tr('Rent up to this date stays at the old price. The new rent applies after it.'),
              style: Theme.of(context).textTheme.bodyLarge),
        ],
      );
}

class _EditGuestWindow extends ConsumerStatefulWidget {
  const _EditGuestWindow(this.person);

  final Person person;

  @override
  ConsumerState<_EditGuestWindow> createState() => _EditGuestWindowState();
}

class _EditGuestWindowState extends ConsumerState<_EditGuestWindow> {
  late final _form = PersonFormData(widget.person);

  /// Warns if the new number belongs to a guest that any owner reported.
  Future<void> _mobileTyped(String value) async {
    final mobile = digits(value);
    if (mobile.length != 10 || mobile == digits(widget.person.mobileNo)) return;
    try {
      final reported = await ref.read(webStoreProvider).api.findBlacklisted(mobile: mobile);
      if (reported == null || reported.id == widget.person.id || !mounted) return;
      if (!await warnAboutReport(context, reported, sameMobileOnly: true)) {
        _form.mobile.text = widget.person.mobileNo;
      }
    } catch (e) {
      debugPrint('Could not check the number: $e');
    }
  }

  @override
  void dispose() {
    _form.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FormWindow(
        width: 860,
        title: tr('Edit Guest Profile'),
        action: tr('Save changes'),
        onSave: () async {
          await ref.read(webStoreProvider).updateGuest(_form.toPerson(widget.person.aadhaarNo));
          return tr('Guest details updated successfully.');
        },
        children: [PersonFields(_form, onMobileChanged: _mobileTyped)],
      );
}

class _BlacklistWindow extends ConsumerStatefulWidget {
  const _BlacklistWindow(this.person);

  final Person person;

  @override
  ConsumerState<_BlacklistWindow> createState() => _BlacklistWindowState();
}

class _BlacklistWindowState extends ConsumerState<_BlacklistWindow> {
  final _reason = TextEditingController();
  ReportCategory _type = ReportCategory.blacklist;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FormWindow(
        title: tr('Blacklist this guest for all owners'),
        action: tr('Blacklist guest'),
        danger: true,
        onSave: () async {
          await ref.read(webStoreProvider).blacklistGuest(widget.person.id, _reason.text.trim(), _type);
          return tr('Guest has been blacklisted and reported platform-wide.');
        },
        children: [
          Text(tr('This action flag-reports the guest across the entire network. All owners will see this warning. Use only for valid reasons.'),
              style: Theme.of(context).textTheme.bodyLarge),
          ChoiceField<ReportCategory>(
              label: tr('Report Severity Category'),
              value: _type,
              options: {for (final t in ReportCategory.values) t: trCode(t.name)},
              onChanged: (v) => setState(() => _type = v)),
          AppField(_reason, tr('Detailed Reason / Offense Description'),
              lines: 3,
              validator: notEmpty,
              hint: tr('e.g. Damage to room, unpaid balance of ₹4000, rule violation, etc.')),
        ],
      );
}
