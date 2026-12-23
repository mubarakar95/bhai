import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:room_rental/core/models/cash_to_receive.dart';
import 'package:room_rental/core/models/models.dart';
import 'package:room_rental/core/providers/app_providers.dart';
import 'package:room_rental/core/services/pdf_service.dart';
import 'package:room_rental/features/dashboard/presentation/dashboard_screen.dart';
import 'package:room_rental/features/reports/presentation/pdf_report_viewer_screen.dart';

Stay _stay(String id, {String status = 'active'}) => Stay(
      id: id,
      personId: id,
      roomId: id,
      propertyId: 'p',
      ownerId: 'o',
      checkInDate: DateTime(2026, 12, 1),
      checkOutDate: status == 'active' ? null : DateTime(2026, 12, 20),
      rentalTypeUsed: RentalBillingType.monthly,
      agreedRate: 5000,
      status: status,
      createdAt: DateTime(2026, 12, 1),
    );

Room _room(String number) => Room(
      id: number,
      propertyId: 'p',
      roomNumber: number,
      capacity: 1,
      currentOccupancy: 1,
      rentalType: 'monthly',
      dailyRate: 0,
      monthlyRate: 5000,
      hourlyRate: 0,
      status: RoomStatus.full,
      photos: const [],
      createdAt: DateTime(2026),
    );

CashToReceiveEntry _entry(int i, {String? name, bool out = false}) => CashToReceiveEntry(
      guestName: name ?? 'Guest Number $i',
      mobileNo: '98765${i.toString().padLeft(5, '0')}',
      propertyName: i.isEven ? 'Sunrise PG' : 'Green View Residency',
      roomNumber: '${100 + i}',
      checkInDate: DateTime(2026, 10, 3),
      checkOutDate: out ? DateTime(2026, 12, 5) : null,
      isCheckedOut: out,
      totalDue: 125000,
      totalPaid: 2500.5,
      pending: 122499.5,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('lists everyone who owes, in room order, and nobody else', () {
    final pending = {'owes10': 500.0, 'owes2': 700.0, 'settled': 0.0, 'refund': -300.0, 'left': 900.0, 'cancelled': 400.0};
    final rooms = {'owes10': '10', 'owes2': '2', 'left': '3'};
    final entries = buildCashToReceiveEntries(
      stays: [
        _stay('owes10'),
        _stay('owes2'),
        _stay('settled'),
        _stay('refund'),
        _stay('left', status: 'checked_out'),
        _stay('cancelled', status: 'cancelled'),
      ],
      billingFor: (id) => BillingSummary(
        stayId: id,
        totalAmountDue: 5000,
        totalPaid: 5000 - pending[id]!,
        pendingAmount: pending[id]!,
        lastCalculatedAt: DateTime(2026),
      ),
      personFor: (_) => null,
      roomFor: (s) => _room(rooms[s.id]!),
      propertyFor: (_) => null,
    );
    expect(entries.map((e) => e.pending), [700, 900, 500]);
    expect(entries.map((e) => e.isCheckedOut), [false, true, false]);
  });

  Future<void> generate(List<CashToReceiveEntry> entries, {bool free = false}) async {
    final bytes = await PdfService.instance.generateCashToReceiveReport(
      entries: entries,
      businessName: 'Sample Owner',
      businessAddress: '12 Market Road, Pune',
      isFreeTier: free,
    );
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  }

  test('PDF builds across many pages', () => generate([
        for (var i = 0; i < 120; i++) _entry(i),
        for (var i = 0; i < 5; i++) _entry(i, out: true),
      ]));
  test('PDF builds when nothing is pending', () => generate(const [], free: true));
  test('PDF builds with a name outside the Latin alphabet',
      () => generate([_entry(1, name: 'राहुल शर्मा'), _entry(2)], free: true));

  testWidgets('TO RECEIVE sheet opens the PDF', (tester) async {
    // Demo guests have photos on the web, which tests cannot load.
    final onError = FlutterError.onError!;
    FlutterError.onError = (d) {
      if (d.library != 'image resource service') onError(d);
    };
    addTearDown(() => FlutterError.onError = onError);
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.runAsync(() async {
      await dbService.initialize();
      final template = (await dbService.getStays()).first;
      for (final checkOut in [false, true]) {
        await Future.delayed(const Duration(milliseconds: 3)); // demo ids are timestamps
        final stay = await dbService.addStay(Stay(
          id: '',
          personId: template.personId,
          roomId: template.roomId,
          propertyId: template.propertyId,
          ownerId: '',
          checkInDate: DateTime.now().subtract(const Duration(days: 20)),
          rentalTypeUsed: RentalBillingType.monthly,
          agreedRate: 5000,
          status: 'active',
          createdAt: DateTime.now(),
        ));
        if (checkOut) await dbService.checkOutStay(stay.id, DateTime.now());
      }
    });
    // Real font: the default test font is far wider than what phones use.
    await tester.runAsync(() async {
      final font = File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf');
      await (FontLoader('Roboto')..addFont(font.readAsBytes().then((b) => b.buffer.asByteData()))).load();
    });
    await tester.pumpWidget(const ProviderScope(child: MaterialApp(home: DashboardScreen())));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Guests have to pay you'));
    await tester.tap(find.text('Guests have to pay you'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('PDF also lists 1 checked-out guest'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.text('Make PDF list'));
      await Future.delayed(const Duration(seconds: 1));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(PdfReportViewerScreen), findsOneWidget);
  });
}
