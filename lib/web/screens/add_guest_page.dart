import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/colors.dart';
import '../../core/l10n/app_language.dart';
import '../../core/models/models.dart';
import '../data/web_store.dart';
import '../widgets/common.dart';
import '../widgets/person_form.dart';
import '../widgets/room_choice.dart';
import '../widgets/shell.dart';
import 'blacklist_page.dart';

/// Checks a guest in, in the same four steps as the phone app.
class AddGuestPage extends ConsumerStatefulWidget {
  const AddGuestPage({super.key, this.roomId});

  final String? roomId;

  @override
  ConsumerState<AddGuestPage> createState() => _AddGuestPageState();
}

class _AddGuestPageState extends ConsumerState<AddGuestPage> {
  final _forms = List.generate(4, (_) => GlobalKey<FormState>());
  final _aadhaar = TextEditingController();
  final _rate = TextEditingController();
  final _amount = TextEditingController(text: '0');
  final _notes = TextEditingController();
  int _step = 0;
  bool _busy = false;
  PersonFormData _data = PersonFormData(null);
  GuestStayHistory? _stayingElsewhere;

  /// Reported guests the owner has already said yes to.
  final Set<String> _accepted = {};
  Room? _room;
  RentalBillingType _type = RentalBillingType.monthly;
  DateTime _checkIn = DateTime.now();
  PaymentCategory _paymentType = PaymentCategory.advance;
  String _mode = 'cash';

  Person? get _known => _data.original;

  /// Another owner registered this guest, so the details can't be changed here.
  bool get _shared => _known != null && _known!.createdByOwnerId != ref.read(webStoreProvider).owner?.id;

  @override
  void initState() {
    super.initState();
    final room = ref.read(webStoreProvider).room(widget.roomId ?? '');
    if (room != null) _useRoom(room);
  }

  @override
  void dispose() {
    for (final c in [_aadhaar, _rate, _amount, _notes]) {
      c.dispose();
    }
    _data.dispose();
    super.dispose();
  }

  void _useRoom(Room? r) {
    _room = r;
    if (r == null) return;
    _type = billingTypeOf(r);
    _rate.text = roomRate(r, _type).toStringAsFixed(0);
  }

  Future<void> _next() async {
    if (_busy || !_forms[_step].currentState!.validate()) return;
    setState(() => _busy = true);
    await runAction(context, switch (_step) { 0 => _checkAadhaar, 1 => _checkPerson, 2 => () async => _go(3), _ => _save });
    if (mounted) setState(() => _busy = false);
  }

  void _go(int step) => setState(() => _step = step);

  Future<void> _checkAadhaar() async {
    final store = ref.read(webStoreProvider);
    final number = digits(_aadhaar.text);
    final person = await store.api.findByAadhaar(number);
    if (person != null && store.activeStays.any((s) => s.personId == person.id)) {
      throw const AlreadyStayingException();
    }
    final elsewhere = person == null ? null : await store.api.activeStayOf(person.id);
    if (!mounted) return;
    if (!await _passesFraudCheck() || !mounted) return;
    // Keep what was typed when going back and forth with the same number.
    if (person?.id != _known?.id) {
      final old = _data;
      _data = PersonFormData(person);
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    }
    _stayingElsewhere = elsewhere;
    _go(1);
  }

  Future<void> _checkPerson() async {
    if (_known == null && _data.personPhoto.isEmpty) {
      showMessage(context, tr('Guest face photo is required for official identity registration.'), isError: true);
      return;
    }
    if (!await _passesFraudCheck(mobile: digits(_data.mobile.text))) return;
    if (mounted) _go(2);
  }

  /// Warns if any owner reported a guest with this Aadhaar or mobile number.
  Future<bool> _passesFraudCheck({String? mobile}) async {
    final aadhaar = digits(_aadhaar.text);
    final reported = await ref.read(webStoreProvider).api.findBlacklisted(aadhaar: aadhaar, mobile: mobile);
    if (reported == null || _accepted.contains(reported.id)) return true;
    if (!mounted) return false;
    final goOn = await warnAboutReport(context, reported, sameMobileOnly: reported.aadhaarNo != aadhaar);
    if (goOn) _accepted.add(reported.id);
    return goOn;
  }

  /// Warns as soon as the mobile number is complete, before the rest is filled in.
  Future<void> _mobileTyped(String value) async {
    final mobile = digits(value);
    if (mobile.length != 10 || _busy) return;
    setState(() => _busy = true);
    try {
      await _passesFraudCheck(mobile: mobile);
    } catch (e) {
      debugPrint('Will be checked again on the next step: $e');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _save() async {
    final amount = double.tryParse(_amount.text.trim()) ?? 0;
    final paid = await ref.read(webStoreProvider).checkIn(
          person: _data.toPerson(digits(_aadhaar.text)),
          room: _room!,
          checkInDate: _checkIn,
          billingType: _type,
          rate: double.parse(_rate.text.trim()),
          firstPayment: (type: _paymentType, amount: amount, mode: _mode, notes: _notes.text.trim()),
        );
    if (!mounted) return;
    showMessage(
        context,
        paid
            ? tr('Guest registered and checked in successfully!')
            : tr('The guest is checked in, but the payment was not saved. Please add it again on the guest page.'),
        isError: !paid);
    openSection(context, '/guests');
  }

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(webStoreProvider);
    final text = Theme.of(context).textTheme;
    final titles = [tr('Aadhaar number'), tr('Guest details'), tr('Room and rent'), tr('First payment (optional)')];
    if (store.rooms.isEmpty) {
      return WebPage(title: tr('Add new guest'), children: [
        Panel(
          child: Column(children: [
            EmptyNote(tr('Start by adding your property and its rooms.')),
            ElevatedButton(onPressed: () => openSection(context, '/properties'), child: Text(tr('Properties'))),
          ]),
        ),
      ]);
    }
    return WebPage(title: tr('Add new guest'), children: [
      Row(children: [
        for (final (i, _) in titles.indexed)
          Expanded(
            child: Container(
              height: 8,
              margin: EdgeInsets.only(right: i == 3 ? 0 : 8),
              decoration: BoxDecoration(
                  color: i <= _step ? AppColors.primary : AppColors.divider, borderRadius: BorderRadius.circular(4)),
            ),
          ),
      ]),
      const SizedBox(height: 12),
      Text(tr('Step {0} of 4', [_step + 1]), style: text.titleMedium?.copyWith(color: AppColors.textSecondary)),
      const SizedBox(height: 12),
      Panel(
        title: titles[_step],
        child: Form(
          key: _forms[_step],
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ...switch (_step) {
              0 => _aadhaarStep(text),
              1 => _personStep(text),
              2 => _roomStep(),
              _ => _paymentStep(text),
            },
            const SizedBox(height: 28),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              if (_step > 0) TextButton(onPressed: _busy ? null : () => _go(_step - 1), child: Text(tr('Back'))),
              const SizedBox(width: 12),
              ElevatedButton(
                style: ElevatedButton.styleFrom(minimumSize: const Size(180, 56)),
                onPressed: _busy ? null : _next,
                child: Text(_busy
                    ? (_step == 3 ? tr('Saving...') : tr('Checking...'))
                    : _step == 3
                        ? tr('Finish check-in')
                        : tr('Next')),
              ),
            ]),
          ]),
        ),
      ),
    ]);
  }

  List<Widget> _aadhaarStep(TextTheme text) => [
        Text(tr('We check if this guest is already saved or blacklisted.'), style: text.bodyLarge),
        const SizedBox(height: 16),
        TextFormField(
          controller: _aadhaar,
          autofocus: true,
          style: const TextStyle(fontSize: 24, letterSpacing: 2, fontWeight: FontWeight.w700),
          decoration: InputDecoration(labelText: tr('Guest Aadhaar Number *'), hintText: tr('Enter 12-digit UID')),
          validator: (v) => digits(v ?? '').length == 12 ? null : tr('Aadhaar must be exactly 12 digits'),
          onFieldSubmitted: (_) => _next(),
        ),
      ];

  List<Widget> _personStep(TextTheme text) => [
        if (_stayingElsewhere != null) ...[
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(color: AppColors.alertBg, borderRadius: BorderRadius.circular(14)),
            child: Text(
              '${tr('This guest is already staying in another property')}: '
              '${_stayingElsewhere!.propertyName}, ${_stayingElsewhere!.propertyCity}',
              style: text.titleMedium?.copyWith(color: AppColors.alertRed),
            ),
          ),
          const SizedBox(height: 16),
        ],
        if (_known != null) ...[
          Text(
              _shared
                  ? tr('This guest is already saved by another owner. The saved details will be used.')
                  : tr('This guest is already saved. Please check the details.'),
              style: text.titleMedium),
          const SizedBox(height: 16),
        ],
        if (_shared)
          PersonCell(_known, below: '${_known!.mobileNo} • ${_known!.city}, ${_known!.state}')
        else
          PersonFields(_data, key: ObjectKey(_data), onMobileChanged: _mobileTyped),
      ];

  List<Widget> _roomStep() => [
        RoomChoice(room: _room, onChanged: (r) => setState(() => _useRoom(r))),
        const SizedBox(height: 16),
        FieldGrid([
          ChoiceField<RentalBillingType>(
              label: tr('Billing Mode *'),
              value: _type,
              options: billingTypeOptions(),
              onChanged: (v) => setState(() {
                    _type = v;
                    if (_room != null) _rate.text = roomRate(_room!, v).toStringAsFixed(0);
                  })),
          AppField(_rate, tr('Agreed Rate (₹) *'), number: true, validator: (v) => validAmount(v, allowZero: true)),
          DateField(
              label: tr('Select Check-in Date'),
              value: _checkIn,
              first: DateTime(2000),
              last: DateTime.now(),
              onChanged: (d) => setState(() => _checkIn = d)),
        ]),
      ];

  List<Widget> _paymentStep(TextTheme text) => [
        Text(tr('Leave this at 0 if the guest will pay later.'), style: text.bodyLarge),
        const SizedBox(height: 16),
        FieldGrid([
          AppField(_amount, tr('Amount (₹) *'), number: true, validator: (v) => validAmount(v, allowZero: true)),
          ChoiceField<PaymentCategory>(
              label: tr('Payment Category'),
              value: _paymentType,
              options: {
                PaymentCategory.advance: tr('Advance Rent'),
                PaymentCategory.deposit: tr('Security Deposit'),
                PaymentCategory.rent: tr('Standard Rent'),
              },
              onChanged: (v) => setState(() => _paymentType = v)),
          ChoiceField<String>(
              label: tr('Payment Mode'),
              value: _mode,
              options: paymentModeOptions(),
              onChanged: (v) => setState(() => _mode = v)),
          AppField(_notes, tr('Notes / Remarks')),
        ]),
      ];
}
