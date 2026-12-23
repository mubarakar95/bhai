import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:room_rental/core/models/models.dart';
import 'package:room_rental/core/services/supabase_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Follows one owner whose plan ends and who later buys one, against a small local
/// server standing in for Supabase. The tests build on each other, in order.
const me = '11111111-1111-1111-1111-111111111111';
final longAgo = DateTime(2026, 1, 1).toIso8601String();

Map<String, dynamic> property(String id) => {
      'id': id, 'owner_id': me, 'name': 'House $id', 'address': 'a', 'city': 'Kollam',
      'state': 's', 'pincode': '1', 'property_type': 'PG', 'contact_no': '1',
      'photos': <String>[], 'created_at': longAgo,
    };

Map<String, dynamic> room(String id, String propertyId) => {
      'id': id, 'property_id': propertyId, 'room_number': id, 'capacity': 3,
      'current_occupancy': 1, 'rental_type': 'monthly', 'daily_rate': 0, 'monthly_rate': 8000,
      'hourly_rate': 0, 'minimum_days': 15, 'minimum_charge': 4000, 'status': 'available',
      'photos': <String>[], 'created_at': longAgo,
    };

Map<String, dynamic> person(String id) => {
      'id': id, 'name': 'Guest $id', 'mobile_no': '9000000001', 'aadhaar_no': '1234',
      'father_name': 'f', 'police_station_circle': 'p', 'address': 'a', 'city': 'c',
      'state': 's', 'pincode': '1', 'dob': '1990-01-01', 'person_photo': '',
      'is_blacklisted': false, 'created_by_owner_id': me, 'created_at': longAgo,
    };

Map<String, dynamic> stay(String id, String roomId, String propertyId) => {
      'id': id, 'person_id': 'g1', 'room_id': roomId, 'property_id': propertyId, 'owner_id': me,
      'check_in_date': longAgo, 'rental_type_used': 'monthly', 'agreed_rate': 8000,
      'status': 'active', 'created_at': longAgo, 'rent_history': <Object>[],
    };

Map<String, dynamic> payment(String id, String stayId) => {
      'id': id, 'stay_id': stayId, 'person_id': 'g1', 'owner_id': me, 'payment_type': 'rent',
      'amount': 500, 'payment_mode': 'cash', 'paid_at': longAgo, 'recorded_by': me,
      'created_at': longAgo,
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;
  final db = SupabaseService.instance;
  final dir = Directory.systemTemp.createTempSync('bhai_free');
  final requests = <({String method, String path, String body})>[];
  final tables = <String, List<Map<String, dynamic>>>{};
  var ownerRow = <String, dynamic>{};
  var online = true;
  late HttpServer server;
  late String session;

  Future<void> signIn() async => Supabase.instance.client.auth.recoverSession(session);
  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 400));
  Iterable<String> writes() =>
      requests.where((r) => r.method != 'GET').map((r) => '${r.method} ${r.path}');

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (_) async => dir.path);
    server = await HttpServer.bind('127.0.0.1', 0);
    server.listen((req) async {
      final body = latin1.decode([for (final chunk in await req.toList()) ...chunk]);
      final path = req.uri.pathSegments.last;
      requests.add((method: req.method, path: req.uri.path.split('/v1/').last, body: body));
      Object reply = <Object>[];
      if (req.uri.path.contains('/storage/')) reply = {'Key': 'k', 'Id': 'i'};
      if (req.method == 'GET') reply = path == 'owners' ? ownerRow : tables[path] ?? [];
      req.response.statusCode = online ? 200 : 503;
      req.response.headers.contentType = ContentType.json;
      req.response.write(jsonEncode(reply));
      await req.response.close();
    });

    ownerRow = {
      'id': me, 'full_name': 'T', 'mobile_no': '9', 'email': 't@example.com',
      'subscription_plan': 'plan_699', 'created_at': longAgo,
      'plan_expires_at': DateTime.now().subtract(const Duration(days: 1)).toIso8601String(),
    };
    tables
      ..['properties'] = [property('A'), property('B')]
      ..['rooms'] = [room('r1', 'A'), room('r2', 'B')]
      ..['persons'] = [person('g1')]
      ..['stays'] = [stay('s1', 'r1', 'A'), stay('s2', 'r2', 'B')]
      ..['payments'] = [payment('pay1', 's1')];

    await db.initialize(url: 'http://127.0.0.1:${server.port}', anonKey: 'k');
    String part(Object o) => base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
    final expires =
        DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch ~/ 1000;
    session = jsonEncode({
      'access_token':
          '${part({'alg': 'HS256', 'typ': 'JWT'})}.${part({'sub': me, 'exp': expires})}.c2ln',
      'expires_in': 86400, 'expires_at': expires, 'refresh_token': 'r', 'token_type': 'bearer',
      'user': {
        'id': me, 'aud': 'authenticated', 'app_metadata': {}, 'user_metadata': {},
        'created_at': longAgo,
      },
    });
    await signIn();
  });
  setUp(requests.clear);
  tearDownAll(() async {
    await server.close(force: true);
    dir.deleteSync(recursive: true);
  });

  test('when a plan ends, everything saved online is copied to the phone', () async {
    await db.getOwnerProfile();
    await settle();
    expect(db.isOnlineStorageAllowed, isFalse);

    online = false; // from here on the phone has to manage alone
    expect((await db.getProperties()).map((p) => p.id), ['A', 'B']);
    expect((await db.getRooms('B')).single.id, 'r2');
    expect((await db.getStays()).map((s) => s.id), ['s1', 's2']);
    expect((await db.getStays()).first.person?.name, 'Guest g1');
    expect((await db.getPayments('s1')).single.amount, 500);
    online = true;
  });

  test('nothing a free owner does reaches the server', () async {
    final added = await db.addProperty(Property.fromJson({...property(''), 'name': 'New'}));
    final photo = File('${dir.path}/camera.jpg')..writeAsBytesSync([1, 2, 3]);
    final photoPath = await db.uploadImage('person-photos', photo);
    expect(File(photoPath).existsSync(), isTrue);
    await db.addGuest(Person.fromJson({
      ...person('g9'), 'mobile_no': '9000000009', 'aadhaar_no': '999', 'person_photo': photoPath,
    }));
    await db.addPayment(Payment.fromJson({...payment('', 's1'), 'amount': 70}));
    await db.deleteProperty('B');
    await db.syncPendingData();
    await settle();

    expect(requests, isEmpty);
    expect((await db.getProperties()).map((p) => p.id), ['A', added.id]);
    expect((await db.getPayments('s1')).map((p) => p.amount), [70, 500]);
  });

  test('a free owner is not shown other owners\' records', () async {
    expect(await db.searchGuestByAadhaar('5555'), isNull);
    expect(await db.checkIfBlacklisted(aadhaar: '5555'), isNull);
    expect(await db.checkIfBlacklisted(mobile: '9111111111'), isNull);
    expect((await db.getActiveStayForPerson('g1'))?.propertyName, 'House A');
    expect(requests, isEmpty);
  });

  test('opening the app again does not bring back what was deleted', () async {
    await db.getOwnerProfile();
    await db.runDailyCalculationIfNeeded();
    await settle();
    expect((await db.getProperties()).length, 2);
    expect((await db.getStays()).map((s) => s.id), ['s1']);
    expect(writes(), isEmpty);
  });

  test('signing out keeps the records and photos on the phone for the same owner', () async {
    await db.signOut();
    expect(db.pendingSyncCount, 0);
    expect(await db.getProperties(), isEmpty);
    expect(Directory('${dir.path}/offline_photos').listSync(recursive: true).whereType<File>(),
        hasLength(1));

    await signIn();
    await db.getOwnerProfile();
    await settle();
    expect((await db.getProperties()).map((p) => p.name), ['House A', 'New']);
    expect((await db.getPayments('s1')).length, 2);
    expect(writes().where((w) => !w.contains('logout')), isEmpty);
  });

  test('buying a plan uploads everything that waited, photos included', () async {
    ownerRow = {
      ...ownerRow,
      'plan_expires_at': DateTime.now().add(const Duration(days: 365)).toIso8601String(),
    };
    await db.getOwnerProfile();
    await settle();
    expect(db.isOnlineStorageAllowed, isTrue);
    expect(db.pendingSyncCount, 0);
    expect(db.rejectedSyncItems, isEmpty);

    final sent = writes().toList();
    expect(sent.where((w) => w.startsWith('POST object/person-photos/$me/')), hasLength(1));
    expect(sent.where((w) => !w.contains('object/')),
        ['POST properties', 'POST persons', 'POST payments', 'DELETE properties']);
    final guest = jsonDecode(requests.firstWhere((r) => r.path == 'persons').body) as Map;
    expect(guest['person_photo'], startsWith('http://127.0.0.1'));
  });

  test('photo paths follow the app when an iPhone moves its folder', () {
    expect(
      SupabaseService.withCurrentPhotoFolder(
          '{"a":"/old/1/offline_photos/x/p.jpg","b":"https://s/offline_photos/q.jpg"}', '/new/2'),
      '{"a":"/new/2/offline_photos/x/p.jpg","b":"https://s/offline_photos/q.jpg"}',
    );
  });
}
