import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';

import '../../core/l10n/app_language.dart';
import '../../core/models/models.dart';
import '../../core/models/subscription_plan.dart';
import '../../core/providers/app_providers.dart' show hidePdfLogoProvider;
import '../../core/services/pdf_service.dart';
import '../data/web_store.dart';
import '../widgets/common.dart';

/// The name and address printed on reports, chosen as in the phone app.
({String? name, String? address, bool isFree}) _printedOwner(Owner? owner) => (
      name: (owner?.fullName.trim().isNotEmpty ?? false) ? owner!.fullName.trim() : owner?.businessName,
      address: owner?.businessAddress,
      isFree: SubscriptionPlanConfig.isFreeTier(owner),
    );

/// Makes a PDF and saves it in the browser's downloads.
class _PdfButton extends StatefulWidget {
  const _PdfButton({required this.label, required this.fileName, required this.make});

  final String label;
  final String fileName;
  final Future<Uint8List> Function()? make;

  @override
  State<_PdfButton> createState() => _PdfButtonState();
}

class _PdfButtonState extends State<_PdfButton> {
  bool _busy = false;

  Future<void> _download() async {
    setState(() => _busy = true);
    try {
      final date = DateFormat('yyyy-MM-dd').format(DateTime.now());
      await Printing.sharePdf(bytes: await widget.make!(), filename: '${widget.fileName}_$date.pdf');
      if (mounted) showMessage(context, tr('The PDF is in your Downloads folder.'));
    } catch (e) {
      if (mounted) showMessage(context, tr('Failed to generate PDF: {0}', [e]), isError: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => ElevatedButton.icon(
        style: ElevatedButton.styleFrom(minimumSize: const Size(0, 54)),
        onPressed: _busy || widget.make == null ? null : _download,
        icon: const Icon(Icons.download_rounded),
        label: Text(_busy ? tr('Making report...') : widget.label),
      );
}

class CashToReceiveButton extends ConsumerWidget {
  const CashToReceiveButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(webStoreProvider);
    final entries = store.cashToReceive;
    return _PdfButton(
      label: tr('Download list as PDF'),
      fileName: 'cash_to_receive',
      make: entries.isEmpty
          ? null
          : () {
              final owner = _printedOwner(store.owner);
              return PdfService.instance.generateCashToReceiveReport(
                entries: entries,
                businessName: owner.name,
                businessAddress: owner.address,
                isFreeTier: owner.isFree,
                hideAppName: ref.read(hidePdfLogoProvider),
              );
            },
    );
  }
}

class ReportsPage extends ConsumerStatefulWidget {
  const ReportsPage({super.key});

  @override
  ConsumerState<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends ConsumerState<ReportsPage> {
  String _property = '';
  String _who = '';
  DateTime? _from;
  DateTime? _to;
  bool _blacklistedOnly = false;

  bool _matches(Stay s) {
    if (s.person == null) return false;
    if (_property.isNotEmpty && s.propertyId != _property) return false;
    if (_who.isNotEmpty && s.status != _who) return false;
    if (_blacklistedOnly && !s.person!.isBlacklisted) return false;
    if (_from != null && s.checkInDate.isBefore(_from!)) return false;
    if (_to != null && !s.checkInDate.isBefore(DateTime(_to!.year, _to!.month, _to!.day + 1))) return false;
    return true;
  }

  Future<Uint8List> _make(WebStore store, List<Stay> stays) {
    final all = store.properties;
    final one = store.property(_property) ?? (all.length == 1 ? all.first : null);
    final owner = _printedOwner(store.owner);
    return PdfService.instance.generatePoliceReport(
      propertyName: one?.name ?? 'All Properties (${all.length})',
      propertyAddress: one != null
          ? '${one.address}, ${one.city}, ${one.state} - ${one.pincode}'
          : (all.isEmpty ? '' : '${all.first.city}, ${all.first.state}'),
      businessName: owner.name,
      businessAddress: owner.address,
      isFreeTier: owner.isFree,
      hideAppName: ref.read(hidePdfLogoProvider),
      stays: [for (final s in stays) _withRoom(s, store.room(s.roomId))],
      dateRange: _from != null && _to != null ? DateTimeRange(start: _from!, end: _to!) : null,
    );
  }

  Stay _withRoom(Stay s, Room? room) => Stay(
        id: s.id,
        personId: s.personId,
        roomId: s.roomId,
        propertyId: s.propertyId,
        ownerId: s.ownerId,
        checkInDate: s.checkInDate,
        checkOutDate: s.checkOutDate,
        rentalTypeUsed: s.rentalTypeUsed,
        agreedRate: s.agreedRate,
        status: s.status,
        createdAt: s.createdAt,
        person: s.person,
        room: room,
        rentHistory: s.rentHistory,
      );

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(webStoreProvider);
    final text = Theme.of(context).textTheme;
    final stays = store.stays.where(_matches).toList();
    final today = DateTime.now();
    return WebPage(title: tr('Reports'), children: [
      Panel(
        title: tr('Guest report'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('The report can be given to the police.'), style: text.bodyLarge),
          const SizedBox(height: 20),
          FieldGrid([
            ChoiceField<String>(
              label: tr('Property'),
              value: _property,
              options: {'': tr('All properties'), for (final p in store.properties) p.id: p.name},
              onChanged: (v) => setState(() => _property = v),
            ),
            ChoiceField<String>(
              label: tr('Which guests'),
              value: _who,
              options: {
                '': tr('All guests'),
                'active': tr('Only guests staying now'),
                'checked_out': tr('Only guests who left'),
              },
              onChanged: (v) => setState(() => _who = v),
            ),
            DateField(
                label: tr('Checked in from'),
                value: _from,
                first: DateTime(2000),
                last: _to ?? today,
                onChanged: (d) => setState(() => _from = d)),
            DateField(
                label: tr('Checked in until'),
                value: _to,
                first: _from ?? DateTime(2000),
                last: today,
                onChanged: (d) => setState(() => _to = d)),
          ]),
          if (_from != null || _to != null)
            TextButton(
                onPressed: () => setState(() => _from = _to = null), child: Text(tr('Clear dates'))),
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('Only blacklisted guests'), style: text.titleMedium),
            value: _blacklistedOnly,
            onChanged: (v) => setState(() => _blacklistedOnly = v),
          ),
          const SizedBox(height: 12),
          Text(
              stays.isEmpty
                  ? tr('No guests match the selected filter combination')
                  : stays.length == 1
                      ? tr('1 guest in this report')
                      : tr('{0} guests in this report', [stays.length]),
              style: text.titleLarge),
          const SizedBox(height: 16),
          _PdfButton(
            label: tr('Download report as PDF'),
            fileName: 'guest_report',
            make: stays.isEmpty ? null : () => _make(store, stays),
          ),
        ]),
      ),
      Panel(
        title: tr('Cash to Receive'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('Everyone who has to pay you, with room, mobile number and amount.'), style: text.bodyLarge),
          const SizedBox(height: 16),
          const CashToReceiveButton(),
        ]),
      ),
    ]);
  }
}
