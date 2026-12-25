import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:room_rental/core/models/models.dart';
import 'package:room_rental/core/services/supabase_service.dart';
import 'package:room_rental/core/widgets/fraud_warning.dart';
import 'package:shared_preferences/shared_preferences.dart';

const me = '11111111-1111-1111-1111-111111111111';
const otherOwner = '22222222-2222-2222-2222-222222222222';

Map<String, dynamic> reportedGuest(String id, {String addedBy = otherOwner}) => {
      'id': id, 'name': 'Guest $id', 'mobile_no': '9000000001', 'aadhaar_no': id,
      'father_name': 'f', 'police_station_circle': 'p', 'address': 'a', 'city': 'c',
      'state': 's', 'pincode': '1', 'dob': '1990-01-01', 'person_photo': '',
      'is_blacklisted': true, 'blacklist_reason': 'r', 'blacklisted_by': otherOwner,
      'created_by_owner_id': addedBy, 'created_at': '2026-01-01T00:00:00',
    };

class _MockDb extends Mock implements SupabaseService {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;
  final db = SupabaseService.instance;
  final dir = Directory.systemTemp.createTempSync('bhai_fraud');
  final paths = <String>[];
  var online = true;
  var lateReport = false;
  late HttpServer server;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (_) async => dir.path);
    // What an earlier version left on the phone of a premium owner.
    File('${dir.path}/offline_db.json').writeAsStringSync(jsonEncode({
      'cached_owner': {
        'id': me, 'full_name': 'T', 'mobile_no': '9', 'email': 't@example.com',
        'subscription_plan': 'plan_699', 'created_at': '2026-01-01T00:00:00',
        'plan_expires_at': DateTime.now().add(const Duration(days: 90)).toIso8601String(),
      },
      'persons': [
        reportedGuest('stranger'),
        reportedGuest('added', addedBy: me),
        reportedGuest('stayed'),
      ],
      'stays': [
        {
          'id': 's1', 'person_id': 'stayed', 'room_id': 'r1', 'property_id': 'A', 'owner_id': me,
          'check_in_date': '2026-01-01T00:00:00', 'rental_type_used': 'monthly',
          'agreed_rate': 1, 'status': 'active', 'created_at': '2026-01-01T00:00:00',
        },
      ],
    }));
    server = await HttpServer.bind('127.0.0.1', 0);
    server.listen((req) async {
      paths.add(req.uri.pathSegments.last);
      final body = await utf8.decodeStream(req);
      req.response.statusCode = online ? 200 : 503;
      req.response.headers.contentType = ContentType.json;
      req.response.write(paths.last == 'check_blacklist'
          ? jsonEncode([
              if (lateReport && body.contains('late-stranger')) reportedGuest('late-stranger'),
              if (body.contains('"stranger"') || body.contains('9000000009'))
                {...reportedGuest('stranger'), if (!body.contains('"stranger"')) 'aadhaar_no': ''},
            ])
          : body);
      await req.response.close();
    });
    await db.initialize(url: 'http://127.0.0.1:${server.port}', anonKey: 'k');
  });
  tearDownAll(() async {
    await server.close(force: true);
    dir.deleteSync(recursive: true);
  });

  test("other owners' reported guests are not kept on the phone", () {
    expect(db.allCachedPersons.map((p) => p.id), ['added', 'stayed']);
  });

  test('a reported guest is found when their number is typed', () async {
    var notChecked = false;
    void onNotChecked() => notChecked = true;
    final found = await db.checkIfBlacklisted(aadhaar: 'stranger', onNotChecked: onNotChecked);
    expect(found?.blacklistReason, 'r');
    expect(await db.checkIfBlacklisted(aadhaar: 'good', onNotChecked: onNotChecked), isNull);
    expect(notChecked, isFalse);
    expect(paths.toSet(), {'check_blacklist'});
  });

  Person newGuest({String id = '', String aadhaar = 'good', String mobile = '9000000008'}) =>
      Person.fromJson({
        ...reportedGuest(aadhaar, addedBy: me),
        'id': id, 'name': 'New guest', 'mobile_no': mobile, 'is_blacklisted': false,
        'blacklist_reason': null, 'blacklisted_by': null,
      });

  test('a guest who only shares the mobile number keeps their own details', () async {
    final saved = await db.addGuest(newGuest(mobile: '9000000009'));
    expect(saved.id, isNot('stranger'));
    expect(saved.name, 'New guest');
    expect(saved.isBlacklisted, isFalse);
  });

  test('the same Aadhaar is the same person, unless this owner already has a record', () async {
    expect((await db.addGuest(newGuest(aadhaar: 'stranger'))).id, 'stranger');
    expect((await db.addGuest(newGuest(id: 'mine', aadhaar: 'stranger'))).id, 'mine');
  });

  test('a guest added without internet is checked later, and told about once', () async {
    online = false;
    var notChecked = false;
    expect(await db.checkIfBlacklisted(aadhaar: 'good', onNotChecked: () => notChecked = true), isNull);
    expect(notChecked, isTrue);
    await db.addGuest(newGuest(id: 'late', aadhaar: 'late-stranger'));
    expect(await db.findReportedAmongUncheckedGuests(), isEmpty);
    online = true;
    lateReport = true;
    final found = await db.findReportedAmongUncheckedGuests();
    expect(found.single.guest.id, 'late');
    expect(found.single.report.blacklistReason, 'r');
    expect(await db.findReportedAmongUncheckedGuests(), isEmpty);
  });

  testWidgets('a complete number warns once, and stopping warns again', (tester) async {
    final service = _MockDb();
    when(() => service.currentOwnerId).thenReturn(me);
    when(() => service.getOwnerById(any())).thenAnswer((_) async => null);
    when(() => service.checkIfBlacklisted(
            aadhaar: any(named: 'aadhaar'), mobile: any(named: 'mobile'), onNotChecked: any(named: 'onNotChecked')))
        .thenAnswer((i) async =>
            i.namedArguments[#mobile] == '9000000009' ? Person.fromJson(reportedGuest('stranger')) : null);
    final check = FraudCheck(service);
    final results = <bool>[];
    var mobile = '';
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.3)), child: child!),
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => results.add(await check.passes(context, mobile: mobile)),
          child: const Text('type'),
        ),
      ),
    ));
    Future<void> type(String number, [String? answer]) async {
      mobile = number;
      await tester.tap(find.text('type'));
      await tester.pumpAndSettle();
      if (answer == null) return;
      expect(find.textContaining('The mobile number is the same.'), findsOneWidget);
      await tester.ensureVisible(find.text(answer));
      await tester.tap(find.text(answer));
      await tester.pumpAndSettle();
    }

    await type('900000000');
    await type('90000 00009', 'Stop');
    await type('9000000009', 'Continue anyway');
    await type('9000000009');
    expect(results, [true, false, true, true]);
  });
}
