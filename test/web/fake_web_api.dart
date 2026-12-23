import 'dart:async';
import 'dart:typed_data';

import 'package:room_rental/core/models/models.dart';
import 'package:room_rental/web/data/web_api.dart';

/// Online storage held in memory, with made-up people. Rows have the same shape
/// as in the database, so what the web app sends is read back the same way.
class FakeWebApi implements WebApi {
  FakeWebApi({this.signedIn = true, String plan = 'plan_699', DateTime? expires}) {
    final now = DateTime.now();
    owner = {
      'id': me,
      'full_name': 'Rajan Pillai',
      'business_name': 'Pillai Lodge',
      'business_address': 'Beach Road, Kollam, Kerala',
      'mobile_no': '9847012345',
      'email': 'rajan@example.com',
      'subscription_plan': plan,
      'plan_expires_at': (expires ?? now.add(const Duration(days: 300))).toUtc().toIso8601String(),
    };
    tables['properties']!.addAll([_property('p1', 'Pillai Lodge', 'PG'), _property('p2', 'Lake View Hostel', 'hostel')]);
    tables['rooms']!.addAll([
      _room('r1', 'p1', '101', 3, 4500),
      _room('r2', 'p1', '102', 2, 6000),
      _room('r3', 'p1', '103', 1, 7000),
      _room('r4', 'p2', 'A1', 4, 3500),
    ]);
    const names = ['Suresh Das', 'Imran Sheikh', 'Bikash Roy', 'Anil Kumar', 'Ravi Oraon', 'Mohan Lal'];
    for (final (i, name) in names.indexed) {
      tables['persons']!.add(_person('g$i', name, '98460000${10 + i}', '${100000000000 + i}'));
    }
    DateTime ago(int days) => DateTime(now.year, now.month, now.day - days, 18, 30);
    tables['stays']!.addAll([
      _stay('s0', 'g0', 'r1', 'p1', ago(75), 4500),
      _stay('s1', 'g1', 'r1', 'p1', ago(40), 4500),
      _stay('s2', 'g2', 'r2', 'p1', ago(20), 6000),
      _stay('s3', 'g3', 'r3', 'p1', ago(10), 7000),
      _stay('s4', 'g4', 'r4', 'p2', ago(33), 3500),
      {
        ..._stay('s5', 'g5', 'r2', 'p1', ago(90), 6000),
        'status': 'checked_out',
        'check_out_date': ago(60).toIso8601String(),
      },
    ]);
    tables['payments']!.addAll([
      _payment('y0', 's0', 'g0', 4500, 'rent', ago(70)),
      _payment('y1', 's1', 'g1', 6750, 'rent', ago(5)),
      _payment('y2', 's2', 'g2', 2000, 'advance', ago(20)),
      _payment('y3', 's3', 'g3', 5000, 'deposit', ago(10)),
      _payment('y5', 's5', 'g5', 4000, 'rent', ago(60)),
    ]);
    tables['persons']!.add({
      ..._person('x1', 'Deepak Test', '9000011111', '999988887777'),
      'created_by_owner_id': 'other-owner',
      'is_blacklisted': true,
      'blacklist_reason': 'Left without paying two months of rent',
      'blacklisted_by': 'other-owner',
      'blacklisted_at': ago(100).toIso8601String(),
    });
  }

  static const me = 'owner-1';
  bool signedIn;
  bool offline = false;

  /// Tables whose inserts fail.
  final Set<String> refuse = {};
  int _ids = 0;
  late Map<String, dynamic> owner;
  final Map<String, List<Map<String, dynamic>>> tables = {
    for (final t in ['properties', 'rooms', 'persons', 'stays', 'payments']) t: [],
  };
  final _auth = StreamController<void>.broadcast();

  static const _created = '2026-01-01T00:00:00Z';

  static Map<String, dynamic> _property(String id, String name, String type) => {
        'id': id, 'owner_id': me, 'name': name, 'address': 'Beach Road', 'city': 'Kollam', 'state': 'Kerala',
        'pincode': '691001', 'property_type': type, 'contact_no': '9847012345', 'photos': [], 'created_at': _created,
      };
  static Map<String, dynamic> _room(String id, String property, String number, int beds, num rent) => {
        'id': id, 'property_id': property, 'room_number': number, 'capacity': beds, 'current_occupancy': 0,
        'rental_type': 'monthly', 'monthly_rate': rent, 'daily_rate': 0, 'hourly_rate': 0, 'minimum_days': 15,
        'minimum_charge': rent / 2, 'status': 'available', 'photos': [], 'created_at': _created,
      };
  static Map<String, dynamic> _person(String id, String name, String mobile, String aadhaar) => {
        'id': id, 'name': name, 'mobile_no': mobile, 'aadhaar_no': aadhaar, 'father_name': 'Father of $name',
        'police_station_circle': 'Patna PS', 'person_photo': '', 'address': 'Main Road', 'city': 'Patna',
        'state': 'Bihar', 'pincode': '800001', 'dob': '1994-05-06', 'is_blacklisted': false,
        'created_by_owner_id': me, 'created_at': _created,
      };
  static Map<String, dynamic> _stay(String id, String person, String room, String property, DateTime from, num rate) => {
        'id': id, 'person_id': person, 'room_id': room, 'property_id': property, 'owner_id': me,
        'check_in_date': from.toIso8601String(), 'rental_type_used': 'monthly', 'agreed_rate': rate,
        'status': 'active', 'created_at': _created, 'rent_history': [],
      };
  static Map<String, dynamic> _payment(String id, String stay, String person, num amount, String type, DateTime at) => {
        'id': id, 'stay_id': stay, 'person_id': person, 'owner_id': me, 'payment_type': type, 'amount': amount,
        'payment_mode': 'cash', 'paid_at': at.toIso8601String(), 'recorded_by': me, 'created_at': _created,
      };

  Future<T> _answer<T>(T Function() read) async {
    await Future<void>.delayed(Duration.zero);
    if (offline) throw Exception('Failed to fetch');
    return read();
  }

  Map<String, dynamic>? row(String table, String id) =>
      tables[table]!.where((r) => r['id'] == id).firstOrNull;

  @override
  String? get userId => signedIn ? me : null;
  @override
  Stream<void> get authChanges => _auth.stream;
  @override
  Future<void> signIn(String email, String password) => _answer(() {
        signedIn = true;
        _auth.add(null);
      });
  @override
  Future<void> signOut() async {
    signedIn = false;
    _auth.add(null);
  }

  @override
  Future<Owner?> fetchOwner() => _answer(() => Owner.fromJson(owner));
  @override
  Future<void> updateOwner(Map<String, dynamic> fields) => _answer(() => owner.addAll(fields));
  @override
  Future<Owner?> ownerContact(String ownerId) => _answer(() => Owner(
      id: ownerId, fullName: 'Thomas Varghese', mobileNo: '9895011111', email: '', subscriptionPlan: 'free', createdAt: DateTime(2026)));

  @override
  Future<List<Property>> fetchProperties() => _answer(() => tables['properties']!.map(Property.fromJson).toList());
  @override
  Future<List<Room>> fetchRooms() => _answer(() => tables['rooms']!.map(Room.fromJson).toList());
  @override
  Future<List<Stay>> fetchStays() => _answer(() => [
        for (final s in tables['stays']!) Stay.fromJson({...s, 'persons': row('persons', s['person_id'] as String)}),
      ]);
  @override
  Future<List<Payment>> fetchPayments() => _answer(() => tables['payments']!.map(Payment.fromJson).toList());
  @override
  Future<List<Person>> fetchBlacklist() => _answer(
      () => tables['persons']!.where((p) => p['is_blacklisted'] == true).map(Person.fromJson).toList());

  @override
  Future<String> insert(String table, Map<String, dynamic> row) => _answer(() {
        if (refuse.contains(table)) throw Exception('refused');
        final id = 'new-${_ids++}';
        tables[table]!.add({'created_at': _created, ...row, 'id': id});
        return id;
      });
  @override
  Future<void> update(String table, String id, Map<String, dynamic> fields,
          {Map<String, String> where = const {}}) =>
      _answer(() {
        final r = row(table, id);
        if (r == null || where.entries.any((e) => r[e.key] != e.value)) throw const RecordChangedException();
        r.addAll(fields);
      });
  @override
  Future<void> delete(String table, String id) => _answer(() {
        if (row(table, id) == null) throw const RecordChangedException();
        void remove(String t, bool Function(Map<String, dynamic>) test) => tables[t]!.removeWhere(test);
        remove(table, (r) => r['id'] == id);
        if (table == 'properties') remove('rooms', (r) => r['property_id'] == id);
        remove('stays', (s) => row('rooms', s['room_id'] as String) == null || row('persons', s['person_id'] as String) == null);
        remove('payments', (p) => row('stays', p['stay_id'] as String) == null);
      });

  @override
  Future<Person?> findByAadhaar(String aadhaar) =>
      _answer(() => tables['persons']!.where((p) => p['aadhaar_no'] == aadhaar).map(Person.fromJson).firstOrNull);
  @override
  Future<Person?> findBlacklisted({String? aadhaar, String? mobile}) => _answer(() => tables['persons']!
      .where((p) => p['is_blacklisted'] == true && (p['aadhaar_no'] == aadhaar || p['mobile_no'] == mobile))
      .map(Person.fromJson)
      .firstOrNull);
  @override
  Future<GuestStayHistory?> activeStayOf(String personId) async => null;
  @override
  Future<List<GuestStayHistory>> stayHistory(String personId) async => [];
  @override
  Future<void> blacklist(String personId, String reason, ReportCategory type) => _answer(() => row('persons', personId)!
      .addAll({'is_blacklisted': true, 'blacklist_reason': reason, 'blacklisted_by': me, 'blacklisted_at': DateTime.now().toIso8601String()}));
  @override
  Future<void> removeFromBlacklist(String personId) =>
      _answer(() => row('persons', personId)!.addAll({'is_blacklisted': false, 'blacklisted_by': null}));
  @override
  Future<String> uploadPhoto(String bucket, Uint8List jpeg) => _answer(() => 'photo-in-$bucket');
  @override
  Future<String?> photoLink(String stored) async => null;
}
