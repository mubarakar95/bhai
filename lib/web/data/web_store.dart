import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/cash_to_receive.dart';
import '../../core/models/models.dart';
import '../../core/services/supabase_service.dart';
import '../../core/utils/image_optimizer.dart';
import 'web_api.dart';

enum WebPhase { starting, signedOut, needsPremium, loading, ready, failed }

final webStoreProvider =
    ChangeNotifierProvider<WebStore>((ref) => throw UnimplementedError('Set in main_web.dart'));

/// Everything the web app shows, read from the online storage. Each change is sent
/// to the server first and then read back, so the screen never shows unsaved data.
class WebStore extends ChangeNotifier {
  WebStore(this.api) {
    _auth = api.authChanges.listen((_) => _onAuthChange(), onError: (_) => _onAuthChange());
    _refresh = Timer.periodic(const Duration(minutes: 3), (_) => _refreshQuietly());
    unawaited(open());
  }

  final WebApi api;
  late final StreamSubscription<void> _auth;
  late final Timer _refresh;
  bool _disposed = false;

  WebPhase phase = WebPhase.starting;
  Owner? owner;
  List<Property> properties = [];
  List<Room> rooms = [];
  List<Stay> stays = [];
  List<Payment> payments = [];
  DateTime? updatedAt;

  /// This owner's guests who have been reported, by anyone. Other owners' guests are only
  /// looked up by number, when adding a guest.
  List<Person> get blacklist => {
        for (final s in stays)
          if (s.person?.isBlacklisted ?? false) s.personId: s.person!,
      }.values.toList();

  Map<String, List<Payment>> _paymentsByStay = {};
  Map<String, Property> _propertyById = {};
  Map<String, Room> _roomById = {};
  final Map<String, BillingSummary> _billing = {};

  /// Counts sign-ins and sign-outs, so a slow answer for one account is
  /// never shown to the next one.
  int _session = 0;
  int _load = 0;
  String? _openFor;

  @override
  void dispose() {
    _disposed = true;
    _auth.cancel();
    _refresh.cancel();
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  void _onAuthChange() {
    if (api.userId != _openFor || (api.userId == null && phase != WebPhase.signedOut)) {
      unawaited(open());
    }
  }

  /// Opens the signed-in account, or the sign-in page.
  Future<void> open() async {
    final session = ++_session;
    _clear();
    _openFor = api.userId;
    if (_openFor == null) {
      phase = WebPhase.signedOut;
      notifyListeners();
      return;
    }
    phase = WebPhase.loading;
    notifyListeners();
    try {
      final account = await api.fetchOwner();
      if (session != _session) return;
      owner = account;
      if (!hasWebAccess(account)) {
        phase = WebPhase.needsPremium;
      } else {
        await reload();
        if (session != _session) return;
        phase = WebPhase.ready;
      }
    } catch (e) {
      if (session != _session) return;
      debugPrint('Could not open the account: $e');
      phase = WebPhase.failed;
    }
    notifyListeners();
  }

  void _clear() {
    owner = null;
    properties = [];
    rooms = [];
    stays = [];
    payments = [];
    updatedAt = null;
    _index();
  }

  Future<void> signIn(String email, String password) => api.signIn(email, password);

  Future<void> signOut() async {
    await api.signOut();
    if (phase != WebPhase.signedOut) await open();
  }

  /// Reads everything again. Changes made on the phone show up here.
  Future<void> reload() async {
    final session = _session;
    final load = ++_load;
    final (o, p, r, s, pay) = await (
      api.fetchOwner(),
      api.fetchProperties(),
      api.fetchRooms(),
      api.fetchStays(),
      api.fetchPayments(),
    ).wait;
    // A newer read is already on its way, or someone else has signed in.
    if (session != _session || load != _load) return;
    owner = o;
    properties = p..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    rooms = r..sort(_byRoomNumber);
    stays = s..sort((a, b) => b.checkInDate.compareTo(a.checkInDate));
    payments = pay..sort((a, b) => b.paidAt.compareTo(a.paidAt));
    updatedAt = DateTime.now();
    _index();
    if (phase == WebPhase.ready && !hasWebAccess(o)) phase = WebPhase.needsPremium;
    notifyListeners();
  }

  Future<void> _refreshQuietly() async {
    if (phase != WebPhase.ready) return;
    try {
      await reload();
    } catch (e) {
      debugPrint('Refresh failed, will try again: $e');
    }
  }

  static int _byRoomNumber(Room a, Room b) {
    final na = int.tryParse(a.roomNumber), nb = int.tryParse(b.roomNumber);
    if (na != null && nb != null) return na.compareTo(nb);
    return a.roomNumber.toLowerCase().compareTo(b.roomNumber.toLowerCase());
  }

  void _index() {
    _propertyById = {for (final p in properties) p.id: p};
    _roomById = {for (final r in rooms) r.id: r};
    _paymentsByStay = {};
    for (final p in payments) {
      (_paymentsByStay[p.stayId] ??= []).add(p);
    }
    _billing.clear();
  }

  // --- Looking things up ---

  Property? property(String id) => _propertyById[id];
  Room? room(String id) => _roomById[id];
  Stay? stay(String id) => stays.where((s) => s.id == id).firstOrNull;
  List<Room> roomsOf(String propertyId) => rooms.where((r) => r.propertyId == propertyId).toList();
  List<Payment> paymentsOf(String stayId) => _paymentsByStay[stayId] ?? const [];
  List<Stay> get activeStays => stays.where((s) => s.status == 'active').toList();
  List<Stay> activeStaysIn(String roomId) =>
      stays.where((s) => s.status == 'active' && s.roomId == roomId).toList();

  /// Guests in the room now. Counted, because the saved number can be out of date.
  int occupancy(String roomId) => activeStaysIn(roomId).length;
  int freeBeds(Room r) =>
      r.status == RoomStatus.maintenance ? 0 : (r.capacity - occupancy(r.id)).clamp(0, r.capacity);

  /// The same rent rules as the phone app.
  BillingSummary billing(Stay stay) => _billing[stay.id] ??= _calculate(stay);

  BillingSummary _calculate(Stay stay, {DateTime? now}) {
    final due = SupabaseService.instance.rentDueForStay(stay, room: room(stay.roomId), now: now);
    final paid = paymentsOf(stay.id).fold(
        0.0, (sum, p) => p.paymentType == PaymentCategory.refund ? sum - p.amount : sum + p.amount);
    double money(double v) => double.parse(v.toStringAsFixed(2));
    return BillingSummary(
      stayId: stay.id,
      totalAmountDue: money(due),
      totalPaid: money(paid),
      pendingAmount: money(due - paid),
      lastCalculatedAt: DateTime.now(),
    );
  }

  List<CashToReceiveEntry> get cashToReceive => buildCashToReceiveEntries(
        stays: stays,
        billingFor: (id) => billing(stay(id)!),
        personFor: (s) => s.person,
        roomFor: (s) => room(s.roomId),
        propertyFor: (s) => property(s.propertyId),
      );

  // --- Changing things ---

  /// Runs [change], then reads everything back, also after a failure, because
  /// part of the change may have been saved.
  Future<T> _change<T>(Future<T> Function() change) async {
    try {
      return await change();
    } finally {
      try {
        await reload();
      } catch (e) {
        debugPrint('Saved, but could not refresh: $e');
      }
    }
  }

  Future<void> saveProperty(Property p) => _change(() async {
        final row = p.toJson();
        if (p.id.isEmpty) {
          await api.insert('properties', {...row, 'owner_id': api.userId});
        } else {
          await api.update('properties', p.id, row..remove('owner_id'));
        }
      });

  Future<void> deleteProperty(String id) => _change(() async {
        await _refuseIfOccupied((s) => s.propertyId == id);
        await api.delete('properties', id);
      });

  Future<void> saveRoom(Room r) => _change(() async {
        final row = r.toJson();
        if (r.id.isEmpty) {
          await api.insert('rooms', row);
        } else {
          final filled = occupancy(r.id);
          await api.update('rooms', r.id, {
            ...row,
            'current_occupancy': filled,
            'status': _roomStatus(r, filled),
          });
        }
      });

  Future<void> deleteRoom(String id) => _change(() async {
        await _refuseIfOccupied((s) => s.roomId == id);
        await api.delete('rooms', id);
      });

  /// Deleting a room or property also deletes its stays, so look for guests who
  /// were added on a phone a moment ago.
  Future<void> _refuseIfOccupied(bool Function(Stay) inside) async {
    if ((await api.fetchStays()).any((s) => s.status == 'active' && inside(s))) {
      throw const RoomOccupiedException();
    }
  }

  /// Checks a guest in. [person] without an id is a new guest.
  ///
  /// Returns false if the guest was checked in but [firstPayment] was not saved.
  Future<bool> checkIn({
    required Person person,
    required Room room,
    required DateTime checkInDate,
    required RentalBillingType billingType,
    required double rate,
    ({PaymentCategory type, double amount, String mode, String notes})? firstPayment,
  }) =>
      _change(() async {
        final latest = (await api.fetchStays()).where((s) => s.status == 'active');
        if (latest.where((s) => s.roomId == room.id).length >= room.capacity) {
          throw const RoomFullException();
        }
        if (person.id.isNotEmpty && latest.any((s) => s.personId == person.id)) {
          throw const AlreadyStayingException();
        }
        final personId = await _savePerson(person);
        final stayId = await api.insert('stays', {
          'person_id': personId,
          'room_id': room.id,
          'property_id': room.propertyId,
          'owner_id': api.userId,
          'check_in_date': checkInDate.toIso8601String(),
          'rental_type_used': billingType.name,
          'agreed_rate': rate,
          'status': 'active',
        });
        await _updateRoomCounts({room.id});
        if (firstPayment == null || firstPayment.amount <= 0) return true;
        try {
          await _insertPayment(
            stayId: stayId,
            personId: personId,
            type: firstPayment.type,
            amount: firstPayment.amount,
            mode: firstPayment.mode,
            paidAt: checkInDate,
            notes: firstPayment.notes.isEmpty ? 'Initial Check-in payment' : firstPayment.notes,
          );
          return true;
        } catch (e) {
          debugPrint('First payment failed: $e');
          return false;
        }
      });

  /// Saves the guest and returns their id. A guest another owner registered is a
  /// shared record: it is used as it is, never overwritten.
  Future<String> _savePerson(Person p) async {
    if (p.id.isEmpty) {
      return api.insert('persons', {..._personFields(p), 'created_by_owner_id': api.userId});
    }
    if (p.createdByOwnerId == api.userId) await api.update('persons', p.id, _personFields(p));
    return p.id;
  }

  /// Without the fields that only the server may set.
  Map<String, dynamic> _personFields(Person p) => p.toJson()
    ..remove('created_by_owner_id')
    ..remove('is_blacklisted')
    ..remove('blacklist_reason')
    ..remove('blacklisted_by')
    ..remove('blacklisted_at');

  Future<void> updateGuest(Person p) =>
      _change(() => api.update('persons', p.id, _personFields(p)));

  Future<void> deleteGuest(Person p) => _change(() async {
        final roomIds =
            stays.where((s) => s.personId == p.id && s.status == 'active').map((s) => s.roomId).toSet();
        await api.delete('persons', p.id);
        await _updateRoomCounts(roomIds);
      });

  /// Checks out at [at]. With [settleMode], also records the money that changed
  /// hands. Returns false if the guest was checked out but that was not saved.
  Future<bool> checkOut(Stay stay, {required DateTime at, String? settleMode}) =>
      _change(() async {
        await api.update('stays', stay.id,
            {'check_out_date': at.toIso8601String(), 'status': 'checked_out'},
            where: {'status': 'active'});
        await _updateRoomCounts({stay.roomId});
        if (settleMode == null) return true;
        final due = _calculate(stay, now: at).pendingAmount;
        if (due == 0) return true;
        try {
          await _insertPayment(
            stayId: stay.id,
            personId: stay.personId,
            type: due > 0 ? PaymentCategory.rent : PaymentCategory.refund,
            amount: due.abs(),
            mode: settleMode,
            paidAt: at,
            notes: due > 0
                ? 'Checkout settlement - dues collected'
                : 'Checkout settlement - refund to guest',
          );
          return true;
        } catch (e) {
          debugPrint('Settlement payment failed: $e');
          return false;
        }
      });

  Future<void> changeRent(Stay stay, double rate, RentalBillingType type) =>
      _change(() => api.update('stays', stay.id, {'agreed_rate': rate, 'rental_type_used': type.name}));

  Future<void> changeCheckInDate(Stay stay, DateTime date) =>
      _change(() => api.update('stays', stay.id, {'check_in_date': date.toIso8601String()}));

  Future<void> moveRoom(Stay stay,
          {required Room to,
          required double rate,
          required RentalBillingType billingType,
          required DateTime date}) =>
      _change(() async {
        final latest = await api.fetchStays();
        if (latest.where((s) => s.status == 'active' && s.roomId == to.id).length >= to.capacity) {
          throw const RoomFullException();
        }
        var until = date.isBefore(stay.checkInDate) ? stay.checkInDate : date;
        final last = stay.rentHistory.lastOrNull;
        if (last != null && until.isBefore(last.until)) until = last.until;
        final old = room(stay.roomId);
        await api.update('stays', stay.id, {
          'room_id': to.id,
          'property_id': to.propertyId,
          'agreed_rate': rate,
          'rental_type_used': billingType.name,
          'rent_history': [
            ...stay.rentHistory,
            RentPeriod(
              until: until,
              roomId: stay.roomId,
              rate: stay.agreedRate,
              rentalType: stay.rentalTypeUsed,
              minimumDays: old?.minimumDays ?? 0,
              minimumCharge: old?.minimumCharge ?? 0,
            ),
          ].map((p) => p.toJson()).toList(),
        }, where: {
          'status': 'active',
          'room_id': stay.roomId,
        });
        await _updateRoomCounts({stay.roomId, to.id});
      });

  Future<void> addPayment(Stay stay,
          {required PaymentCategory type,
          required double amount,
          required String mode,
          required DateTime paidAt,
          String notes = ''}) =>
      _change(() => _insertPayment(
            stayId: stay.id,
            personId: stay.personId,
            type: type,
            amount: amount,
            mode: mode,
            paidAt: paidAt,
            notes: notes.isEmpty ? null : notes,
          ));

  Future<void> _insertPayment({
    required String stayId,
    required String personId,
    required PaymentCategory type,
    required double amount,
    required String mode,
    required DateTime paidAt,
    String? notes,
  }) =>
      api.insert('payments', {
        'stay_id': stayId,
        'person_id': personId,
        'owner_id': api.userId,
        'payment_type': type.name,
        'amount': amount,
        'payment_mode': mode,
        'paid_at': paidAt.toIso8601String(),
        'notes': notes,
        'recorded_by': api.userId,
      });

  Future<void> blacklistGuest(String personId, String reason, ReportCategory type) =>
      _change(() => api.blacklist(personId, reason, type));

  Future<void> removeFromBlacklist(String personId) =>
      _change(() => api.removeFromBlacklist(personId));

  Future<void> updateProfile(Map<String, dynamic> fields) =>
      _change(() => api.updateOwner(fields));

  Future<String> uploadPhoto(String bucket, Uint8List bytes) async => api.uploadPhoto(
      bucket,
      await AppImageOptimizer.optimizeBytes(bytes,
          maxDimension: bucket == 'aadhaar-photos' ? 1280 : 512));

  static String _roomStatus(Room r, int filled) => filled >= r.capacity
      ? RoomStatus.full.name
      : (r.status == RoomStatus.maintenance ? RoomStatus.maintenance : RoomStatus.available).name;

  /// Keeps the saved guest count right for phones. They count again themselves,
  /// so a failure here is not worth stopping for.
  Future<void> _updateRoomCounts(Set<String> roomIds) async {
    try {
      final latest = (await api.fetchStays()).where((s) => s.status == 'active').toList();
      for (final r in rooms.where((r) => roomIds.contains(r.id))) {
        final filled = latest.where((s) => s.roomId == r.id).length;
        await api.update('rooms', r.id,
            {'current_occupancy': filled, 'status': _roomStatus(r, filled)});
      }
    } catch (e) {
      debugPrint('Could not update room counts: $e');
    }
  }
}

class RoomFullException implements Exception {
  const RoomFullException();
}

class RoomOccupiedException implements Exception {
  const RoomOccupiedException();
}

class AlreadyStayingException implements Exception {
  const AlreadyStayingException();
}
