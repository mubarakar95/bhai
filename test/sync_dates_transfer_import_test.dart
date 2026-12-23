import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:room_rental/core/models/models.dart';
import 'package:room_rental/core/services/supabase_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Runs the real service against a small local server standing in for Supabase.
const me = '11111111-1111-1111-1111-111111111111';
final longAgo = DateTime(2026, 1, 1);

Map<String, dynamic> property(String id, {String owner = me}) => {
      'id': id,
      'owner_id': owner,
      'name': 'House $id',
      'address': 'a',
      'city': 'c',
      'state': 's',
      'pincode': '1',
      'property_type': 'PG',
      'contact_no': '1',
      'photos': <String>[],
      'created_at': longAgo.toIso8601String(),
    };

Room room(String id, double rate, {String propertyId = 'prop'}) => Room(
      id: id,
      propertyId: propertyId,
      roomNumber: id,
      capacity: 3,
      currentOccupancy: 1,
      rentalType: 'monthly',
      dailyRate: 0,
      monthlyRate: rate,
      hourlyRate: 0,
      minimumDays: 15,
      minimumCharge: rate / 2,
      status: RoomStatus.available,
      photos: [],
      createdAt: longAgo,
    );

Map<String, dynamic> roomJson(Room r) =>
    {...r.toJson(), 'id': r.id, 'created_at': longAgo.toIso8601String()};

Stay stay({
  required DateTime checkIn,
  DateTime? checkOut,
  double rate = 8000,
  RentalBillingType type = RentalBillingType.monthly,
  List<RentPeriod> history = const [],
}) =>
    Stay(
      id: 's1',
      personId: 'p1',
      roomId: 'r1',
      propertyId: 'prop',
      ownerId: me,
      checkInDate: checkIn,
      checkOutDate: checkOut,
      rentalTypeUsed: type,
      agreedRate: rate,
      status: 'active',
      createdAt: longAgo,
      rentHistory: history,
    );

RentPeriod period(DateTime until, double rate, [RentalBillingType type = RentalBillingType.monthly]) =>
    RentPeriod(
      until: until,
      roomId: 'r0',
      rate: rate,
      rentalType: type,
      minimumDays: 15,
      minimumCharge: rate / 2,
    );

Payment payment({String stayId = 's1'}) => Payment(
      id: '',
      stayId: stayId,
      personId: 'p1',
      ownerId: me,
      paymentType: PaymentCategory.rent,
      amount: 100,
      paymentMode: 'cash',
      paidAt: DateTime.now(),
      recordedBy: me,
      createdAt: DateTime.now(),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;
  final db = SupabaseService.instance;
  final dir = Directory.systemTemp.createTempSync('bhai');
  final offlineFile = File('${dir.path}/offline_db.json');
  final requests = <({String method, String table, dynamic body})>[];
  final replies = <String, (int, Object)>{};
  late HttpServer server;
  final now = DateTime.now();
  final savedStay = {
    ...stay(checkIn: DateTime(now.year, now.month, now.day - 60, 10)).toJson(),
    'created_at': longAgo.toIso8601String(),
  };

  Property newProperty(String name) => Property.fromJson({...property(''), 'name': name});

  List<String> uploads() =>
      [for (final r in requests) if (r.method == 'POST') r.table];

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (_) async => dir.path);
    server = await HttpServer.bind('127.0.0.1', 0);
    server.listen((req) async {
      final text = await utf8.decoder.bind(req).join();
      final table = req.uri.pathSegments.last;
      requests.add((
        method: req.method,
        table: table,
        body: text.isEmpty ? null : jsonDecode(text),
      ));
      final (status, body) = replies['${req.method} $table'] ?? (200, <Object>[]);
      req.response.statusCode = status;
      req.response.headers.contentType = ContentType.json;
      req.response.write(jsonEncode(body));
      await req.response.close();
    });

    final owner = Owner(
      id: me,
      fullName: 'T',
      mobileNo: '1',
      email: 't@example.com',
      subscriptionPlan: 'plan_699',
      createdAt: longAgo,
    );
    offlineFile.writeAsStringSync(jsonEncode({
      'cached_owner': owner.toJson(),
      'properties': [property('prop')],
      'rooms': {
        'prop': [roomJson(room('r1', 8000)), roomJson(room('r2', 12000))],
      },
      'stays': [savedStay],
    }));
    await db.initialize(url: 'http://127.0.0.1:${server.port}', anonKey: 'k');

    // A signed-in session that needs no network.
    String part(Object o) => base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
    final expires = now.add(const Duration(days: 1)).millisecondsSinceEpoch ~/ 1000;
    final token = '${part({'alg': 'HS256', 'typ': 'JWT'})}.${part({'sub': me, 'exp': expires})}.c2ln';
    await Supabase.instance.client.auth.recoverSession(jsonEncode({
      'access_token': token,
      'expires_in': 86400,
      'expires_at': expires,
      'refresh_token': 'r',
      'token_type': 'bearer',
      'user': {
        'id': me,
        'aud': 'authenticated',
        'app_metadata': {},
        'user_metadata': {},
        'created_at': longAgo.toIso8601String(),
      },
    }));
    expect(Supabase.instance.client.auth.currentSession, isNotNull);
    expect(db.currentOwnerId, me);
  });

  setUp(() async {
    replies
      ..clear()
      ..['GET owners'] = (200, {'id': me})
      ..['GET rooms'] = (200, [roomJson(room('r1', 8000)), roomJson(room('r2', 12000))])
      ..['GET stays'] = (200, [savedStay]);
    await db.syncPendingData();
    await db.discardRejectedSync();
    expect(db.pendingSyncCount, 0);
    requests.clear();
  });

  tearDownAll(() => server.close(force: true));

  group('uploads', () {
    test('database codes are not mistaken for being offline', () {
      for (final code in ['42501', '23503', '23505', '22P02', 'PGRST204', '413']) {
        expect(SupabaseService.isPermanentServerCode(code), isTrue, reason: code);
      }
      for (final code in ['08006', '40001', '53300', '57014', '500', '503', '429', '401', 'PGRST301', 'PGRST002']) {
        expect(SupabaseService.isPermanentServerCode(code), isFalse, reason: code);
      }
    });

    test('a refused payment is reported and not kept', () async {
      replies['POST payments'] = (403, {'code': '42501', 'message': 'denied'});
      await expectLater(db.addPayment(payment()), throwsA(isA<SaveRejectedException>()));
      expect(db.pendingSyncCount, 0);
      expect((await db.getPayments('s1')).where((p) => p.amount == 100), isEmpty);
    });

    test('a refused item does not block the ones behind it, and is kept for retry', () async {
      replies['POST properties'] = (503, {'code': '503', 'message': 'down'});
      final bad = await db.addProperty(newProperty('Bad'));
      await db.addPayment(payment());
      expect(db.pendingSyncCount, 2);

      replies['POST properties'] = (403, {'code': '42501', 'message': 'denied'});
      expect(await db.syncPendingData(), 1);
      expect(db.pendingSyncCount, 0);
      expect(db.rejectedSyncItems.single['data']['id'], bad.id);
      final saved = jsonDecode(offlineFile.readAsStringSync()) as Map;
      expect(saved['rejected_sync'], hasLength(1), reason: 'survives an app restart');

      replies.remove('POST properties');
      expect(await db.retryRejectedSync(), 1);
      expect(db.rejectedSyncItems, isEmpty);
    });

    test('saves that overlap never leave a broken offline file', () async {
      final saves = <Future<void>>[];
      for (var i = 0; i < 300; i++) {
        saves.add(db.discardRejectedSync());
        // Long and short contents in turn: overlapping writes left the end of a long one.
        db.rejectedSyncItems.add({'table': 'x', 'note': 'x' * (i.isEven ? 200000 : 10)});
        await Future<void>.delayed(Duration.zero);
        if (i % 10 == 9) {
          await Future.wait(saves);
          saves.clear();
          final saved = jsonDecode(offlineFile.readAsStringSync()) as Map;
          expect((saved['rejected_sync'] as List).single['note'], hasLength(10));
        }
      }
    });

    test('a change waits behind older ones it may depend on', () async {
      replies['POST properties'] = (503, {'code': '503', 'message': 'down'});
      final p = await db.addProperty(newProperty('Offline house'));
      requests.clear();
      await db.addRoom(room('', 5000, propertyId: p.id));
      expect(uploads(), isNot(contains('rooms')));

      replies.remove('POST properties');
      requests.clear();
      await db.syncPendingData();
      expect(uploads(), ['properties', 'rooms']);
    });

    test('a refresh keeps a property that is still waiting to upload', () async {
      replies['POST properties'] = (503, {'code': '503', 'message': 'down'});
      replies['GET properties'] = (200, [property('prop')]);
      await db.addProperty(newProperty('Waiting house'));
      await db.getProperties(); // starts the background refresh
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect((await db.getProperties()).map((p) => p.name), contains('Waiting house'));
    });

    test('a refused check-out leaves the guest checked in', () async {
      replies['PATCH stays'] = (403, {'code': '42501', 'message': 'denied'});
      await expectLater(db.checkOutStay('s1', DateTime.now()), throwsA(isA<SaveRejectedException>()));
      expect((await db.getStays()).firstWhere((s) => s.id == 's1').status, 'active');
    });
  });

  group('dates', () {
    test('an evening check-in reads back as the same day and time', () {
      final entered = DateTime(2026, 12, 1, 20);
      final sent = stay(checkIn: entered).toDatabaseJson()['check_in_date'] as String;
      final fromServer = Stay.fromJson({
        ...stay(checkIn: entered).toJson(),
        'check_in_date': '$sent+00:00', // how Postgres labels it
        'check_out_date': '2026-12-30T21:15:00+00:00',
      });
      expect(fromServer.checkInDate, entered);
      expect(fromServer.checkOutDate, DateTime(2026, 12, 30, 21, 15));
    });

    test('a payment time reads back unchanged', () {
      final p = Payment.fromJson({
        ...payment().toJson(),
        'id': 'x',
        'paid_at': '2026-12-01T20:00:00+00:00',
      });
      expect(p.paidAt, DateTime(2026, 12, 1, 20));
    });
  });

  group('rent after a room transfer', () {
    final start = DateTime(2026, 1, 1, 10);
    DateTime day(int n) => DateTime(2026, 1, 1 + n, 10);
    double due(int days, List<RentPeriod> history, {double rate = 12000, RentalBillingType type = RentalBillingType.monthly}) =>
        db.rentDueForStay(
          stay(checkIn: start, checkOut: day(days), rate: rate, history: history, type: type),
          room: room('r1', rate),
        );

    test('days before the move keep the old price', () {
      expect(due(60, [period(day(60), 8000)]), 16000);
      expect(due(90, [period(day(60), 8000)]), 16000 + 12000);
    });

    test('moving mid-month does not add a second minimum charge', () {
      expect(due(10, [period(day(10), 8000)]), 4000);
      expect(due(30, [period(day(10), 8000)]), 4000 + 6000);
      expect(due(30, [period(day(20), 8000)]), 8000);
    });

    test('several moves, daily rent and a move on the first day', () {
      expect(due(90, [period(day(30), 8000), period(day(60), 10000)]), 8000 + 10000 + 12000);
      expect(due(5, [period(day(2), 300, RentalBillingType.daily)], rate: 500, type: RentalBillingType.daily),
          2 * 300 + 3 * 500);
      expect(due(30, [period(day(0), 8000)]), 12000);
    });

    test('a check-out dated before the move stays at the old price', () {
      expect(due(30, [period(day(60), 8000)]), 8000);
    });

    test('no transfer is billed as before', () {
      expect(due(60, const []), 24000);
    });

    test('a refused transfer changes nothing; an accepted one uploads the history', () async {
      final before = db.getLocalBillingSummary('s1').totalAmountDue;
      expect(before, 16000);
      Future<void> move() => db.transferStayRoom(
            stayId: 's1',
            targetPropertyId: 'prop',
            targetRoomId: 'r2',
            newRate: 12000,
            transferDate: DateTime.now(),
          );
      Stay s1(List<Stay> all) => all.firstWhere((s) => s.id == 's1');

      replies['PATCH stays'] = (400, {'code': 'PGRST204', 'message': 'no such column'});
      await expectLater(move(), throwsA(isA<SaveRejectedException>()));
      expect(s1(await db.getStays()).roomId, 'r1');

      replies.remove('PATCH stays');
      requests.clear();
      await move();
      expect(s1(await db.getStays()).roomId, 'r2');
      expect(db.getLocalBillingSummary('s1').totalAmountDue, before);
      final sent = requests.firstWhere((r) => r.method == 'PATCH' && r.table == 'stays').body as Map;
      final history = (sent['rent_history'] as List).single as Map;
      expect(history['rate'], 8000);
      expect(history['room_id'], 'r1');
      expect(Stay.fromJson({...stay(checkIn: start).toJson(), ...sent}).rentHistory.single.minimumCharge, 4000);
    });
  });

  group('restoring a backup', () {
    Map<String, dynamic> backup() => {
          'properties': [property('b-prop'), property('prop')],
          'rooms': {
            'b-prop': [roomJson(room('b-room', 5000, propertyId: 'b-prop'))],
          },
          'persons': [
            {
              'id': 'b-guest',
              'name': 'G',
              'mobile_no': '1',
              'aadhaar_no': '1',
              'father_name': 'F',
              'police_station_circle': 'P',
              'person_photo': '',
              'address': 'a',
              'city': 'c',
              'state': 's',
              'pincode': '1',
              'dob': '1990-01-01',
              'is_blacklisted': false,
              'created_by_owner_id': me,
              'created_at': longAgo.toIso8601String(),
            },
          ],
          'stays': [
            {
              ...stay(checkIn: longAgo).toJson(),
              'id': 'b-stay',
              'person_id': 'b-guest',
              'room_id': 'b-room',
              'property_id': 'b-prop',
            },
          ],
          'payments': {
            'b-stay': [
              {...payment(stayId: 'b-stay').toJson(), 'id': 'b-pay'},
            ],
          },
        };

    test('uploads what was missing, parents first, and survives a refresh', () async {
      final stats = await db.importOfflineData(jsonEncode(backup()));
      expect((stats.properties, stats.rooms, stats.guests, stats.stays, stats.payments), (1, 1, 1, 1, 1));
      while (db.pendingSyncCount > 0) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(uploads(), ['properties', 'rooms', 'persons', 'stays', 'payments']);
      expect(db.rejectedSyncItems, isEmpty);

      final again = await db.importOfflineData(jsonEncode(backup()));
      expect(again.properties + again.rooms + again.guests + again.stays + again.payments, 0);
    });

    test('refuses a backup from another account', () async {
      final other = jsonEncode({
        'properties': [property('x', owner: 'someone-else')],
      });
      await expectLater(db.importOfflineData(other), throwsException);
      expect(db.pendingSyncCount, 0);
    });
  });
}
