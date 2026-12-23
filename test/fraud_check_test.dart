import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:room_rental/core/services/supabase_service.dart';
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;
  final db = SupabaseService.instance;
  final dir = Directory.systemTemp.createTempSync('bhai_fraud');
  final paths = <String>[];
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
      req.response.headers.contentType = ContentType.json;
      req.response.write(jsonEncode([if (body.contains('"stranger"')) reportedGuest('stranger')]));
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

  test('the owner is told when there was no internet to check', () async {
    await server.close(force: true);
    var notChecked = false;
    expect(await db.checkIfBlacklisted(aadhaar: 'good', onNotChecked: () => notChecked = true), isNull);
    expect(notChecked, isTrue);
  });
}
