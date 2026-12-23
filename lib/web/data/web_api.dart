import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../core/models/models.dart';
import '../../core/models/subscription_plan.dart';

/// Whether [owner] may use the web app: a paid plan with an end date in the future.
///
/// The database decides what data an account can reach; this only picks the screen.
bool hasWebAccess(Owner? owner, {DateTime? now}) {
  final expires = owner?.planExpiresAt;
  return owner != null &&
      expires != null &&
      SubscriptionPlanConfig.isPaidPlan(owner.subscriptionPlan) &&
      expires.isAfter(now ?? DateTime.now());
}

/// Thrown when the server changed nothing, for example because the record was
/// deleted or changed on another device.
class RecordChangedException implements Exception {
  const RecordChangedException();
}

/// The online storage, as the web app uses it. Unlike the phone app there is no
/// copy on the device: every change is finished only once the server has saved it.
abstract class WebApi {
  String? get userId;

  /// Fires when the user signs in or out, including in another browser tab.
  Stream<void> get authChanges;
  Future<void> signIn(String email, String password);
  Future<void> signOut();

  Future<Owner?> fetchOwner();
  Future<void> updateOwner(Map<String, dynamic> fields);
  Future<Owner?> ownerContact(String ownerId);

  Future<List<Property>> fetchProperties();
  Future<List<Room>> fetchRooms();
  Future<List<Stay>> fetchStays();
  Future<List<Payment>> fetchPayments();
  Future<List<Person>> fetchBlacklist();

  /// Adds a row and returns its id.
  Future<String> insert(String table, Map<String, dynamic> row);

  /// Throws [RecordChangedException] when no row has [id] and all of [where].
  Future<void> update(String table, String id, Map<String, dynamic> fields,
      {Map<String, String> where = const {}});
  Future<void> delete(String table, String id);

  Future<Person?> findByAadhaar(String aadhaar);
  Future<Person?> findBlacklisted({String? aadhaar, String? mobile});
  Future<GuestStayHistory?> activeStayOf(String personId);
  Future<List<GuestStayHistory>> stayHistory(String personId);
  Future<void> blacklist(String personId, String reason, ReportCategory type);
  Future<void> removeFromBlacklist(String personId);

  Future<String> uploadPhoto(String bucket, Uint8List jpeg);

  /// A link the browser can open, or null for photos that are not online.
  Future<String?> photoLink(String stored);
}

class SupabaseWebApi implements WebApi {
  SupabaseWebApi(this._client);

  final SupabaseClient _client;
  final Map<String, ({String url, DateTime expires})> _signed = {};

  /// The server sends at most 1000 rows at a time.
  static const _page = 1000;

  @override
  String? get userId => _client.auth.currentUser?.id;

  @override
  Stream<void> get authChanges => _client.auth.onAuthStateChange.where((s) =>
      s.event == AuthChangeEvent.signedIn ||
      s.event == AuthChangeEvent.signedOut ||
      s.event == AuthChangeEvent.initialSession);

  @override
  Future<void> signIn(String email, String password) =>
      _client.auth.signInWithPassword(email: email, password: password);

  /// Only this browser: the owner's phone stays signed in.
  @override
  Future<void> signOut() => _client.auth.signOut(scope: SignOutScope.local);

  @override
  Future<Owner?> fetchOwner() async {
    final id = userId;
    if (id == null) return null;
    final row = await _client.from('owners').select().eq('id', id).maybeSingle();
    return row == null ? null : Owner.fromJson(row);
  }

  @override
  Future<void> updateOwner(Map<String, dynamic> fields) => update('owners', userId!, fields);

  @override
  Future<Owner?> ownerContact(String ownerId) async {
    final rows = await _client.rpc('get_owner_contact', params: {'p_owner_id': ownerId}) as List;
    return rows.isEmpty ? null : Owner.fromJson(Map<String, dynamic>.from(rows.first as Map));
  }

  Future<List<Map<String, dynamic>>> _all(
      PostgrestTransformBuilder<List<Map<String, dynamic>>> Function() query) async {
    final rows = <Map<String, dynamic>>[];
    while (true) {
      final page = await query().range(rows.length, rows.length + _page - 1);
      rows.addAll(page);
      if (page.length < _page) return rows;
    }
  }

  @override
  Future<List<Property>> fetchProperties() async =>
      (await _all(() => _client.from('properties').select().eq('owner_id', userId!).order('id')))
          .map(Property.fromJson)
          .toList();

  @override
  Future<List<Room>> fetchRooms() async => (await _all(() => _client
          .from('rooms')
          .select('*, properties!inner(owner_id)')
          .eq('properties.owner_id', userId!)
          .order('id')))
      .map(Room.fromJson)
      .toList();

  @override
  Future<List<Stay>> fetchStays() async => (await _all(() => _client
          .from('stays')
          .select('*, persons(*)')
          .eq('owner_id', userId!)
          .order('id')))
      .map(Stay.fromJson)
      .toList();

  @override
  Future<List<Payment>> fetchPayments() async =>
      (await _all(() => _client.from('payments').select().eq('owner_id', userId!).order('id')))
          .map(Payment.fromJson)
          .toList();

  List<Person> _persons(dynamic rows) => (rows as List)
      .map((r) => Person.fromJson(Map<String, dynamic>.from(r as Map)))
      .toList();

  @override
  Future<List<Person>> fetchBlacklist() async => _persons(await _client.rpc('list_blacklisted'));

  @override
  Future<String> insert(String table, Map<String, dynamic> row) async {
    final id = const Uuid().v4();
    await _client.from(table).insert({...row, 'id': id});
    return id;
  }

  @override
  Future<void> update(String table, String id, Map<String, dynamic> fields,
      {Map<String, String> where = const {}}) async {
    var query = _client.from(table).update(fields).eq('id', id);
    where.forEach((column, value) => query = query.eq(column, value));
    if ((await query.select('id')).isEmpty) throw const RecordChangedException();
  }

  @override
  Future<void> delete(String table, String id) async {
    final rows = await _client.from(table).delete().eq('id', id).select('id');
    if (rows.isEmpty) throw const RecordChangedException();
  }

  @override
  Future<Person?> findByAadhaar(String aadhaar) async =>
      _persons(await _client.rpc('lookup_person', params: {'p_aadhaar': aadhaar})).firstOrNull;

  @override
  Future<Person?> findBlacklisted({String? aadhaar, String? mobile}) async =>
      _persons(await _client.rpc('check_blacklist', params: {
        'p_aadhaar': aadhaar,
        'p_mobile': mobile,
      })).firstOrNull;

  Future<List<GuestStayHistory>> _history(String function, String personId) async =>
      (await _client.rpc(function, params: {'p_person_id': personId}) as List)
          .map((r) => GuestStayHistory.fromJson(Map<String, dynamic>.from(r as Map)))
          .toList();

  @override
  Future<GuestStayHistory?> activeStayOf(String personId) async =>
      (await _history('get_active_stay_for_person', personId)).firstOrNull;

  @override
  Future<List<GuestStayHistory>> stayHistory(String personId) =>
      _history('get_guest_stay_history', personId);

  @override
  Future<void> blacklist(String personId, String reason, ReportCategory type) =>
      _client.rpc('blacklist_guest', params: {
        'p_person_id': personId,
        'p_reason': reason,
        'p_report_type': type.name,
      });

  @override
  Future<void> removeFromBlacklist(String personId) =>
      _client.rpc('unblacklist_guest', params: {'p_person_id': personId});

  @override
  Future<String> uploadPhoto(String bucket, Uint8List jpeg) async {
    final path = '$userId/${const Uuid().v4()}.jpg';
    await _client.storage.from(bucket).uploadBinary(path, jpeg,
        fileOptions: const FileOptions(contentType: 'image/jpeg'));
    return _client.storage.from(bucket).getPublicUrl(path);
  }

  @override
  Future<String?> photoLink(String stored) async {
    // Phones save a file path when a photo could not be uploaded.
    if (!stored.startsWith('http')) return null;
    const marker = '/storage/v1/object/public/aadhaar-photos/';
    final at = stored.indexOf(marker);
    if (at == -1) return stored;
    final known = _signed[stored];
    if (known != null && known.expires.isAfter(DateTime.now())) return known.url;
    final path = Uri.decodeComponent(stored.substring(at + marker.length).split('?').first);
    final url = await _client.storage.from('aadhaar-photos').createSignedUrl(path, 3600);
    _signed[stored] = (url: url, expires: DateTime.now().add(const Duration(minutes: 50)));
    return url;
  }
}
