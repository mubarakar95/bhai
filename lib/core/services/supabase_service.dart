import 'package:flutter/foundation.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../models/models.dart';
import '../models/subscription_plan.dart';
import '../utils/image_optimizer.dart';
import '../l10n/app_language.dart';

/// The server refused a change, so it was not saved.
class SaveRejectedException implements Exception {
  final Object cause;
  SaveRejectedException(this.cause);

  @override
  String toString() =>
      tr('This was not saved. The server did not accept it. Please check the details and try again.');
}

class SupabaseService {
  static final SupabaseService instance = SupabaseService._internal();
  SupabaseService._internal();

  bool _useMock = true;
  bool get isUsingMock => _useMock;

  // Local Mock Data Stores
  final List<Owner> _mockOwners = [];
  final List<Property> _mockProperties = [];
  final List<Room> _mockRooms = [];
  final List<Person> _mockPersons = [];
  final List<Stay> _mockStays = [];
  final List<Payment> _mockPayments = [];
  final List<BillingSummary> _mockBillingSummaries = [];
  final List<ReportsLog> _mockReportsLog = [];

  // Offline Real-Mode Cache Stores
  Owner? _cachedOwner;
  final List<Property> _cachedProperties = [];
  final Map<String, List<Room>> _cachedRooms = {};
  final List<Person> _cachedPersons = [];
  final List<Stay> _cachedStays = [];
  final Map<String, List<Payment>> _cachedPayments = {};
  final List<Map<String, dynamic>> _pendingSyncQueue = [];

  DateTime? _lastPropertiesSync;
  DateTime? _lastStaysSync;
  final Map<String, DateTime> _lastRoomsSync = {};
  final Map<String, DateTime> _lastPaymentsSync = {};

  /// Whether this owner's records may be saved online. Free owners keep everything on the
  /// phone: their changes wait in the upload queue and are sent if they buy a plan. The
  /// server applies the same rule (has_active_plan), so this is not the security check.
  bool get isOnlineStorageAllowed =>
      _useMock || _cachedOwner == null || !SubscriptionPlanConfig.isFreeTier(_cachedOwner);

  /// The free owner whose online records have all been copied to this phone. From then on
  /// the phone is the only up-to-date copy, so it is never refreshed from the server.
  String? _phoneOnlyOwnerId;

  bool get _isPhoneOnly =>
      !isOnlineStorageAllowed && _phoneOnlyOwnerId != null && _phoneOnlyOwnerId == currentOwnerId;

  int get pendingSyncCount => _pendingSyncQueue.length;
  List<Person> get allCachedPersons => _useMock ? List.unmodifiable(_mockPersons) : List.unmodifiable(_cachedPersons);

  String? _currentOwnerId;

  Future<void> initialize({String? url, String? anonKey}) async {
    // Always load offline persistent cache on startup
    await _loadOfflineDataFromDisk();

    if (url != null && anonKey != null && url.isNotEmpty && anonKey.isNotEmpty && !url.contains('YOUR_')) {
      try {
        await Supabase.initialize(
          url: url,
          anonKey: anonKey,
        );
        _useMock = false;
        // Trigger non-blocking sync queue flush in the background
        _processPendingSyncQueue();
        // Periodic background cloud sync timer (every 3 minutes)
        Timer.periodic(const Duration(minutes: 3), (timer) {
          if (!_useMock && _pendingSyncQueue.isNotEmpty) {
            _processPendingSyncQueue();
          }
        });
      } catch (e) {
        debugPrint('Supabase init failed: $e');
        // Never silently fall back to demo data in a release build: the user would
        // be looking at fake records (and a login that ignores passwords).
        if (!kDebugMode) rethrow;
        _useMock = true;
        await _loadMockDataFromDisk();
      }
    } else {
      _useMock = true;
      await _loadMockDataFromDisk();
    }
  }

  void _setupMockData() {
    _mockOwners.clear();
    _mockProperties.clear();
    _mockRooms.clear();
    _mockPersons.clear();
    _mockStays.clear();
    _mockPayments.clear();
    _mockBillingSummaries.clear();
    _mockReportsLog.clear();

    // Add Mock Owner
    _currentOwnerId = '11111111-1111-1111-1111-111111111111';
    _mockOwners.add(Owner(
      id: _currentOwnerId!,
      fullName: 'Rajesh Kumar',
      businessName: 'Royal PG & Hostels',
      businessAddress: 'Plot 45, Sector 62, Noida, Uttar Pradesh - 201301',
      mobileNo: '+919876543210',
      email: 'owner1@test.com',
      subscriptionPlan: 'free',
      createdAt: DateTime.now().subtract(const Duration(days: 30)),
    ));

    // Add Mock Properties
    final prop1 = Property(
      id: 'a1111111-1111-1111-1111-111111111111',
      ownerId: _currentOwnerId!,
      name: 'Royal PG Sector 62',
      address: 'Plot 45, Sector 62',
      city: 'Noida',
      state: 'Uttar Pradesh',
      pincode: '201301',
      propertyType: 'PG',
      contactNo: '+919876543210',
      photos: ['https://images.unsplash.com/photo-1555854877-bab0e564b8d5'],
      createdAt: DateTime.now().subtract(const Duration(days: 30)),
    );
    _mockProperties.add(prop1);

    // Add Mock Rooms
    final room1 = Room(
      id: 'r1111111-1111-1111-1111-111111111111',
      propertyId: prop1.id,
      roomNumber: '101-A',
      capacity: 2,
      currentOccupancy: 1,
      rentalType: 'monthly',
      dailyRate: 0.00,
      monthlyRate: 0.00,
      hourlyRate: 0.00,
      status: RoomStatus.available,
      photos: [],
      createdAt: DateTime.now().subtract(const Duration(days: 30)),
    );
    final room2 = Room(
      id: 'r2222222-2222-2222-2222-222222222222',
      propertyId: prop1.id,
      roomNumber: '102-B',
      capacity: 1,
      currentOccupancy: 1,
      rentalType: 'monthly',
      dailyRate: 0.00,
      monthlyRate: 0.00,
      hourlyRate: 0.00,
      status: RoomStatus.full,
      photos: [],
      createdAt: DateTime.now().subtract(const Duration(days: 30)),
    );
    _mockRooms.addAll([room1, room2]);

    // Add Mock Persons
    final guest1 = Person(
      id: 'g1111111-1111-1111-1111-111111111111',
      name: 'Amit Sharma',
      mobileNo: '+919999999901',
      aadhaarNo: '123456789012',
      fatherName: 'Vijay Sharma',
      policeStationCircle: 'Sector 58 Police Station',
      address: 'Sector 15, Near Metro',
      city: 'Noida',
      state: 'Uttar Pradesh',
      pincode: '201301',
      dob: DateTime(1995, 5, 15),
      isBlacklisted: false,
      createdByOwnerId: _currentOwnerId!,
      personPhoto: 'https://images.unsplash.com/photo-1500648767791-00dcc994a43e',
      createdAt: DateTime.now().subtract(const Duration(days: 10)),
    );
    final guest2 = Person(
      id: 'g2222222-2222-2222-2222-222222222222',
      name: 'Rohan Verma',
      mobileNo: '+919999999902',
      aadhaarNo: '987654321098',
      fatherName: 'Suresh Verma',
      policeStationCircle: 'Indiranagar Police Station',
      address: 'Koramangala 4th Block',
      city: 'Bengaluru',
      state: 'Karnataka',
      pincode: '560034',
      dob: DateTime(1998, 11, 20),
      isBlacklisted: false,
      createdByOwnerId: _currentOwnerId!,
      personPhoto: 'https://images.unsplash.com/photo-1535713875002-d1d0cf377fde',
      createdAt: DateTime.now().subtract(const Duration(days: 45)),
    );
    final guest3 = Person(
      id: 'g3333333-3333-3333-3333-333333333333',
      name: 'Vijay Mallya',
      mobileNo: '+919999999903',
      aadhaarNo: '111122223333',
      fatherName: 'Vittal Mallya',
      policeStationCircle: 'CBI Special Circle',
      address: 'UB City, Lavelle Road',
      city: 'Bengaluru',
      state: 'Karnataka',
      pincode: '560001',
      dob: DateTime(1955, 12, 18),
      isBlacklisted: true,
      blacklistReason: 'Absconded with dues and property damage',
      blacklistedBy: _currentOwnerId,
      blacklistedAt: DateTime.now().subtract(const Duration(days: 20)),
      createdByOwnerId: '22222222-2222-2222-2222-222222222222',
      personPhoto: 'https://images.unsplash.com/photo-1560250097-0b93528c311a',
      createdAt: DateTime.now().subtract(const Duration(days: 30)),
    );
    _mockPersons.addAll([guest1, guest2, guest3]);

    // Add Mock Stays
    final stay1 = Stay(
      id: 's1111111-1111-1111-1111-111111111111',
      personId: guest1.id,
      roomId: room1.id,
      propertyId: prop1.id,
      ownerId: _currentOwnerId!,
      checkInDate: DateTime.now().subtract(const Duration(days: 5)),
      rentalTypeUsed: RentalBillingType.monthly,
      agreedRate: 8000.00,
      status: 'active',
      createdAt: DateTime.now().subtract(const Duration(days: 5)),
      person: guest1,
      room: room1,
    );
    final stay2 = Stay(
      id: 's2222222-2222-2222-2222-222222222222',
      personId: guest2.id,
      roomId: room2.id,
      propertyId: prop1.id,
      ownerId: _currentOwnerId!,
      checkInDate: DateTime.now().subtract(const Duration(days: 45)),
      checkOutDate: DateTime.now().subtract(const Duration(days: 15)),
      rentalTypeUsed: RentalBillingType.monthly,
      agreedRate: 10000.00,
      status: 'checked_out',
      createdAt: DateTime.now().subtract(const Duration(days: 45)),
      person: guest2,
      room: room2,
    );
    _mockStays.addAll([stay1, stay2]);

    // Add Mock Payments
    _mockPayments.add(Payment(
      id: 'p1111111-1111-1111-1111-111111111111',
      stayId: stay1.id,
      personId: guest1.id,
      ownerId: _currentOwnerId!,
      paymentType: PaymentCategory.deposit,
      amount: 2000.00,
      paymentMode: 'upi',
      paidAt: DateTime.now().subtract(const Duration(days: 5)),
      notes: 'Security deposit',
      recordedBy: _currentOwnerId!,
      createdAt: DateTime.now().subtract(const Duration(days: 5)),
    ));
    _mockPayments.add(Payment(
      id: 'p2222222-2222-2222-2222-222222222222',
      stayId: stay1.id,
      personId: guest1.id,
      ownerId: _currentOwnerId!,
      paymentType: PaymentCategory.advance,
      amount: 3000.00,
      paymentMode: 'upi',
      paidAt: DateTime.now().subtract(const Duration(days: 5)),
      notes: 'Rent advance',
      recordedBy: _currentOwnerId!,
      createdAt: DateTime.now().subtract(const Duration(days: 5)),
    ));

    _mockPayments.add(Payment(
      id: 'p3333333-3333-3333-3333-333333333333',
      stayId: stay2.id,
      personId: guest2.id,
      ownerId: _currentOwnerId!,
      paymentType: PaymentCategory.deposit,
      amount: 5000.00,
      paymentMode: 'bank_transfer',
      paidAt: DateTime.now().subtract(const Duration(days: 45)),
      notes: 'Deposit',
      recordedBy: _currentOwnerId!,
      createdAt: DateTime.now().subtract(const Duration(days: 45)),
    ));
    _mockPayments.add(Payment(
      id: 'p4444444-4444-4444-4444-444444444444',
      stayId: stay2.id,
      personId: guest2.id,
      ownerId: _currentOwnerId!,
      paymentType: PaymentCategory.rent,
      amount: 10000.00,
      paymentMode: 'cash',
      paidAt: DateTime.now().subtract(const Duration(days: 15)),
      notes: 'Full month rent payment & settlement',
      recordedBy: _currentOwnerId!,
      createdAt: DateTime.now().subtract(const Duration(days: 15)),
    ));
    _mockPayments.add(Payment(
      id: 'p5555555-5555-5555-5555-555555555555',
      stayId: stay2.id,
      personId: guest2.id,
      ownerId: _currentOwnerId!,
      paymentType: PaymentCategory.refund,
      amount: 5000.00,
      paymentMode: 'upi',
      paidAt: DateTime.now().subtract(const Duration(days: 15)),
      notes: 'Refund of deposit at checkout',
      recordedBy: _currentOwnerId!,
      createdAt: DateTime.now().subtract(const Duration(days: 15)),
    ));

    _recalculateMockBilling(stay1.id);
    _recalculateMockBilling(stay2.id);
  }

  Future<void> _loadMockDataFromDisk() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/mock_db.json');
      if (!await file.exists()) {
        _setupMockData();
        await _saveMockDataToDisk();
        return;
      }

      final content = await file.readAsString();
      if (content.trim().isEmpty) {
        _setupMockData();
        await _saveMockDataToDisk();
        return;
      }

      final data = jsonDecode(content) as Map<String, dynamic>;

      _mockOwners.clear();
      _mockProperties.clear();
      _mockRooms.clear();
      _mockPersons.clear();
      _mockStays.clear();
      _mockPayments.clear();
      _mockBillingSummaries.clear();

      _currentOwnerId = data['current_owner_id'] as String?;
      if (_currentOwnerId == null) {
        try {
          final prefs = await SharedPreferences.getInstance();
          _currentOwnerId = prefs.getString('persisted_mock_owner_id');
        } catch (_) {}
      }

      if (data['owners'] != null) {
        for (var json in (data['owners'] as List)) {
          _mockOwners.add(Owner.fromJson(Map<String, dynamic>.from(json)));
        }
      }

      if (data['properties'] != null) {
        for (var json in (data['properties'] as List)) {
          _mockProperties.add(Property.fromJson(Map<String, dynamic>.from(json)));
        }
      }

      if (data['rooms'] != null) {
        for (var json in (data['rooms'] as List)) {
          _mockRooms.add(Room.fromJson(Map<String, dynamic>.from(json)));
        }
      }

      if (data['persons'] != null) {
        for (var json in (data['persons'] as List)) {
          _mockPersons.add(Person.fromJson(Map<String, dynamic>.from(json)));
        }
      }

      if (data['stays'] != null) {
        for (var json in (data['stays'] as List)) {
          final map = Map<String, dynamic>.from(json);
          final stay = Stay.fromJson(map);
          final person = _mockPersons.firstWhere(
            (p) => p.id == stay.personId,
            orElse: () => stay.person ?? Person(
              id: stay.personId,
              name: 'Guest',
              mobileNo: '',
              aadhaarNo: '',
              fatherName: '',
              policeStationCircle: '',
              personPhoto: '',
              address: '',
              city: '',
              state: '',
              pincode: '',
              dob: DateTime.now(),
              isBlacklisted: false,
              createdByOwnerId: stay.ownerId,
              createdAt: DateTime.now(),
            ),
          );
          final room = _mockRooms.firstWhere(
            (r) => r.id == stay.roomId,
            orElse: () => stay.room ?? Room(
              id: stay.roomId,
              propertyId: stay.propertyId,
              roomNumber: 'N/A',
              capacity: 1,
              currentOccupancy: 0,
              rentalType: 'monthly',
              dailyRate: 0,
              monthlyRate: 0,
              hourlyRate: 0,
              status: RoomStatus.available,
              photos: [],
              createdAt: DateTime.now(),
            ),
          );
          _mockStays.add(Stay(
            id: stay.id,
            personId: stay.personId,
            roomId: stay.roomId,
            propertyId: stay.propertyId,
            ownerId: stay.ownerId,
            checkInDate: stay.checkInDate,
            checkOutDate: stay.checkOutDate,
            rentalTypeUsed: stay.rentalTypeUsed,
            agreedRate: stay.agreedRate,
            status: stay.status,
            createdAt: stay.createdAt,
            rentHistory: stay.rentHistory,
            person: person,
            room: room,
          ));
        }
      }

      if (data['payments'] != null) {
        for (var json in (data['payments'] as List)) {
          _mockPayments.add(Payment.fromJson(Map<String, dynamic>.from(json)));
        }
      }

      for (var stay in _mockStays) {
        _recalculateMockBilling(stay.id);
      }
    } catch (e) {
      debugPrint('Error loading mock data from disk: $e');
      _setupMockData();
      await _saveMockDataToDisk();
    }
  }

  Future<void> _saveMockDataToDisk() async {
    if (!_useMock) return;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/mock_db.json');

      final data = {
        'current_owner_id': _currentOwnerId,
        'owners': _mockOwners.map((o) {
          final m = o.toJson();
          m['created_at'] = o.createdAt.toIso8601String();
          return m;
        }).toList(),
        'properties': _mockProperties.map((p) {
          final m = p.toJson();
          m['id'] = p.id;
          m['created_at'] = p.createdAt.toIso8601String();
          return m;
        }).toList(),
        'rooms': _mockRooms.map((r) {
          final m = r.toJson();
          m['id'] = r.id;
          m['created_at'] = r.createdAt.toIso8601String();
          return m;
        }).toList(),
        'persons': _mockPersons.map((p) {
          final m = p.toJson();
          m['id'] = p.id;
          m['created_at'] = p.createdAt.toIso8601String();
          return m;
        }).toList(),
        'stays': _mockStays.map((s) {
          final m = s.toJson();
          m['id'] = s.id;
          m['created_at'] = s.createdAt.toIso8601String();
          return m;
        }).toList(),
        'payments': _mockPayments.map((p) {
          final m = p.toJson();
          m['id'] = p.id;
          m['created_at'] = p.createdAt.toIso8601String();
          return m;
        }).toList(),
      };

      await file.writeAsString(jsonEncode(data));
    } catch (e) {
      debugPrint('Error saving mock data to disk: $e');
    }
  }

  /// Number of billable days of a stay, counted by CALENDAR DATE (time of day is
  /// ignored, so the figure is stable for the whole day and does not tick over at the
  /// hour the guest checked in). Checking in and out on the same date is 1 day;
  /// 1 Jan -> 31 Jan is 30 days, 1 Jan -> 1 Feb is 31 days.
  static int stayDaysBetween(DateTime start, DateTime end) {
    final a = DateTime.utc(start.year, start.month, start.day);
    final b = DateTime.utc(end.year, end.month, end.day);
    return max(1, b.difference(a).inDays);
  }

  /// Monthly rent for a stay of [stayDays] days (day 1 = check-in day).
  ///
  /// [minDays] / [minCharge] come from the room (defaults: 15 days and half the
  /// monthly rent - used here too whenever a room's value is blank / 0):
  ///   day 1..minDays     -> minCharge                (short stay)
  ///   day minDays+1..31  -> 1 month                  (the 31st day is still 1 month)
  ///   then, per extra 30-day cycle:
  ///     extra 0..1 days  -> no extra charge
  ///     extra 2..minDays -> + minCharge              (e.g. day 32..45 = 1.5 months)
  ///     more than that   -> + a full month           (e.g. day 46 = 2 months)
  double calculateMonthlyRentDue({
    required double agreedRate,
    required int stayDays,
    required int minDays,
    required double minCharge,
  }) {
    final shortDays = minDays > 0 ? minDays : 15;
    final shortCharge = minCharge > 0 ? minCharge : agreedRate / 2;

    if (stayDays <= shortDays) return shortCharge;
    if (stayDays <= 30) return agreedRate;

    final fullMonths = stayDays ~/ 30;
    final extraDays = stayDays % 30;
    if (extraDays <= 1) return agreedRate * fullMonths;
    if (extraDays <= shortDays) return agreedRate * fullMonths + shortCharge;
    return agreedRate * (fullMonths + 1);
  }

  /// Rent for one set of terms from [from] to [to].
  double _chargeFor({
    required RentalBillingType type,
    required double rate,
    required int minDays,
    required double minCharge,
    required DateTime from,
    required DateTime to,
  }) {
    switch (type) {
      case RentalBillingType.hourly:
        final elapsed = to.isBefore(from) ? Duration.zero : to.difference(from);
        return rate * max(1.0, (elapsed.inSeconds / 3600.0).ceilToDouble());
      case RentalBillingType.daily:
        return rate * stayDaysBetween(from, to);
      case RentalBillingType.monthly:
        return calculateMonthlyRentDue(
          agreedRate: rate,
          stayDays: stayDaysBetween(from, to),
          minDays: minDays,
          minCharge: minCharge,
        );
    }
  }

  /// Total rent for a stay, up to its check-out (or now).
  ///
  /// After a room transfer, whatever had been charged up to the transfer date stays at
  /// the old terms; only what is charged after it uses the new ones. The rent cycle
  /// keeps counting from check-in, so a move never restarts the month or adds a second
  /// minimum charge. A move on the check-in day itself bills the new room only (unless rent is by the hour).
  double rentDueForStay(Stay stay, {Room? room, DateTime? now}) {
    final checkIn = stay.checkInDate.toLocal();
    final end = (stay.checkOutDate ?? now ?? DateTime.now()).toLocal();
    var due = 0.0;
    DateTime? chargedTo;

    double added(RentalBillingType type, double rate, int minDays, double minCharge, DateTime to) {
      double upTo(DateTime t) => _chargeFor(
          type: type, rate: rate, minDays: minDays, minCharge: minCharge, from: checkIn, to: t);
      final before = chargedTo == null ? 0.0 : upTo(chargedTo);
      return max(0.0, upTo(to) - before);
    }

    for (final period in stay.rentHistory) {
      final finished = !period.until.isBefore(end);
      final until = finished ? end : period.until;
      final sameDay = DateTime(until.year, until.month, until.day) ==
          DateTime(checkIn.year, checkIn.month, checkIn.day);
      final byTheHour = period.rentalType == RentalBillingType.hourly &&
          stay.rentalTypeUsed == RentalBillingType.hourly;
      if (!finished && (until.isBefore(checkIn) || (sameDay && !byTheHour))) continue;
      due += added(period.rentalType, period.rate, period.minimumDays, period.minimumCharge, until);
      chargedTo = until;
      if (finished) return due;
    }

    due += added(stay.rentalTypeUsed, stay.agreedRate, room?.minimumDays ?? 0,
        room?.minimumCharge ?? 0.0, end);
    return max(0.0, due);
  }

  /// [stay]'s rent history with the terms it has had until now closed at [transferDate].
  List<RentPeriod> _rentHistoryAfterTransfer(Stay stay, Room? oldRoom, DateTime? transferDate) {
    var until = (transferDate ?? DateTime.now()).toLocal();
    if (until.isBefore(stay.checkInDate)) until = stay.checkInDate;
    if (stay.rentHistory.isNotEmpty && until.isBefore(stay.rentHistory.last.until)) {
      until = stay.rentHistory.last.until;
    }
    return [
      ...stay.rentHistory,
      RentPeriod(
        until: until,
        roomId: stay.roomId,
        rate: stay.agreedRate,
        rentalType: stay.rentalTypeUsed,
        minimumDays: oldRoom?.minimumDays ?? 0,
        minimumCharge: oldRoom?.minimumCharge ?? 0.0,
      ),
    ];
  }

  void _recalculateMockBilling(String stayId) {
    final stayIndex = _mockStays.indexWhere((s) => s.id == stayId);
    if (stayIndex == -1) return;
    final stay = _mockStays[stayIndex];

    final room = stay.room ??
        (_mockRooms.where((r) => r.id == stay.roomId).isNotEmpty
            ? _mockRooms.firstWhere((r) => r.id == stay.roomId)
            : null);
    final due = rentDueForStay(stay, room: room);

    double paid = 0.0;
    for (var p in _mockPayments.where((p) => p.stayId == stayId)) {
      if (p.paymentType == PaymentCategory.refund) {
        paid -= p.amount;
      } else {
        paid += p.amount;
      }
    }

    final summaryIndex = _mockBillingSummaries.indexWhere((s) => s.stayId == stayId);
    final summary = BillingSummary(
      stayId: stayId,
      totalAmountDue: double.parse(due.toStringAsFixed(2)),
      totalPaid: double.parse(paid.toStringAsFixed(2)),
      pendingAmount: double.parse((due - paid).toStringAsFixed(2)),
      lastCalculatedAt: DateTime.now(),
    );

    if (summaryIndex != -1) {
      _mockBillingSummaries[summaryIndex] = summary;
    } else {
      _mockBillingSummaries.add(summary);
    }
  }

  // --- Offline-First Persistence & Sync Engine ---

  /// Points saved photo paths at the app's folder as it is now. An iPhone gives the app a
  /// new folder on every update, and the photos move with it.
  @visibleForTesting
  static String withCurrentPhotoFolder(String json, String folder) => json.replaceAll(
      RegExp(r'"/[^"]*/offline_photos/'), '"$folder/offline_photos/');

  Future<void> _loadOfflineDataFromDisk() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/offline_db.json');
      if (!await file.exists()) return;

      final content = withCurrentPhotoFolder(await file.readAsString(), dir.path);
      if (content.trim().isEmpty) return;

      final data = jsonDecode(content) as Map<String, dynamic>;
      _phoneOnlyOwnerId = data['phone_only_owner'] as String?;

      if (data['cached_owner'] != null) {
        _cachedOwner = Owner.fromJson(Map<String, dynamic>.from(data['cached_owner']));
      }

      if (data['properties'] != null) {
        _cachedProperties.clear();
        for (var json in (data['properties'] as List)) {
          _cachedProperties.add(Property.fromJson(Map<String, dynamic>.from(json)));
        }
      }

      if (data['rooms'] != null) {
        _cachedRooms.clear();
        final roomsMap = data['rooms'] as Map<String, dynamic>;
        roomsMap.forEach((propId, list) {
          _cachedRooms[propId] = (list as List)
              .map((json) => Room.fromJson(Map<String, dynamic>.from(json)))
              .toList();
        });
      }

      if (data['persons'] != null) {
        _cachedPersons.clear();
        for (var json in (data['persons'] as List)) {
          _cachedPersons.add(Person.fromJson(Map<String, dynamic>.from(json)));
        }
      }

      if (data['stays'] != null) {
        _cachedStays.clear();
        for (var json in (data['stays'] as List)) {
          final s = Stay.fromJson(Map<String, dynamic>.from(json));
          Person? person = s.person;
          if (person == null) {
            final matches = _cachedPersons.where((p) => p.id == s.personId);
            if (matches.isNotEmpty) person = matches.first;
          }
          _cachedStays.add(Stay(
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
            rentHistory: s.rentHistory,
            person: person,
            room: s.room,
          ));
        }
      }

      if (data['payments'] != null) {
        _cachedPayments.clear();
        final payMap = data['payments'] as Map<String, dynamic>;
        payMap.forEach((stayId, list) {
          _cachedPayments[stayId] = (list as List)
              .map((json) => Payment.fromJson(Map<String, dynamic>.from(json)))
              .toList();
        });
      }

      if (data['rejected_sync'] != null) {
        rejectedSyncItems.clear();
        for (var json in (data['rejected_sync'] as List)) {
          rejectedSyncItems.add(Map<String, dynamic>.from(json));
        }
      }

      if (data['pending_sync'] != null) {
        _pendingSyncQueue.clear();
        for (var json in (data['pending_sync'] as List)) {
          _pendingSyncQueue.add(Map<String, dynamic>.from(json));
        }
      }
      _forgetOtherOwnersReportedGuests();
    } catch (e) {
      debugPrint('Error loading offline cache from disk: $e');
    }
  }

  /// Earlier versions copied every guest reported by any owner to the phone. Only guests
  /// this owner added, reported or gave a room to stay here.
  void _forgetOtherOwnersReportedGuests() {
    final me = _cachedOwner?.id;
    if (me == null) return;
    final myGuestIds = {for (final s in _cachedStays) s.personId};
    _cachedPersons.removeWhere((p) =>
        p.isBlacklisted &&
        p.createdByOwnerId != me &&
        p.blacklistedBy != me &&
        !myGuestIds.contains(p.id));
  }

  Future<void>? _saveRunning;
  Future<void>? _saveWaiting;

  /// Saves the cache and the upload queue. Only one save runs at a time: two writing the
  /// same file together left it unreadable, which lost every change not yet uploaded.
  /// Calls made during a save share the next one, which includes their changes.
  Future<void> _saveOfflineDataToDisk() {
    final running = _saveRunning;
    if (running != null) {
      return _saveWaiting ??= running.then((_) {
        _saveWaiting = null;
        return _saveOfflineDataToDisk();
      });
    }
    return _saveRunning = _writeOfflineData().whenComplete(() => _saveRunning = null);
  }

  Future<void> _writeOfflineData() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/offline_db.json');

      final roomsJson = <String, dynamic>{};
      _cachedRooms.forEach((key, list) {
        roomsJson[key] = list.map((r) {
          final m = r.toJson();
          m['id'] = r.id;
          m['created_at'] = r.createdAt.toIso8601String();
          return m;
        }).toList();
      });

      final payJson = <String, dynamic>{};
      _cachedPayments.forEach((key, list) {
        payJson[key] = list.map((p) {
          final m = p.toJson();
          m['id'] = p.id;
          m['created_at'] = p.createdAt.toIso8601String();
          return m;
        }).toList();
      });

      final data = {
        'cached_owner': _cachedOwner != null
            ? (() {
                final m = _cachedOwner!.toJson();
                m['created_at'] = _cachedOwner!.createdAt.toIso8601String();
                return m;
              })()
            : null,
        'properties': _cachedProperties.map((p) {
          final m = p.toJson();
          m['id'] = p.id;
          m['created_at'] = p.createdAt.toIso8601String();
          return m;
        }).toList(),
        'rooms': roomsJson,
        'persons': _cachedPersons.map((p) {
          final m = p.toJson();
          m['id'] = p.id;
          m['created_at'] = p.createdAt.toIso8601String();
          return m;
        }).toList(),
        'stays': _cachedStays.map((s) {
          final m = s.toJson();
          m['id'] = s.id;
          m['created_at'] = s.createdAt.toIso8601String();
          return m;
        }).toList(),
        'payments': payJson,
        'pending_sync': _pendingSyncQueue,
        'rejected_sync': rejectedSyncItems,
        'phone_only_owner': _phoneOnlyOwnerId,
      };

      // Written beside the real file and swapped in, so closing the app midway keeps the
      // last good copy.
      final temp = File('${file.path}.tmp');
      await temp.writeAsString(jsonEncode(data), flush: true);
      await temp.rename(file.path);
    } catch (e) {
      debugPrint('Error saving offline cache to disk: $e');
    }
  }

  void _queuePendingSync({
    required String table,
    required String action,
    String? id,
    Map<String, dynamic> data = const {},
  }) {
    // Always queue: writes are attempted online first for every plan, so dropping
    // offline writes for non-Pro accounts silently lost data.
    _pendingSyncQueue.add({
      'table': table,
      'action': action,
      'id': id,
      'data': data,
      'timestamp': DateTime.now().toIso8601String(),
    });
    _saveOfflineDataToDisk();
  }

  /// Changes the server refused (access rule, missing parent record, bad value). They
  /// leave the upload queue so nothing waits behind them, but are kept on the device and
  /// shown in Settings until the owner retries or removes them.
  final List<Map<String, dynamic>> rejectedSyncItems = [];

  /// True for errors that will never succeed on retry (as opposed to being offline).
  bool _isPermanentSyncError(Object e) {
    if (e is! PostgrestException) return false;
    final code = e.code ?? '';
    // Without a signed-in session every write is refused; it can succeed after sign-in.
    if (code == '42501' && Supabase.instance.client.auth.currentSession == null) return false;
    return isPermanentServerCode(code);
  }

  /// Postgres and PostgREST codes can be all digits ("42501", "23503"), so they must not
  /// be compared with HTTP statuses as numbers.
  @visibleForTesting
  static bool isPermanentServerCode(String code) {
    if (code.startsWith('PGRST')) {
      // 000-003: database unreachable. 301 / 303: expired or invalid sign-in token.
      return !const {'PGRST000', 'PGRST001', 'PGRST002', 'PGRST003', 'PGRST301', 'PGRST303'}
          .contains(code);
    }
    if (code.length == 3) {
      // Plain HTTP status, from a gateway or proxy rather than the database.
      return const {'400', '406', '413', '422'}.contains(code);
    }
    if (code.length == 5) {
      // SQLSTATE classes for connection, read-only, rollback, resource, shutdown and
      // internal errors: the same change can succeed later.
      return !const {'08', '25', '40', '53', '55', '57', '58', 'XX'}.contains(code.substring(0, 2));
    }
    return true;
  }

  bool _syncFlushInProgress = false;

  Future<int> _processPendingSyncQueue() async {
    if (_useMock ||
        !isOnlineStorageAllowed ||
        _pendingSyncQueue.isEmpty ||
        _syncFlushInProgress) {
      return 0;
    }
    _syncFlushInProgress = true;
    int syncedCount = 0;
    var changed = false;

    try {
      while (_pendingSyncQueue.isNotEmpty && isOnlineStorageAllowed) {
        final item = _pendingSyncQueue.first;
        final table = item['table'] as String;
        final action = item['action'] as String;
        final data = Map<String, dynamic>.from((item['data'] as Map?) ?? {});
        final id = item['id'] as String?;

        if (table == 'stays') {
          data.remove('persons');
          data.remove('rooms');
        }

        try {
          await _uploadPhonePhotos(table, data);
          if (action == 'insert') {
            // Idempotent: a row that already reached the server is not an error.
            await Supabase.instance.client
                .from(table)
                .upsert(data, ignoreDuplicates: true);
          } else if (action == 'update' && id != null) {
            await Supabase.instance.client.from(table).update(data).eq('id', id);
          } else if (action == 'delete' && id != null) {
            await Supabase.instance.client.from(table).delete().eq('id', id);
          }
          _pendingSyncQueue.remove(item);
          changed = true;
          syncedCount++;
        } catch (e) {
          if (!_isPermanentSyncError(e)) {
            debugPrint('Pending sync paused at $table (offline?): $e');
            break; // transient failure: keep order, retry later
          }
          debugPrint('Server rejected $action on $table: $e');
          // Not in the queue any more = signed out while this was being sent.
          if (_pendingSyncQueue.remove(item)) rejectedSyncItems.add(item);
          changed = true;
        }
      }
    } finally {
      _syncFlushInProgress = false;
    }

    if (changed) {
      await _saveOfflineDataToDisk();
    }
    return syncedCount;
  }

  /// Photos taken while records stay on the phone are saved as file paths. Uploads them
  /// and puts their web addresses in [data], so other devices can show them too.
  Future<void> _uploadPhonePhotos(String table, Map<String, dynamic> data) async {
    if (table != 'persons') return;
    const buckets = {'person_photo': 'person-photos', 'aadhaar_card_photo': 'aadhaar-photos'};
    for (final MapEntry(key: field, value: bucket) in buckets.entries) {
      final path = data[field];
      if (path is! String || !path.startsWith('/')) continue;
      final file = File(path);
      if (!await file.exists()) continue;
      try {
        data[field] = await _uploadPhoto(bucket, file);
      } on StorageException catch (e) {
        // A refused photo must not hold back the guest's record.
        if ((int.tryParse(e.statusCode ?? '') ?? 500) >= 500) rethrow;
        debugPrint('Photo not accepted by $bucket: $e');
      }
    }
  }

  Future<String> _uploadPhoto(String bucket, File file) async {
    final path = '${currentOwnerId ?? 'global'}/${file.path.split('/').last}';
    final storage = Supabase.instance.client.storage.from(bucket);
    await storage.upload(path, file, fileOptions: const FileOptions(upsert: true));
    return storage.getPublicUrl(path);
  }

  /// Uploads everything waiting. Returns how many changes reached the server.
  Future<int> syncPendingData() async {
    return await _processPendingSyncQueue();
  }

  /// Puts the changes the server refused back in the queue and uploads again.
  Future<int> retryRejectedSync() async {
    _pendingSyncQueue.addAll(rejectedSyncItems);
    rejectedSyncItems.clear();
    await _saveOfflineDataToDisk();
    return await _processPendingSyncQueue();
  }

  Future<void> discardRejectedSync() async {
    rejectedSyncItems.clear();
    await _saveOfflineDataToDisk();
  }

  /// Sends one change to the server, after the cache already shows it.
  ///
  /// Returns null when it was queued instead: the phone is offline, or older changes are
  /// still waiting and this one may depend on them (a payment for a stay that has not
  /// been uploaded yet). If the server refuses it, [undo] restores the cache and
  /// [SaveRejectedException] is thrown, so the screen never reports it as saved.
  Future<T?> _sendOrQueue<T>({
    required String table,
    required String action,
    String? id,
    Map<String, dynamic> data = const {},
    required Future<T> Function() send,
    required void Function() undo,
  }) async {
    if (!isOnlineStorageAllowed) {
      _queuePendingSync(table: table, action: action, id: id, data: data);
      return null;
    }
    if (_pendingSyncQueue.isNotEmpty) {
      await _processPendingSyncQueue();
      if (_pendingSyncQueue.isNotEmpty) {
        _queuePendingSync(table: table, action: action, id: id, data: data);
        return null;
      }
    }
    try {
      return await send();
    } catch (e) {
      if (_isPermanentSyncError(e)) {
        debugPrint('Server rejected $action on $table: $e');
        undo();
        await _saveOfflineDataToDisk();
        throw SaveRejectedException(e);
      }
      debugPrint('Offline: queued $action on $table: $e');
      _queuePendingSync(table: table, action: action, id: id, data: data);
      return null;
    }
  }

  /// Restores one cached record to [previous], or removes it if there was none.
  void _putBack<T>(List<T> list, T? previous, bool Function(T) isSame) {
    final idx = list.indexWhere(isSame);
    if (previous == null) {
      list.removeWhere(isSame);
    } else if (idx != -1) {
      list[idx] = previous;
    } else {
      list.add(previous);
    }
  }

  /// Remembers the cached rooms of [propertyIds]; the returned function restores them.
  void Function() _roomsUndo(Set<String> propertyIds) {
    final before = {
      for (final id in propertyIds)
        if (_cachedRooms[id] != null) id: List<Room>.from(_cachedRooms[id]!),
    };
    return () => _cachedRooms.addAll(before);
  }

  /// Remembers records about to be deleted (and the payments of [stays]); the returned
  /// function puts back the ones that are missing.
  void Function() _deletionUndo({
    Iterable<Property> properties = const [],
    Iterable<Room> rooms = const [],
    Iterable<Person> persons = const [],
    Iterable<Stay> stays = const [],
  }) {
    final oldProperties = properties.toList();
    final oldRooms = rooms.toList();
    final oldPersons = persons.toList();
    final oldStays = stays.toList();
    final oldPayments = {
      for (final s in oldStays)
        if (_cachedPayments[s.id] != null) s.id: _cachedPayments[s.id]!,
    };
    return () {
      for (final p in oldProperties) {
        _putBack(_cachedProperties, p, (x) => x.id == p.id);
      }
      for (final r in oldRooms) {
        _putBack(_cachedRooms.putIfAbsent(r.propertyId, () => []), r, (x) => x.id == r.id);
      }
      for (final p in oldPersons) {
        _putBack(_cachedPersons, p, (x) => x.id == p.id);
      }
      for (final s in oldStays) {
        _putBack(_cachedStays, s, (x) => x.id == s.id);
      }
      _cachedPayments.addAll(oldPayments);
    };
  }

  /// Server rows with the changes still waiting to upload laid over them, so a refresh
  /// never hides something the owner saved offline.
  List<T> _mergePending<T>(
      String table, List<T> server, Iterable<T> local, String Function(T) idOf) {
    final waiting = <String>{};
    final deleted = <String>{};
    for (final item in _pendingSyncQueue.where((i) => i['table'] == table)) {
      final id = ((item['data'] as Map?)?['id'] ?? item['id'])?.toString();
      if (id == null) continue;
      (item['action'] == 'delete' ? deleted : waiting).add(id);
    }
    if (waiting.isEmpty && deleted.isEmpty) return server;
    final localWaiting = {
      for (final l in local)
        if (waiting.contains(idOf(l))) idOf(l): l,
    };
    return [
      for (final s in server)
        if (!deleted.contains(idOf(s))) localWaiting.remove(idOf(s)) ?? s,
      ...localWaiting.values,
    ];
  }

  // --- Offline Data Export & Import ---

  Future<String> exportOfflineData() async {
    final roomsJson = <String, dynamic>{};
    _cachedRooms.forEach((key, list) {
      roomsJson[key] = list.map((r) {
        final m = r.toJson();
        m['id'] = r.id;
        m['created_at'] = r.createdAt.toIso8601String();
        return m;
      }).toList();
    });

    final payJson = <String, dynamic>{};
    _cachedPayments.forEach((key, list) {
      payJson[key] = list.map((p) {
        final m = p.toJson();
        m['id'] = p.id;
        m['created_at'] = p.createdAt.toIso8601String();
        return m;
      }).toList();
    });

    final data = {
      'app': 'Bhai App',
      'version': '1.2.1',
      'exported_at': DateTime.now().toIso8601String(),
      'cached_owner': _cachedOwner != null
          ? (() {
              final m = _cachedOwner!.toJson();
              m['created_at'] = _cachedOwner!.createdAt.toIso8601String();
              return m;
            })()
          : null,
      'properties': _cachedProperties.map((p) {
        final m = p.toJson();
        m['id'] = p.id;
        m['created_at'] = p.createdAt.toIso8601String();
        return m;
      }).toList(),
      'rooms': roomsJson,
      'persons': _cachedPersons.map((p) {
        final m = p.toJson();
        m['id'] = p.id;
        m['created_at'] = p.createdAt.toIso8601String();
        return m;
      }).toList(),
      'stays': _cachedStays.map((s) {
        final m = s.toJson();
        m['id'] = s.id;
        m['created_at'] = s.createdAt.toIso8601String();
        return m;
      }).toList(),
      'payments': payJson,
    };

    return const JsonEncoder.withIndent('  ').convert(data);
  }

  /// Restores what is missing from a backup file and queues it for upload.
  ///
  /// Records the app already has are left alone: they are at least as new as the backup.
  /// Counts only what was actually restored.
  Future<({int properties, int rooms, int guests, int stays, int payments})>
      importOfflineData(String jsonString) async {
    final decoded = jsonDecode(jsonString);
    if (decoded is! Map<String, dynamic>) {
      throw Exception(tr('This file is not a Bhai App backup.'));
    }
    final ownerId = currentOwnerId ?? '';
    if (ownerId.isEmpty) throw Exception(tr('Please sign in again to continue.'));

    List<T> read<T>(Object? list, T Function(Map<String, dynamic>) fromJson) {
      final out = <T>[];
      for (final json in list is List ? list : const []) {
        try {
          out.add(fromJson(Map<String, dynamic>.from(json as Map)));
        } catch (e) {
          debugPrint('Skipped an unreadable $T in the backup: $e');
        }
      }
      return out;
    }

    List<T> readGroups<T>(Object? groups, T Function(Map<String, dynamic>) fromJson) =>
        [for (final list in groups is Map ? groups.values : const []) ...read(list, fromJson)];

    final allProperties = read(decoded['properties'], Property.fromJson);
    final allStays = read(decoded['stays'], Stay.fromJson);
    final properties = allProperties.where((p) => p.ownerId == ownerId).toList();
    final stays = allStays.where((s) => s.ownerId == ownerId).toList();
    if (properties.isEmpty && stays.isEmpty && (allProperties.isNotEmpty || allStays.isNotEmpty)) {
      throw Exception(tr('This backup belongs to a different account. Sign in to that account to restore it.'));
    }

    final toUpload = <Map<String, dynamic>>[];
    void upload(String table, Map<String, dynamic> data) => toUpload.add({
          'table': table,
          'action': 'insert',
          'id': null,
          'data': data,
          'timestamp': DateTime.now().toIso8601String(),
        });

    // Parents before children: the server refuses a room without its property, a stay
    // without its room and guest, and a payment without its stay.
    var propCount = 0;
    for (final p in properties) {
      if (_cachedProperties.any((x) => x.id == p.id)) continue;
      _cachedProperties.add(p);
      upload('properties', {...p.toJson(), 'id': p.id});
      propCount++;
    }

    var roomCount = 0;
    final myProperties = _cachedProperties.map((p) => p.id).toSet();
    for (final r in readGroups(decoded['rooms'], Room.fromJson)) {
      if (!myProperties.contains(r.propertyId)) continue;
      final list = _cachedRooms.putIfAbsent(r.propertyId, () => []);
      if (list.any((x) => x.id == r.id)) continue;
      list.add(r);
      upload('rooms', {...r.toJson(), 'id': r.id});
      roomCount++;
    }

    var guestCount = 0;
    for (final p in read(decoded['persons'], Person.fromJson)) {
      if (_cachedPersons.any((x) => x.id == p.id)) continue;
      _cachedPersons.add(p);
      // A profile another owner created is already on the server and is not ours to write.
      if (p.createdByOwnerId == ownerId) upload('persons', {...p.toJson(), 'id': p.id});
      guestCount++;
    }

    var stayCount = 0;
    for (final s in stays) {
      if (_cachedStays.any((x) => x.id == s.id)) continue;
      _cachedStays.add(s);
      upload('stays', s.toDatabaseJson());
      stayCount++;
    }

    var paymentCount = 0;
    final myStays = _cachedStays.where((s) => s.ownerId == ownerId).map((s) => s.id).toSet();
    for (final p in readGroups(decoded['payments'], Payment.fromJson)) {
      if (!myStays.contains(p.stayId)) continue;
      final list = _cachedPayments.putIfAbsent(p.stayId, () => []);
      if (list.any((x) => x.id == p.id)) continue;
      list.add(p);
      upload('payments', {...p.toJson(), 'id': p.id, 'owner_id': ownerId, 'recorded_by': ownerId});
      paymentCount++;
    }

    if (!_useMock) _pendingSyncQueue.addAll(toUpload);
    await _saveOfflineDataToDisk();
    unawaited(_processPendingSyncQueue());

    return (
      properties: propCount,
      rooms: roomCount,
      guests: guestCount,
      stays: stayCount,
      payments: paymentCount,
    );
  }

  // --- Auth API ---

  String? get currentOwnerId => _useMock
      ? _currentOwnerId
      : (Supabase.instance.client.auth.currentUser?.id ??
          Supabase.instance.client.auth.currentSession?.user.id ??
          _cachedOwner?.id);

  Future<Owner?> getOwnerProfile() async {
    if (_useMock) {
      if (_currentOwnerId == null) {
        try {
          final prefs = await SharedPreferences.getInstance();
          _currentOwnerId = prefs.getString('persisted_mock_owner_id');
        } catch (_) {}
      }
      if (_currentOwnerId == null) return null;
      try {
        return _mockOwners.firstWhere((o) => o.id == _currentOwnerId);
      } catch (_) {
        return null;
      }
    } else {
      final user = Supabase.instance.client.auth.currentUser ??
          Supabase.instance.client.auth.currentSession?.user;
      if (user == null) return null;

      await _restoreSignedOutRecords(user.id);

      final meta = user.userMetadata ?? {};
      String? cachedAvatar = meta['avatar_url'] as String?;

      try {
        final dir = await getApplicationDocumentsDirectory();
        final avatarFile = File('${dir.path}/owner_avatar_${user.id}.txt');
        if (await avatarFile.exists()) {
          final path = (await avatarFile.readAsString()).trim();
          if (path.isNotEmpty) cachedAvatar = path;
        }
      } catch (_) {}

      final fallbackOwner = _cachedOwner ??
          Owner(
            id: user.id,
            fullName: meta['full_name'] as String? ?? user.email?.split('@').first ?? 'Property Owner',
            businessName: meta['business_name'] as String? ?? 'Bhai App PG',
            businessAddress: meta['business_address'] as String?,
            mobileNo: meta['mobile_no'] as String? ?? '',
            email: user.email ?? '',
            subscriptionPlan: 'free',
            avatarUrl: cachedAvatar,
            createdAt: DateTime.now(),
          );

      try {
        final res = await Supabase.instance.client
            .from('owners')
            .select()
            .eq('id', user.id)
            .maybeSingle();

        if (res != null) {
          final dbAvatar = res['avatar_url'] as String?;
          final finalAvatar = (dbAvatar != null && dbAvatar.isNotEmpty) ? dbAvatar : cachedAvatar;
          final owner = Owner.fromJson(res);
          final finalOwner = owner.copyWith(
            avatarUrl: finalAvatar,
            businessAddress: owner.businessAddress ?? meta['business_address'] as String?,
          );
          _cachedOwner = finalOwner;
          if (isOnlineStorageAllowed) _phoneOnlyOwnerId = null;
          await _saveOfflineDataToDisk();
          if (isOnlineStorageAllowed) {
            unawaited(_processPendingSyncQueue());
          } else {
            unawaited(_copyOnlineRecordsToPhone(finalOwner.id));
          }
          try {
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString('persisted_owner_id', finalOwner.id);
            await prefs.setString('persisted_owner_data', jsonEncode(finalOwner.toJson()));
          } catch (_) {}
          return finalOwner;
        }

        // Auto-create owner profile in public.owners if not present. A server trigger
        // normally does this at signup; this is only a fallback. Only plain profile
        // columns are sent (the plan and created_at are server-controlled, and
        // `avatar_url` is not a column of public.owners).
        await Supabase.instance.client.from('owners').upsert({
          'id': fallbackOwner.id,
          'full_name': fallbackOwner.fullName,
          'business_name': fallbackOwner.businessName,
          'mobile_no': fallbackOwner.mobileNo,
          'email': fallbackOwner.email,
        }, ignoreDuplicates: true);
        _cachedOwner = fallbackOwner;
        await _saveOfflineDataToDisk();
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('persisted_owner_id', fallbackOwner.id);
          await prefs.setString('persisted_owner_data', jsonEncode(fallbackOwner.toJson()));
        } catch (_) {}
        return fallbackOwner;
      } catch (e) {
        debugPrint('Notice fetching owner profile from database: $e (serving cache)');
        return _cachedOwner ?? fallbackOwner;
      }
    }
  }

  Future<void>? _copyRunning;

  /// Runs once when an owner is on the free plan: brings down everything they saved online
  /// before, so nothing is missing when the phone becomes the only copy. The online copy
  /// is left as it is. Tried again on the next start if the internet fails.
  Future<void> _copyOnlineRecordsToPhone(String ownerId) {
    if (_phoneOnlyOwnerId == ownerId) return Future.value();
    return _copyRunning ??= _runCopyToPhone(ownerId).whenComplete(() => _copyRunning = null);
  }

  Future<void> _runCopyToPhone(String ownerId) async {
    try {
      final client = Supabase.instance.client;
      Future<List<Map<String, dynamic>>> all(
          PostgrestFilterBuilder<PostgrestList> Function() query) async {
        const pageSize = 1000; // PostgREST caps a response at 1000 rows
        final rows = <Map<String, dynamic>>[];
        for (var from = 0;; from += pageSize) {
          final page = await query().order('id', ascending: true).range(from, from + pageSize - 1);
          rows.addAll(page);
          if (page.length < pageSize) return rows;
        }
      }

      final properties =
          await all(() => client.from('properties').select().eq('owner_id', ownerId));
      final rooms = await all(() => client.from('rooms').select());
      final persons = await all(() => client.from('persons').select());
      final stays = await all(() => client.from('stays').select().eq('owner_id', ownerId));
      final payments = await all(() => client.from('payments').select());

      // The plan may have been renewed, or the owner signed out, while this was loading.
      if (isOnlineStorageAllowed || currentOwnerId != ownerId) return;

      // Changes made on this phone win over the online copy.
      final mergedProperties = _mergePending<Property>('properties',
          properties.map(Property.fromJson).toList(), _cachedProperties, (p) => p.id);
      final propertyIds = mergedProperties.map((p) => p.id).toSet();
      final mergedRooms = _mergePending<Room>('rooms', rooms.map(Room.fromJson).toList(),
              _cachedRooms.values.expand((list) => list).toList(), (r) => r.id)
          .where((r) => propertyIds.contains(r.propertyId))
          .toList();
      final roomIds = mergedRooms.map((r) => r.id).toSet();
      final mergedPersons = _mergePending<Person>(
          'persons', persons.map(Person.fromJson).toList(), _cachedPersons, (p) => p.id);
      final personById = {for (final p in mergedPersons) p.id: p};
      // Deleting a property, room or guest also deletes its stays, which only the server
      // does by itself.
      final mergedStays = _mergePending<Stay>(
              'stays', stays.map(Stay.fromJson).toList(), _cachedStays, (s) => s.id)
          .where((s) => roomIds.contains(s.roomId) && personById.containsKey(s.personId))
          .toList();
      final paymentsByStay = <String, List<Payment>>{};
      for (final json in payments) {
        final payment = Payment.fromJson(json);
        paymentsByStay.putIfAbsent(payment.stayId, () => []).add(payment);
      }

      _cachedProperties
        ..clear()
        ..addAll(mergedProperties);
      _cachedPersons
        ..clear()
        ..addAll(mergedPersons);
      _cachedStays
        ..clear()
        ..addAll(mergedStays);
      final mergedPayments = {
        for (final s in mergedStays)
          s.id: _mergePendingPayments(s.id, paymentsByStay[s.id] ?? const [])
            ..sort((a, b) => b.paidAt.compareTo(a.paidAt)),
      };
      _cachedPayments
        ..clear()
        ..addAll(mergedPayments);
      _cachedRooms.clear();
      for (final id in propertyIds) {
        _cachedRooms[id] = reconcileRoomsWithActiveStays(
            mergedRooms.where((r) => r.propertyId == id).toList(),
            propertyId: id);
      }
      _phoneOnlyOwnerId = ownerId;
      await _saveOfflineDataToDisk();
    } catch (e) {
      debugPrint('Online records not copied to the phone yet: $e');
    }
  }

  Future<File> _signedOutRecordsFile(String ownerId) async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/signed_out_$ownerId.json');
  }

  Future<void> _putRecordsAside(String ownerId) async {
    await _saveOfflineDataToDisk();
    final dir = await getApplicationDocumentsDirectory();
    await File('${dir.path}/offline_db.json').copy((await _signedOutRecordsFile(ownerId)).path);
  }

  void _clearRecords() {
    _cachedOwner = null;
    _cachedProperties.clear();
    _cachedRooms.clear();
    _cachedPersons.clear();
    _cachedStays.clear();
    _cachedPayments.clear();
    _pendingSyncQueue.clear();
    rejectedSyncItems.clear();
    _signedUrlCache.clear();
    _phoneOnlyOwnerId = null;
  }

  Future<void>? _restoreRunning;

  /// Brings back the records a free owner left on this phone when signing out.
  Future<void> _restoreSignedOutRecords(String ownerId) =>
      _restoreRunning ??= () async {
        try {
          // Somebody else's sign-in ended without signing out: keep what only this phone has.
          final other = _cachedOwner;
          if (other != null && other.id != ownerId) {
            if (!isOnlineStorageAllowed || _pendingSyncQueue.isNotEmpty) {
              await _putRecordsAside(other.id);
            }
            _clearRecords();
            await _saveOfflineDataToDisk();
          }
          final saved = await _signedOutRecordsFile(ownerId);
          if (!await saved.exists()) return;
          final dir = await getApplicationDocumentsDirectory();
          await saved.rename('${dir.path}/offline_db.json');
          await _loadOfflineDataFromDisk();
        } catch (e) {
          debugPrint('Could not bring back records kept at sign-out: $e');
        }
      }()
          .whenComplete(() => _restoreRunning = null);

  Future<Owner?> getOwnerById(String ownerId) async {
    if (ownerId.trim().isEmpty) return null;
    if (_cachedOwner?.id == ownerId) return _cachedOwner;
    if (_useMock) {
      try {
        return _mockOwners.firstWhere((o) => o.id == ownerId);
      } catch (_) {
        return null;
      }
    } else {
      // Other owners' profiles are not readable; the RPC only returns contact
      // details of an owner who blacklisted a guest (so the warning can name them).
      try {
        final res = await Supabase.instance.client
            .rpc('get_owner_contact', params: {'p_owner_id': ownerId});
        final rows = res as List;
        if (rows.isEmpty) return null;
        final row = Map<String, dynamic>.from(rows.first as Map);
        return Owner(
          id: row['id'].toString(),
          fullName: row['full_name'] as String? ?? '',
          businessName: row['business_name'] as String?,
          mobileNo: row['mobile_no'] as String? ?? '',
          email: '',
          subscriptionPlan: 'free',
          createdAt: DateTime.now(),
        );
      } catch (e) {
        debugPrint('Error getting owner contact ($ownerId): $e');
        return null;
      }
    }
  }

  Future<void> updateOwnerProfile({
    String? fullName,
    String? businessName,
    String? businessAddress,
    String? mobileNo,
    String? avatarUrl,
  }) async {
    final ownerId = currentOwnerId;
    if (ownerId == null) return;

    if (_useMock) {
      final index = _mockOwners.indexWhere((o) => o.id == ownerId);
      if (index != -1) {
        final existing = _mockOwners[index];
        _mockOwners[index] = Owner(
          id: existing.id,
          fullName: fullName ?? existing.fullName,
          businessName: businessName ?? existing.businessName,
          businessAddress: businessAddress ?? existing.businessAddress,
          mobileNo: mobileNo ?? existing.mobileNo,
          email: existing.email,
          subscriptionPlan: existing.subscriptionPlan,
          avatarUrl: avatarUrl ?? existing.avatarUrl,
          createdAt: existing.createdAt,
        );
        await _saveMockDataToDisk();
      }
    } else {
      if (avatarUrl != null) {
        try {
          final dir = await getApplicationDocumentsDirectory();
          final avatarFile = File('${dir.path}/owner_avatar_$ownerId.txt');
          await avatarFile.writeAsString(avatarUrl);
        } catch (e) {
          debugPrint('Error saving avatar path locally: $e');
        }
      }

      // Auth metadata may carry the avatar; public.owners has no avatar_url column.
      final updates = <String, dynamic>{};
      if (fullName != null) updates['full_name'] = fullName;
      if (businessName != null) updates['business_name'] = businessName;
      if (businessAddress != null) updates['business_address'] = businessAddress;
      if (mobileNo != null) updates['mobile_no'] = mobileNo;
      final dbUpdates = Map<String, dynamic>.from(updates);
      if (avatarUrl != null) updates['avatar_url'] = avatarUrl;

      if (updates.isNotEmpty) {
        try {
          await Supabase.instance.client.auth.updateUser(
            UserAttributes(data: updates),
          );
        } catch (e) {
          debugPrint('Error updating user metadata in Supabase Auth: $e');
        }

        if (dbUpdates.isNotEmpty) {
          try {
            await Supabase.instance.client
                .from('owners')
                .update(dbUpdates)
                .eq('id', ownerId);
          } catch (e) {
            // If schema cache was stale or column missing, fallback without business_address
            if (e.toString().contains('business_address') && dbUpdates.containsKey('business_address')) {
              final fallbackUpdates = Map<String, dynamic>.from(dbUpdates)..remove('business_address');
              if (fallbackUpdates.isNotEmpty) {
                await Supabase.instance.client
                    .from('owners')
                    .update(fallbackUpdates)
                    .eq('id', ownerId);
              }
            } else {
              rethrow;
            }
          }
        }

        if (_cachedOwner != null) {
          _cachedOwner = _cachedOwner!.copyWith(
            fullName: fullName,
            businessName: businessName,
            businessAddress: businessAddress,
            mobileNo: mobileNo,
            avatarUrl: avatarUrl,
          );
        }
      }
    }
  }

  // NOTE: there is intentionally no client-side "set subscription plan" API.
  // The plan is granted server-side only (owners.subscription_plan is protected by
  // a database trigger); the client can only read it.

  Future<String?> uploadOwnerAvatar(File file) async {
    final ownerId = currentOwnerId;
    if (ownerId == null) return null;

    try {
      final appDir = await getApplicationDocumentsDirectory();
      final ext = file.path.contains('.') ? file.path.split('.').last : 'jpg';
      final fileName = 'avatar_${ownerId}_${DateTime.now().millisecondsSinceEpoch}.$ext';
      final localFile = await file.copy('${appDir.path}/$fileName');

      if (!_useMock && isOnlineStorageAllowed) {
        try {
          // Storage policy: writes are only allowed inside your own <uid>/ folder.
          final storagePath = '$ownerId/$fileName';
          await Supabase.instance.client.storage
              .from('avatars')
              .upload(storagePath, localFile, fileOptions: const FileOptions(upsert: true));
          
          final publicUrl = Supabase.instance.client.storage
              .from('avatars')
              .getPublicUrl(storagePath);
          
          return publicUrl;
        } catch (e) {
          debugPrint('Error uploading avatar to Supabase Storage, using persistent local file path: $e');
          return localFile.path;
        }
      }
      return localFile.path;
    } catch (e) {
      debugPrint('Error saving avatar locally: $e');
      return file.path;
    }
  }

  Future<bool> signIn(String email, String password) async {
    if (_useMock) {
      final match = _mockOwners.where((o) => o.email == email);
      if (match.isNotEmpty) {
        _currentOwnerId = match.first.id;
        await _saveMockDataToDisk();
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('persisted_mock_owner_id', _currentOwnerId!);
        } catch (_) {}
        return true;
      }
      throw tr('Invalid email or password.');
    } else {
      final res = await Supabase.instance.client.auth.signInWithPassword(
        email: email,
        password: password,
      );
      if (res.user != null) {
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('persisted_owner_id', res.user!.id);
        } catch (_) {}
        return true;
      }
      return false;
    }
  }

  Future<bool> signUp(String email, String password, String fullName, String businessName, String mobile) async {
    if (_useMock) {
      final id = 'owner-${DateTime.now().millisecondsSinceEpoch}';
      final newOwner = Owner(
        id: id,
        fullName: fullName,
        businessName: businessName,
        mobileNo: mobile,
        email: email,
        subscriptionPlan: 'free',
        createdAt: DateTime.now(),
      );
      _mockOwners.add(newOwner);
      _currentOwnerId = id;
      await _saveMockDataToDisk();
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('persisted_mock_owner_id', _currentOwnerId!);
      } catch (_) {}
      return true;
    } else {
      final res = await Supabase.instance.client.auth.signUp(
        email: email,
        password: password,
        emailRedirectTo: 'bhai://login-callback',
        data: {
          'full_name': fullName,
          'business_name': businessName,
          'mobile_no': mobile,
        },
      );

      if (res.user != null) {
        // The owners row is created server-side by the on_auth_user_created_owner
        // trigger from the signup metadata above, so nothing to insert here.
        if (res.session == null) {
          throw tr('Account registered! Please check your email to confirm your account, then sign in.');
        }
        return true;
      }
      return false;
    }
  }

  /// Signs out and wipes the local cache.
  ///
  /// Unless [force] is set, any changes still waiting to sync are flushed first and
  /// sign-out is refused (with a readable message) if some could not be uploaded -
  /// otherwise those payments / check-ins would be silently destroyed.
  Future<void> signOut({bool force = false}) async {
    if (_useMock) {
      _currentOwnerId = null;
      await _saveMockDataToDisk();
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove('persisted_mock_owner_id');
      } catch (_) {}
    } else {
      final ownerId = currentOwnerId;
      final keepOnPhone = !force && !isOnlineStorageAllowed && ownerId != null;
      if (keepOnPhone) {
        // This phone holds the only copy, so it is put aside instead of wiped.
        await _putRecordsAside(ownerId);
      } else if (force && ownerId != null) {
        final kept = await _signedOutRecordsFile(ownerId);
        if (await kept.exists()) await kept.delete();
      }
      if (!force && !keepOnPhone && _pendingSyncQueue.isNotEmpty) {
        try {
          await _processPendingSyncQueue().timeout(const Duration(seconds: 10));
        } catch (_) {}
        if (_pendingSyncQueue.isNotEmpty) {
          throw Exception(
              tr('{0} change(s) have not been uploaded yet. Connect to the internet and try again, so nothing is lost.', [_pendingSyncQueue.length]));
        }
      }
      await Supabase.instance.client.auth.signOut();
      _clearRecords();
      await _saveOfflineDataToDisk();
      await _deleteLocalPhotoCache();
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove('persisted_owner_id');
        await prefs.remove('persisted_owner_data');
      } catch (_) {}
    }
  }

  /// Removes locally cached guest / Aadhaar photos (identity documents must not
  /// outlive the session on a shared device).
  Future<void> _deleteLocalPhotoCache() async {
    try {
      final appDir = await getApplicationDocumentsDirectory();
      // Photos of free owners who signed out on this phone exist nowhere else.
      final kept = StringBuffer();
      for (final f in appDir.listSync().whereType<File>()) {
        if (f.path.split('/').last.startsWith('signed_out_')) kept.write(await f.readAsString());
      }
      final keptRecords = kept.toString();
      bool isKept(String name) => keptRecords.contains(name);

      final dir = Directory('${appDir.path}/offline_photos');
      if (await dir.exists()) {
        for (final f in dir.listSync(recursive: true).whereType<File>()) {
          if (!isKept(f.path.split('/').last)) await f.delete();
        }
      }
      for (final f in appDir.listSync()) {
        final name = f.path.split('/').last;
        if (isKept(name)) continue;
        if (f is File && (name.startsWith('avatar_') || name.startsWith('owner_avatar_'))) {
          await f.delete();
        }
      }
    } catch (e) {
      debugPrint('Local photo cache cleanup failed: $e');
    }
  }

  final Map<String, ({String url, DateTime expires})> _signedUrlCache = {};

  /// Private buckets (Aadhaar photos) have no public URL. Converts a stored
  /// `/storage/v1/object/public/<bucket>/<path>` URL into a short-lived signed URL.
  /// Other URLs are returned unchanged.
  Future<String?> resolveStorageUrl(String url) async {
    const marker = '/storage/v1/object/public/aadhaar-photos/';
    final idx = url.indexOf(marker);
    if (idx == -1 || _useMock) return url;
    final cached = _signedUrlCache[url];
    if (cached != null && cached.expires.isAfter(DateTime.now())) return cached.url;
    try {
      var path = url.substring(idx + marker.length);
      final q = path.indexOf('?');
      if (q != -1) path = path.substring(0, q);
      path = Uri.decodeComponent(path);
      final signed = await Supabase.instance.client.storage
          .from('aadhaar-photos')
          .createSignedUrl(path, 3600);
      _signedUrlCache[url] =
          (url: signed, expires: DateTime.now().add(const Duration(minutes: 50)));
      return signed;
    } catch (e) {
      debugPrint('Could not sign storage URL: $e');
      return null;
    }
  }

  /// Deletes the authenticated owner account and all associated tenant data.
  /// Complies with Apple Guideline 5.1.1(v) & Google Play Account Deletion Policy.
  Future<void> deleteAccount() async {
    final ownerId = currentOwnerId;
    if (_useMock) {
      if (ownerId != null) {
        _mockOwners.removeWhere((o) => o.id == ownerId);
        _mockProperties.removeWhere((p) => p.ownerId == ownerId);
        _mockRooms.removeWhere((r) => _mockProperties.every((p) => p.id != r.propertyId));
        _mockStays.removeWhere((s) => s.ownerId == ownerId);
        _mockPayments.removeWhere((p) => p.ownerId == ownerId);
        await signOut();
      }
      return;
    }

    if (ownerId == null || ownerId.isEmpty) return;

    final client = Supabase.instance.client;

    // 1. Remove this owner's uploaded identity documents and avatars from storage.
    for (final bucket in const ['aadhaar-photos', 'avatars']) {
      try {
        for (var round = 0; round < 20; round++) {
          final files = await client.storage
              .from(bucket)
              .list(path: ownerId, searchOptions: const SearchOptions(limit: 100));
          if (files.isEmpty) break;
          await client.storage
              .from(bucket)
              .remove(files.map((f) => '$ownerId/${f.name}').toList());
        }
      } catch (e) {
        debugPrint('Storage cleanup for $bucket failed: $e');
      }
    }

    // 2. Delete the account server-side. This MUST succeed: if it fails we surface the
    //    error and keep the user signed in rather than pretending the account is gone.
    await client.rpc('delete_user_account');

    // 3. Wipe local state.
    await signOut(force: true);
  }

  // --- Properties API ---

  Future<void> ensureOwnerRecordExists(String ownerId) async {
    if (_useMock || ownerId.isEmpty) return;
    try {
      final res = await Supabase.instance.client
          .from('owners')
          .select('id')
          .eq('id', ownerId)
          .maybeSingle();

      if (res == null) {
        final user = Supabase.instance.client.auth.currentUser;
        final meta = user?.userMetadata ?? {};
        // Plain profile columns only: plan / created_at are server-controlled and
        // public.owners has no updated_at column.
        final map = {
          'id': ownerId,
          'full_name': meta['full_name'] as String? ?? user?.email?.split('@').first ?? 'Property Owner',
          'business_name': meta['business_name'] as String? ?? 'Bhai App PG',
          'mobile_no': meta['mobile_no'] as String? ?? '',
          'email': user?.email ?? '',
        };
        await Supabase.instance.client.from('owners').upsert(map, ignoreDuplicates: true);
      }
    } catch (e) {
      debugPrint('Notice ensuring owner record in database: $e');
    }
  }

  Future<List<Property>> getProperties() async {
    if (_useMock) {
      return _mockProperties.where((p) => p.ownerId == _currentOwnerId).toList();
    } else {
      final ownerId = currentOwnerId;
      if (ownerId == null || ownerId.isEmpty) {
        return [];
      }

      // Offline First: Return cached properties immediately to eliminate DB read delays
      final cachedForOwner = _cachedProperties.where((p) => p.ownerId == ownerId).toList();
      if (cachedForOwner.isNotEmpty) {
        _backgroundSyncProperties(ownerId);
        return List.from(cachedForOwner);
      }
      if (_isPhoneOnly) return [];

      try {
        final res = await Supabase.instance.client
            .from('properties')
            .select()
            .eq('owner_id', ownerId);
        final list = _mergePending<Property>(
            'properties',
            (res as List).map((json) => Property.fromJson(json)).toList(),
            _cachedProperties.where((p) => p.ownerId == ownerId),
            (p) => p.id);
        _cachedProperties.removeWhere((p) => p.ownerId == ownerId);
        _cachedProperties.addAll(list);
        await _saveOfflineDataToDisk();
        return list;
      } catch (e) {
        debugPrint('Error fetching properties from Supabase (serving cache): $e');
        return cachedForOwner;
      }
    }
  }

  void _backgroundSyncProperties(String ownerId) {
    if (_isPhoneOnly) return;
    if (_lastPropertiesSync != null &&
        DateTime.now().difference(_lastPropertiesSync!).inMinutes < 3) {
      return; // Throttled to minimize Supabase reads
    }
    _lastPropertiesSync = DateTime.now();
    Future.microtask(() async {
      try {
        final res = await Supabase.instance.client
            .from('properties')
            .select()
            .eq('owner_id', ownerId);
        final list = _mergePending<Property>(
            'properties',
            (res as List).map((json) => Property.fromJson(json)).toList(),
            _cachedProperties.where((p) => p.ownerId == ownerId),
            (p) => p.id);
        _cachedProperties.removeWhere((p) => p.ownerId == ownerId);
        _cachedProperties.addAll(list);
        await _saveOfflineDataToDisk();
      } catch (e) {
        debugPrint('Notice in background properties sync: $e');
      }
    });
  }

  Future<Property> addProperty(Property property) async {
    final ownerId = currentOwnerId ?? _currentOwnerId;
    if (_useMock) {
      final id = 'prop-${DateTime.now().millisecondsSinceEpoch}';
      final newProp = Property(
        id: id,
        ownerId: ownerId ?? '11111111-1111-1111-1111-111111111111',
        name: property.name,
        address: property.address,
        city: property.city,
        state: property.state,
        pincode: property.pincode,
        propertyType: property.propertyType,
        contactNo: property.contactNo,
        photos: property.photos,
        createdAt: DateTime.now(),
      );
      _mockProperties.add(newProp);
      await _saveMockDataToDisk();
      return newProp;
    } else {
      final propId = property.id.isNotEmpty ? property.id : const Uuid().v4();
      final effectiveOwnerId = property.ownerId.isNotEmpty ? property.ownerId : (ownerId ?? '');
      final newProp = Property(
        id: propId,
        ownerId: effectiveOwnerId,
        name: property.name,
        address: property.address,
        city: property.city,
        state: property.state,
        pincode: property.pincode,
        geoLatitude: property.geoLatitude,
        geoLongitude: property.geoLongitude,
        propertyType: property.propertyType,
        contactNo: property.contactNo,
        photos: property.photos,
        createdAt: property.createdAt,
      );

      // Optimistic write to local cache & disk
      _cachedProperties.removeWhere((p) => p.id == propId);
      _cachedProperties.add(newProp);
      await _saveOfflineDataToDisk();

      final payload = newProp.toJson();
      payload['id'] = propId;
      final serverProp = await _sendOrQueue<Property>(
        table: 'properties',
        action: 'insert',
        data: payload,
        send: () async {
          await ensureOwnerRecordExists(effectiveOwnerId);
          final res =
              await Supabase.instance.client.from('properties').insert(payload).select().single();
          return Property.fromJson(res);
        },
        undo: () => _cachedProperties.removeWhere((p) => p.id == propId),
      );
      if (serverProp == null) return newProp;
      final idx = _cachedProperties.indexWhere((p) => p.id == propId);
      if (idx != -1) _cachedProperties[idx] = serverProp;
      await _saveOfflineDataToDisk();
      return serverProp;
    }
  }

  Future<void> updateProperty(Property property) async {
    final ownerId = currentOwnerId ?? _currentOwnerId;
    if (_useMock) {
      final idx = _mockProperties.indexWhere((p) => p.id == property.id);
      if (idx != -1) {
        _mockProperties[idx] = property;
        await _saveMockDataToDisk();
      }
    } else {
      final idx = _cachedProperties.indexWhere((p) => p.id == property.id);
      final previous = idx != -1 ? _cachedProperties[idx] : null;
      if (idx != -1) {
        _cachedProperties[idx] = property;
      } else {
        _cachedProperties.add(property);
      }
      await _saveOfflineDataToDisk();

      final effectiveOwnerId = property.ownerId.isNotEmpty ? property.ownerId : (ownerId ?? '');
      final payload = property.toJson();
      if ((payload['owner_id'] == null || payload['owner_id'] == '') && effectiveOwnerId.isNotEmpty) {
        payload['owner_id'] = effectiveOwnerId;
      }
      await _sendOrQueue<void>(
        table: 'properties',
        action: 'update',
        id: property.id,
        data: payload,
        send: () async {
          await ensureOwnerRecordExists(effectiveOwnerId);
          await Supabase.instance.client.from('properties').update(payload).eq('id', property.id);
        },
        undo: () => _putBack(_cachedProperties, previous, (p) => p.id == property.id),
      );
    }
  }

  Future<void> deleteProperty(String propertyId) async {
    if (_useMock) {
      _mockProperties.removeWhere((p) => p.id == propertyId);
      _mockRooms.removeWhere((r) => r.propertyId == propertyId);
      final removedStayIds = _mockStays.where((s) => s.propertyId == propertyId).map((s) => s.id).toSet();
      _mockStays.removeWhere((s) => s.propertyId == propertyId);
      _mockPayments.removeWhere((pay) => removedStayIds.contains(pay.stayId));
      await _saveMockDataToDisk();
    } else {
      final undo = _deletionUndo(
        properties: _cachedProperties.where((p) => p.id == propertyId),
        rooms: _cachedRooms[propertyId] ?? const [],
        stays: _cachedStays.where((s) => s.propertyId == propertyId),
      );
      _cachedProperties.removeWhere((p) => p.id == propertyId);
      _cachedRooms.remove(propertyId);
      final removedStayIds = _cachedStays.where((s) => s.propertyId == propertyId).map((s) => s.id).toSet();
      _cachedStays.removeWhere((s) => s.propertyId == propertyId);
      for (final sid in removedStayIds) {
        _cachedPayments.remove(sid);
      }
      await _saveOfflineDataToDisk();

      await _sendOrQueue<void>(
        table: 'properties',
        action: 'delete',
        id: propertyId,
        send: () => Supabase.instance.client.from('properties').delete().eq('id', propertyId),
        undo: undo,
      );
    }
  }

  // --- Rooms API ---

  List<Room> reconcileRoomsWithActiveStays(List<Room> rooms, {String? propertyId}) {
    final stays = _useMock ? _mockStays : _cachedStays;
    final activeStays = stays.where((s) => s.status == 'active').toList();

    final updatedList = <Room>[];
    for (var room in rooms) {
      final actualOccupancy = activeStays.where((s) => s.roomId == room.id).length;
      final expectedStatus = actualOccupancy >= room.capacity
          ? RoomStatus.full
          : (room.status == RoomStatus.maintenance ? RoomStatus.maintenance : RoomStatus.available);

      if (room.currentOccupancy != actualOccupancy || (room.status != expectedStatus && room.status != RoomStatus.maintenance)) {
        final reconciled = Room(
          id: room.id,
          propertyId: room.propertyId,
          roomNumber: room.roomNumber,
          capacity: room.capacity,
          currentOccupancy: actualOccupancy,
          rentalType: room.rentalType,
          dailyRate: room.dailyRate,
          monthlyRate: room.monthlyRate,
          hourlyRate: room.hourlyRate,
          minimumDays: room.minimumDays,
          minimumCharge: room.minimumCharge,
          status: expectedStatus,
          photos: room.photos,
          createdAt: room.createdAt,
        );
        updatedList.add(reconciled);

        if (_useMock) {
          final idx = _mockRooms.indexWhere((r) => r.id == room.id);
          if (idx != -1) _mockRooms[idx] = reconciled;
        } else {
          final propRooms = _cachedRooms[room.propertyId];
          if (propRooms != null) {
            final idx = propRooms.indexWhere((r) => r.id == room.id);
            if (idx != -1) propRooms[idx] = reconciled;
          }
          Future.microtask(() async {
            try {
              await Supabase.instance.client.from('rooms').update({
                'current_occupancy': actualOccupancy,
                'status': expectedStatus.toString().split('.').last,
              }).eq('id', room.id);
            } catch (e) {
              debugPrint('Notice during auto-healing room ${room.roomNumber} occupancy: $e');
            }
          });
        }
      } else {
        updatedList.add(room);
      }
    }
    return updatedList;
  }

  Future<List<Room>> getRooms(String propertyId) async {
    if (_useMock) {
      final list = _mockRooms.where((r) => r.propertyId == propertyId).toList();
      return reconcileRoomsWithActiveStays(list, propertyId: propertyId);
    } else {
      final cached = _cachedRooms[propertyId];
      if (cached != null && cached.isNotEmpty) {
        _backgroundSyncRooms(propertyId);
        return reconcileRoomsWithActiveStays(List.from(cached), propertyId: propertyId);
      }
      if (_isPhoneOnly) return [];

      try {
        final res = await Supabase.instance.client
            .from('rooms')
            .select()
            .eq('property_id', propertyId);
        final list = _mergePending<Room>(
            'rooms',
            (res as List).map((json) => Room.fromJson(json)).toList(),
            _cachedRooms[propertyId] ?? const <Room>[],
            (r) => r.id);
        final reconciled = reconcileRoomsWithActiveStays(list, propertyId: propertyId);
        _cachedRooms[propertyId] = reconciled;
        await _saveOfflineDataToDisk();
        return List<Room>.from(reconciled);
      } catch (e) {
        debugPrint('Error fetching rooms (serving cache): $e');
        return reconcileRoomsWithActiveStays(cached ?? [], propertyId: propertyId);
      }
    }
  }

  void _backgroundSyncRooms(String propertyId) {
    if (_isPhoneOnly) return;
    final lastSync = _lastRoomsSync[propertyId];
    if (lastSync != null && DateTime.now().difference(lastSync).inMinutes < 3) {
      return;
    }
    _lastRoomsSync[propertyId] = DateTime.now();
    Future.microtask(() async {
      try {
        final res = await Supabase.instance.client
            .from('rooms')
            .select()
            .eq('property_id', propertyId);
        final list = _mergePending<Room>(
            'rooms',
            (res as List).map((json) => Room.fromJson(json)).toList(),
            _cachedRooms[propertyId] ?? const <Room>[],
            (r) => r.id);
        _cachedRooms[propertyId] = reconcileRoomsWithActiveStays(list, propertyId: propertyId);
        await _saveOfflineDataToDisk();
      } catch (e) {
        debugPrint('Notice in background rooms sync: $e');
      }
    });
  }

  Future<Room> addRoom(Room room) async {
    if (_useMock) {
      final id = 'room-${DateTime.now().millisecondsSinceEpoch}';
      final newRoom = Room(
        id: id,
        propertyId: room.propertyId,
        roomNumber: room.roomNumber,
        capacity: room.capacity,
        currentOccupancy: 0,
        rentalType: room.rentalType,
        dailyRate: room.dailyRate,
        monthlyRate: room.monthlyRate,
        hourlyRate: room.hourlyRate,
        minimumDays: room.minimumDays,
        minimumCharge: room.minimumCharge,
        status: RoomStatus.available,
        photos: room.photos,
        createdAt: DateTime.now(),
      );
      _mockRooms.add(newRoom);
      await _saveMockDataToDisk();
      return newRoom;
    } else {
      final roomId = room.id.isNotEmpty ? room.id : const Uuid().v4();
      final newRoom = Room(
        id: roomId,
        propertyId: room.propertyId,
        roomNumber: room.roomNumber,
        capacity: room.capacity,
        currentOccupancy: room.currentOccupancy,
        rentalType: room.rentalType,
        dailyRate: room.dailyRate,
        monthlyRate: room.monthlyRate,
        hourlyRate: room.hourlyRate,
        minimumDays: room.minimumDays,
        minimumCharge: room.minimumCharge,
        status: room.status,
        photos: room.photos,
        createdAt: room.createdAt,
      );

      _cachedRooms.putIfAbsent(room.propertyId, () => []);
      _cachedRooms[room.propertyId]!.removeWhere((r) => r.id == roomId);
      _cachedRooms[room.propertyId]!.add(newRoom);
      await _saveOfflineDataToDisk();

      final payload = newRoom.toJson();
      payload['id'] = roomId;
      final serverRoom = await _sendOrQueue<Room>(
        table: 'rooms',
        action: 'insert',
        data: payload,
        send: () async {
          final res = await Supabase.instance.client.from('rooms').insert(payload).select().single();
          return Room.fromJson(res);
        },
        undo: () => _cachedRooms[room.propertyId]?.removeWhere((r) => r.id == roomId),
      );
      if (serverRoom == null) return newRoom;
      final list = _cachedRooms[room.propertyId];
      final idx = list?.indexWhere((r) => r.id == roomId) ?? -1;
      if (idx != -1) list![idx] = serverRoom;
      await _saveOfflineDataToDisk();
      return serverRoom;
    }
  }

  Future<Room> updateRoom(Room room) async {
    if (_useMock) {
      final idx = _mockRooms.indexWhere((r) => r.id == room.id);
      if (idx != -1) {
        _mockRooms[idx] = room;
        await _saveMockDataToDisk();
      }
      return room;
    } else {
      final undoRooms = _roomsUndo({room.propertyId});
      final list = _cachedRooms[room.propertyId];
      if (list != null) {
        final idx = list.indexWhere((r) => r.id == room.id);
        if (idx != -1) {
          list[idx] = room;
        } else {
          list.add(room);
        }
      } else {
        _cachedRooms[room.propertyId] = [room];
      }
      await _saveOfflineDataToDisk();

      final payload = room.toJson();
      final serverRoom = await _sendOrQueue<Room>(
        table: 'rooms',
        action: 'update',
        id: room.id,
        data: payload,
        send: () async {
          final res = await Supabase.instance.client
              .from('rooms')
              .update(payload)
              .eq('id', room.id)
              .select()
              .single();
          return Room.fromJson(res);
        },
        undo: undoRooms,
      );
      if (serverRoom == null) return room;
      final currentList = _cachedRooms[room.propertyId];
      final sIdx = currentList?.indexWhere((r) => r.id == room.id) ?? -1;
      if (sIdx != -1) currentList![sIdx] = serverRoom;
      await _saveOfflineDataToDisk();
      return serverRoom;
    }
  }

  Future<void> deleteRoom(String roomId, String propertyId) async {
    if (_useMock) {
      _mockRooms.removeWhere((r) => r.id == roomId);
      final removedStayIds = _mockStays.where((s) => s.roomId == roomId).map((s) => s.id).toSet();
      _mockStays.removeWhere((s) => s.roomId == roomId);
      _mockPayments.removeWhere((pay) => removedStayIds.contains(pay.stayId));
      await _saveMockDataToDisk();
    } else {
      final undo = _deletionUndo(
        rooms: (_cachedRooms[propertyId] ?? const <Room>[]).where((r) => r.id == roomId),
        stays: _cachedStays.where((s) => s.roomId == roomId),
      );
      if (_cachedRooms[propertyId] != null) {
        _cachedRooms[propertyId]!.removeWhere((r) => r.id == roomId);
      }
      final removedStayIds = _cachedStays.where((s) => s.roomId == roomId).map((s) => s.id).toSet();
      _cachedStays.removeWhere((s) => s.roomId == roomId);
      for (final sid in removedStayIds) {
        _cachedPayments.remove(sid);
      }
      await _saveOfflineDataToDisk();

      await _sendOrQueue<void>(
        table: 'rooms',
        action: 'delete',
        id: roomId,
        send: () => Supabase.instance.client.from('rooms').delete().eq('id', roomId),
        undo: undo,
      );
    }
  }

  // --- Persons / Guests API ---

  Future<Person?> searchGuestByAadhaar(String aadhaar) async {
    final clean = aadhaar.trim();
    if (clean.isEmpty) return null;

    if (_useMock) {
      final matches = _mockPersons.where((p) => p.aadhaarNo == clean);
      return matches.isNotEmpty ? matches.first : null;
    } else {
      // 1. Exact-match lookup through the server RPC (the guest registry is shared
      //    between owners, but is not directly readable table-wide). Premium only.
      if (isOnlineStorageAllowed) try {
        final res = await Supabase.instance.client
            .rpc('lookup_person', params: {'p_aadhaar': clean});
        final rows = res as List;
        if (rows.isNotEmpty) {
          final person = Person.fromJson(Map<String, dynamic>.from(rows.first as Map));
          _cachedPersons.removeWhere((p) => p.id == person.id);
          _cachedPersons.add(person);
          await _saveOfflineDataToDisk();
          return person;
        }
      } catch (e) {
        debugPrint('Error searching guest by Aadhaar (offline fallback): $e');
      }

      // 2. Fallback to local cached persons if offline
      final cachedMatches = _cachedPersons.where((p) => p.aadhaarNo == clean);
      if (cachedMatches.isNotEmpty) {
        return cachedMatches.first;
      }
      return null;
    }
  }

  Future<Person?> searchGuestByMobile(String mobile) async {
    final clean = mobile.replaceAll(RegExp(r'\D'), '').trim();
    if (clean.isEmpty) return null;

    if (_useMock) {
      final matches = _mockPersons.where((p) => p.mobileNo.replaceAll(RegExp(r'\D'), '') == clean);
      return matches.isNotEmpty ? matches.first : null;
    } else {
      // Mobile numbers are shared (families) and must not be usable to enumerate
      // other owners' guests, so this only searches records already visible to
      // this owner (the local cache).
      final cachedMatches = _cachedPersons.where((p) => p.mobileNo.replaceAll(RegExp(r'\D'), '') == clean);
      if (cachedMatches.isNotEmpty) {
        return cachedMatches.first;
      }
      return null;
    }
  }

  /// The reported guest with this Aadhaar or mobile number, if there is one.
  /// [onNotChecked] is called when the reports of other owners could not be looked at,
  /// so that no warning is not mistaken for a good sign.
  Future<Person?> checkIfBlacklisted({
    String? aadhaar,
    String? mobile,
    VoidCallback? onNotChecked,
  }) async {
    final cleanAadhaar = aadhaar?.trim() ?? '';
    final cleanMobile = mobile?.replaceAll(RegExp(r'\D'), '').trim() ?? '';

    if (cleanAadhaar.isEmpty && cleanMobile.isEmpty) return null;

    // A mobile number can be shared or given to someone else, so the Aadhaar counts first.
    Person? sameAadhaar, sameMobile;
    for (final p in _useMock ? _mockPersons : _cachedPersons) {
      if (!p.isBlacklisted) continue;
      if (cleanAadhaar.isNotEmpty && p.aadhaarNo == cleanAadhaar) sameAadhaar ??= p;
      if (cleanMobile.isNotEmpty && p.mobileNo.replaceAll(RegExp(r'\D'), '') == cleanMobile) {
        sameMobile ??= p;
      }
    }
    if (sameAadhaar != null) return sameAadhaar;

    // Ask the server about every owner's reports (parameters are bound by the RPC; no
    // user input is interpolated into a filter string). Premium only.
    if (_useMock || !isOnlineStorageAllowed) return sameMobile;
    try {
      final res = await Supabase.instance.client.rpc('check_blacklist', params: {
        'p_aadhaar': cleanAadhaar.isEmpty ? null : cleanAadhaar,
        'p_mobile': cleanMobile.isEmpty ? null : cleanMobile,
      }).timeout(const Duration(seconds: 10));
      if ((res as List).isNotEmpty) {
        final p = Person.fromJson(Map<String, dynamic>.from(res.first as Map));
        _cachedPersons.removeWhere((item) => item.id == p.id);
        _cachedPersons.add(p);
        await _saveOfflineDataToDisk();
        return p;
      }
    } catch (e) {
      debugPrint('Notice checking blacklist in Supabase: $e');
      onNotChecked?.call();
      return sameMobile;
    }
    return null;
  }

  static const _uncheckedGuestsKey = 'guests_not_checked_for_fraud';

  /// Remembers a guest added while other owners' reports could not be looked at.
  Future<void> _checkForFraudLater(String guestId) async {
    final prefs = await SharedPreferences.getInstance();
    final key = '${_uncheckedGuestsKey}_$currentOwnerId';
    await prefs.setStringList(key, {...?prefs.getStringList(key), guestId}.toList());
  }

  /// Checks the guests that were added without internet. Gives those that turn out to be
  /// reported, once.
  Future<List<({Person guest, Person report})>> findReportedAmongUncheckedGuests() async {
    if (_useMock || !isOnlineStorageAllowed || currentOwnerId == null) return const [];
    final prefs = await SharedPreferences.getInstance();
    final key = '${_uncheckedGuestsKey}_$currentOwnerId';
    final found = <({Person guest, Person report})>[];
    for (final id in prefs.getStringList(key) ?? const <String>[]) {
      final guest = getCachedPersonById(id);
      var checked = true;
      final report = guest == null
          ? null
          : await checkIfBlacklisted(
              aadhaar: guest.aadhaarNo,
              mobile: guest.mobileNo,
              onNotChecked: () => checked = false,
            );
      if (!checked) break;
      if (guest != null && report != null) found.add((guest: guest, report: report));
      await prefs.setStringList(key, [...?prefs.getStringList(key)]..remove(id));
    }
    return found;
  }

  Future<Person> addGuest(Person person) async {
    // Preserve blacklist status if already blacklisted in database or cache!
    // Only the same Aadhaar is the same person. A guest who shares just the mobile number
    // of a reported one, or who this owner already has a record of, keeps their own record.
    var checkedForFraud = true;
    final reported = await checkIfBlacklisted(
      aadhaar: person.aadhaarNo,
      mobile: person.mobileNo,
      onNotChecked: () => checkedForFraud = false,
    );
    final isSamePerson = reported != null &&
        reported.aadhaarNo == person.aadhaarNo.trim() &&
        (person.id.isEmpty || person.id == reported.id);
    final existingBlacklist = isSamePerson ? reported : null;

    final bool isAlreadyBlacklisted = (existingBlacklist != null && existingBlacklist.isBlacklisted) || person.isBlacklisted;
    final String? finalBlacklistReason = isAlreadyBlacklisted
        ? (existingBlacklist?.blacklistReason ?? person.blacklistReason)
        : null;
    final String? finalBlacklistedBy = isAlreadyBlacklisted
        ? (existingBlacklist?.blacklistedBy ?? person.blacklistedBy)
        : null;
    final DateTime? finalBlacklistedAt = isAlreadyBlacklisted
        ? (existingBlacklist?.blacklistedAt ?? person.blacklistedAt)
        : null;

    if (_useMock) {
      final id = existingBlacklist?.id.isNotEmpty == true
          ? existingBlacklist!.id
          : (person.id.isNotEmpty ? person.id : 'guest-${DateTime.now().millisecondsSinceEpoch}');
      final newPerson = Person(
        id: id,
        name: person.name,
        mobileNo: person.mobileNo,
        aadhaarNo: person.aadhaarNo,
        fatherName: person.fatherName,
        motherName: person.motherName,
        wifeName: person.wifeName,
        wifeMobileNo: person.wifeMobileNo,
        policeStationCircle: person.policeStationCircle,
        aadhaarCardPhoto: person.aadhaarCardPhoto,
        personPhoto: person.personPhoto.isNotEmpty
            ? person.personPhoto
            : 'https://images.unsplash.com/photo-1535713875002-d1d0cf377fde',
        address: person.address,
        city: person.city,
        state: person.state,
        pincode: person.pincode,
        dob: person.dob,
        isBlacklisted: isAlreadyBlacklisted,
        blacklistReason: finalBlacklistReason,
        blacklistedBy: finalBlacklistedBy,
        blacklistedAt: finalBlacklistedAt,
        createdByOwnerId: existingBlacklist?.createdByOwnerId.isNotEmpty == true ? existingBlacklist!.createdByOwnerId : _currentOwnerId!,
        createdAt: existingBlacklist?.createdAt ?? DateTime.now(),
      );
      _mockPersons.removeWhere((p) => p.id == id);
      _mockPersons.add(newPerson);
      await _saveMockDataToDisk();
      return newPerson;
    } else {
      final guestId = person.id.isNotEmpty
          ? person.id
          : (existingBlacklist?.id.isNotEmpty == true ? existingBlacklist!.id : const Uuid().v4());
      final ownerId = currentOwnerId ?? _currentOwnerId ?? '';
      if (ownerId.isEmpty) {
        throw Exception(tr('Please sign in again to continue.'));
      }

      // A guest profile created by ANOTHER owner is a shared record: never overwrite
      // it (the server also rejects it). Reuse it as-is for the new stay.
      final existingCreator = (existingBlacklist?.createdByOwnerId.isNotEmpty == true)
          ? existingBlacklist!.createdByOwnerId
          : person.createdByOwnerId;
      if (guestId.isNotEmpty &&
          (person.id.isNotEmpty || existingBlacklist != null) &&
          existingCreator.isNotEmpty &&
          existingCreator != ownerId) {
        final shared = existingBlacklist ?? getCachedPersonById(guestId) ?? person;
        _cachedPersons.removeWhere((p) => p.id == shared.id);
        _cachedPersons.add(shared);
        await _saveOfflineDataToDisk();
        return shared;
      }

      final newPerson = Person(
        id: guestId,
        name: person.name,
        mobileNo: person.mobileNo,
        aadhaarNo: person.aadhaarNo,
        fatherName: person.fatherName,
        motherName: person.motherName,
        wifeName: person.wifeName,
        wifeMobileNo: person.wifeMobileNo,
        policeStationCircle: person.policeStationCircle,
        aadhaarCardPhoto: person.aadhaarCardPhoto,
        personPhoto: person.personPhoto.isNotEmpty ? person.personPhoto : '',
        address: person.address,
        city: person.city,
        state: person.state,
        pincode: person.pincode,
        dob: person.dob,
        isBlacklisted: isAlreadyBlacklisted,
        blacklistReason: finalBlacklistReason,
        blacklistedBy: finalBlacklistedBy,
        blacklistedAt: finalBlacklistedAt,
        createdByOwnerId: existingBlacklist?.createdByOwnerId.isNotEmpty == true ? existingBlacklist!.createdByOwnerId : ownerId,
        createdAt: existingBlacklist?.createdAt ?? person.createdAt,
      );

      final previous = getCachedPersonById(guestId);

      // Optimistically add to local cache & disk
      _cachedPersons.removeWhere((p) => p.id == guestId);
      _cachedPersons.add(newPerson);
      await _saveOfflineDataToDisk();
      if (!checkedForFraud) await _checkForFraudLater(guestId);

      final data = newPerson.toJson();
      data['id'] = guestId;
      if (ownerId.isNotEmpty && (existingBlacklist == null || existingBlacklist.createdByOwnerId.isEmpty)) {
        data['created_by_owner_id'] = ownerId;
      }

      final serverPerson = await _sendOrQueue<Person>(
        table: 'persons',
        action: 'insert',
        data: data,
        send: () async {
          final res = await Supabase.instance.client.from('persons').upsert(data).select().single();
          return Person.fromJson(res);
        },
        undo: () => _putBack(_cachedPersons, previous, (p) => p.id == guestId),
      );
      if (serverPerson == null) return newPerson;
      final idx = _cachedPersons.indexWhere((p) => p.id == guestId);
      if (idx != -1) _cachedPersons[idx] = serverPerson;
      await _saveOfflineDataToDisk();
      return serverPerson;
    }
  }

  Future<Person> updateGuest(Person person) async {
    if (_useMock) {
      final idx = _mockPersons.indexWhere((p) => p.id == person.id);
      if (idx != -1) {
        _mockPersons[idx] = person;
        await _saveMockDataToDisk();
      }
      return person;
    } else {
      final previous = getCachedPersonById(person.id);
      final idx = _cachedPersons.indexWhere((p) => p.id == person.id);
      if (idx != -1) {
        _cachedPersons[idx] = person;
      } else {
        _cachedPersons.add(person);
      }
      await _saveOfflineDataToDisk();

      // Blacklist state, ownership and id are server-controlled: never sent from here.
      final data = person.toJson()
        ..remove('id')
        ..remove('created_by_owner_id')
        ..remove('created_at')
        ..remove('is_blacklisted')
        ..remove('blacklist_reason')
        ..remove('blacklisted_by')
        ..remove('blacklisted_at');
      final serverPerson = await _sendOrQueue<Person>(
        table: 'persons',
        action: 'update',
        id: person.id,
        data: data,
        send: () async {
          final res = await Supabase.instance.client
              .from('persons')
              .update(data)
              .eq('id', person.id)
              .select()
              .single();
          return Person.fromJson(res);
        },
        undo: () => _putBack(_cachedPersons, previous, (p) => p.id == person.id),
      );
      if (serverPerson == null) return person;
      final sIdx = _cachedPersons.indexWhere((p) => p.id == person.id);
      if (sIdx != -1) _cachedPersons[sIdx] = serverPerson;
      await _saveOfflineDataToDisk();
      return serverPerson;
    }
  }

  Future<void> blacklistGuest(String personId, String reason, ReportCategory reportType) async {
    if (_useMock) {
      final idx = _mockPersons.indexWhere((p) => p.id == personId);
      if (idx != -1) {
        final p = _mockPersons[idx];
        _mockPersons[idx] = Person(
          id: p.id,
          name: p.name,
          mobileNo: p.mobileNo,
          aadhaarNo: p.aadhaarNo,
          fatherName: p.fatherName,
          motherName: p.motherName,
          wifeName: p.wifeName,
          wifeMobileNo: p.wifeMobileNo,
          policeStationCircle: p.policeStationCircle,
          aadhaarCardPhoto: p.aadhaarCardPhoto,
          personPhoto: p.personPhoto,
          address: p.address,
          city: p.city,
          state: p.state,
          pincode: p.pincode,
          dob: p.dob,
          isBlacklisted: true,
          blacklistReason: reason,
          blacklistedBy: _currentOwnerId,
          blacklistedAt: DateTime.now(),
          createdByOwnerId: p.createdByOwnerId,
          createdAt: p.createdAt,
        );
      }
      _mockReportsLog.add(ReportsLog(
        id: 'report-${DateTime.now().millisecondsSinceEpoch}',
        personId: personId,
        reportedByOwnerId: _currentOwnerId!,
        reportType: reportType,
        description: reason,
        createdAt: DateTime.now(),
      ));
      await _saveMockDataToDisk();
    } else {
      final ownerId = currentOwnerId;
      if (ownerId == null || ownerId.isEmpty) {
        throw Exception(tr('Please sign in again to continue.'));
      }
      // 0. The server decides: only an owner who has hosted the guest may report them,
      //    and every report is logged. Errors are surfaced (no direct-table fallback,
      //    which would bypass those rules), and the cache only changes on success.
      await Supabase.instance.client.rpc('blacklist_guest', params: {
        'p_person_id': personId,
        'p_reason': reason,
        'p_report_type': reportType.toString().split('.').last,
      });

      // 1. Update local cache
      int pIdx = _cachedPersons.indexWhere((p) => p.id == personId);
      if (pIdx == -1) {
        try {
          final pRes = await Supabase.instance.client.from('persons').select().eq('id', personId).maybeSingle();
          if (pRes != null) {
            _cachedPersons.add(Person.fromJson(pRes));
            pIdx = _cachedPersons.length - 1;
          }
        } catch (_) {}
      }

      if (pIdx != -1) {
        final p = _cachedPersons[pIdx];
        _cachedPersons[pIdx] = Person(
          id: p.id,
          name: p.name,
          mobileNo: p.mobileNo,
          aadhaarNo: p.aadhaarNo,
          fatherName: p.fatherName,
          motherName: p.motherName,
          wifeName: p.wifeName,
          wifeMobileNo: p.wifeMobileNo,
          policeStationCircle: p.policeStationCircle,
          aadhaarCardPhoto: p.aadhaarCardPhoto,
          personPhoto: p.personPhoto,
          address: p.address,
          city: p.city,
          state: p.state,
          pincode: p.pincode,
          dob: p.dob,
          isBlacklisted: true,
          blacklistReason: reason,
          blacklistedBy: ownerId,
          blacklistedAt: DateTime.now(),
          createdByOwnerId: p.createdByOwnerId,
          createdAt: p.createdAt,
        );

        // Also update any stays in _cachedStays with this person
        for (int i = 0; i < _cachedStays.length; i++) {
          if (_cachedStays[i].personId == personId) {
            _cachedStays[i] = Stay(
              id: _cachedStays[i].id,
              personId: _cachedStays[i].personId,
              roomId: _cachedStays[i].roomId,
              propertyId: _cachedStays[i].propertyId,
              ownerId: _cachedStays[i].ownerId,
              checkInDate: _cachedStays[i].checkInDate,
              checkOutDate: _cachedStays[i].checkOutDate,
              rentalTypeUsed: _cachedStays[i].rentalTypeUsed,
              agreedRate: _cachedStays[i].agreedRate,
              status: _cachedStays[i].status,
              createdAt: _cachedStays[i].createdAt,
              rentHistory: _cachedStays[i].rentHistory,
              person: _cachedPersons[pIdx],
              room: _cachedStays[i].room,
            );
          }
        }
        await _saveOfflineDataToDisk();
      }

    }
  }

  Future<void> unblacklistGuest(String personId) async {
    final ownerId = currentOwnerId ?? _currentOwnerId;
    Person? person = getCachedPersonById(personId);
    if (person == null) {
      try {
        final res = await Supabase.instance.client.from('persons').select().eq('id', personId).maybeSingle();
        if (res != null) person = Person.fromJson(res);
      } catch (_) {}
    }

    if (person != null &&
        person.blacklistedBy != null &&
        person.blacklistedBy!.isNotEmpty &&
        person.blacklistedBy != ownerId) {
      throw Exception(tr('Only the original owner who blacklisted this person can remove their blacklist status.'));
    }

    if (_useMock) {
      final idx = _mockPersons.indexWhere((p) => p.id == personId);
      if (idx != -1) {
        final p = _mockPersons[idx];
        _mockPersons[idx] = Person(
          id: p.id,
          name: p.name,
          mobileNo: p.mobileNo,
          aadhaarNo: p.aadhaarNo,
          fatherName: p.fatherName,
          motherName: p.motherName,
          wifeName: p.wifeName,
          wifeMobileNo: p.wifeMobileNo,
          policeStationCircle: p.policeStationCircle,
          aadhaarCardPhoto: p.aadhaarCardPhoto,
          personPhoto: p.personPhoto,
          address: p.address,
          city: p.city,
          state: p.state,
          pincode: p.pincode,
          dob: p.dob,
          isBlacklisted: false,
          blacklistReason: null,
          blacklistedBy: null,
          blacklistedAt: null,
          createdByOwnerId: p.createdByOwnerId,
          createdAt: p.createdAt,
        );
      }
      await _saveMockDataToDisk();
    } else {
      // 0. Server-side ownership rule is authoritative; errors propagate to the UI.
      await Supabase.instance.client.rpc('unblacklist_guest', params: {
        'p_person_id': personId,
      });

      // 1. Update local cache
      final pIdx = _cachedPersons.indexWhere((p) => p.id == personId);
      if (pIdx != -1) {
        final p = _cachedPersons[pIdx];
        _cachedPersons[pIdx] = Person(
          id: p.id,
          name: p.name,
          mobileNo: p.mobileNo,
          aadhaarNo: p.aadhaarNo,
          fatherName: p.fatherName,
          motherName: p.motherName,
          wifeName: p.wifeName,
          wifeMobileNo: p.wifeMobileNo,
          policeStationCircle: p.policeStationCircle,
          aadhaarCardPhoto: p.aadhaarCardPhoto,
          personPhoto: p.personPhoto,
          address: p.address,
          city: p.city,
          state: p.state,
          pincode: p.pincode,
          dob: p.dob,
          isBlacklisted: false,
          blacklistReason: null,
          blacklistedBy: null,
          blacklistedAt: null,
          createdByOwnerId: p.createdByOwnerId,
          createdAt: p.createdAt,
        );

        for (int i = 0; i < _cachedStays.length; i++) {
          if (_cachedStays[i].personId == personId) {
            _cachedStays[i] = Stay(
              id: _cachedStays[i].id,
              personId: _cachedStays[i].personId,
              roomId: _cachedStays[i].roomId,
              propertyId: _cachedStays[i].propertyId,
              ownerId: _cachedStays[i].ownerId,
              checkInDate: _cachedStays[i].checkInDate,
              checkOutDate: _cachedStays[i].checkOutDate,
              rentalTypeUsed: _cachedStays[i].rentalTypeUsed,
              agreedRate: _cachedStays[i].agreedRate,
              status: _cachedStays[i].status,
              createdAt: _cachedStays[i].createdAt,
              rentHistory: _cachedStays[i].rentHistory,
              person: _cachedPersons[pIdx],
              room: _cachedStays[i].room,
            );
          }
        }
        await _saveOfflineDataToDisk();
      }

    }
  }

  Future<void> deletePerson(String personId) async {
    Person? person = getCachedPersonById(personId);
    if (person == null) {
      try {
        final res = await Supabase.instance.client.from('persons').select().eq('id', personId).maybeSingle();
        if (res != null) person = Person.fromJson(res);
      } catch (_) {}
    }
    if (person != null && person.isBlacklisted) {
      throw Exception(tr('Blacklisted guest profile cannot be deleted. You must un-blacklist the guest first.'));
    }

    if (_useMock) {
      // Decrement room occupancy for any active stay being deleted
      final activeStays = _mockStays.where((s) => s.personId == personId && s.status == 'active').toList();
      for (var stay in activeStays) {
        final rIdx = _mockRooms.indexWhere((r) => r.id == stay.roomId);
        if (rIdx != -1) {
          final r = _mockRooms[rIdx];
          final newOcc = (r.currentOccupancy - 1).clamp(0, r.capacity);
          _mockRooms[rIdx] = Room(
            id: r.id,
            propertyId: r.propertyId,
            roomNumber: r.roomNumber,
            capacity: r.capacity,
            currentOccupancy: newOcc,
            rentalType: r.rentalType,
            dailyRate: r.dailyRate,
            monthlyRate: r.monthlyRate,
            hourlyRate: r.hourlyRate,
            minimumDays: r.minimumDays,
            minimumCharge: r.minimumCharge,
            status: newOcc >= r.capacity ? RoomStatus.full : RoomStatus.available,
            photos: r.photos,
            createdAt: r.createdAt,
          );
        }
      }
      _mockPersons.removeWhere((p) => p.id == personId);
      final stayIds = _mockStays.where((s) => s.personId == personId).map((s) => s.id).toSet();
      _mockStays.removeWhere((s) => s.personId == personId);
      _mockPayments.removeWhere((pay) => stayIds.contains(pay.stayId) || pay.personId == personId);
      await _saveMockDataToDisk();
    } else {
      final undoRooms = _roomsUndo(
          _cachedStays.where((s) => s.personId == personId).map((s) => s.propertyId).toSet());
      final undoDeletion = _deletionUndo(
        persons: _cachedPersons.where((p) => p.id == personId),
        stays: _cachedStays.where((s) => s.personId == personId),
      );
      // Decrement room occupancy locally for active stays being deleted
      final activeStays = _cachedStays.where((s) => s.personId == personId && s.status == 'active').toList();
      for (var stay in activeStays) {
        final list = _cachedRooms[stay.propertyId];
        if (list != null) {
          final rIdx = list.indexWhere((r) => r.id == stay.roomId);
          if (rIdx != -1) {
            final r = list[rIdx];
            final newOcc = (r.currentOccupancy - 1).clamp(0, r.capacity);
            list[rIdx] = Room(
              id: r.id,
              propertyId: r.propertyId,
              roomNumber: r.roomNumber,
              capacity: r.capacity,
              currentOccupancy: newOcc,
              rentalType: r.rentalType,
              dailyRate: r.dailyRate,
              monthlyRate: r.monthlyRate,
              hourlyRate: r.hourlyRate,
              minimumDays: r.minimumDays,
              minimumCharge: r.minimumCharge,
              status: newOcc >= r.capacity ? RoomStatus.full : RoomStatus.available,
              photos: r.photos,
              createdAt: r.createdAt,
            );
          }
        }
      }
      _cachedPersons.removeWhere((p) => p.id == personId);
      final stayIds = _cachedStays.where((s) => s.personId == personId).map((s) => s.id).toSet();
      _cachedStays.removeWhere((s) => s.personId == personId);
      for (final sid in stayIds) {
        _cachedPayments.remove(sid);
      }
      await _saveOfflineDataToDisk();

      await _sendOrQueue<void>(
        table: 'persons',
        action: 'delete',
        id: personId,
        send: () => Supabase.instance.client.from('persons').delete().eq('id', personId),
        undo: () {
          undoDeletion();
          undoRooms();
        },
      );
    }
  }

  Person? getCachedPersonById(String personId) {
    final list = _useMock ? _mockPersons : _cachedPersons;
    final matches = list.where((p) => p.id == personId);
    if (matches.isNotEmpty) return matches.first;
    final altList = _useMock ? _cachedPersons : _mockPersons;
    final altMatches = altList.where((p) => p.id == personId);
    return altMatches.isNotEmpty ? altMatches.first : null;
  }

  Property? getCachedPropertyById(String propertyId) {
    final list = _useMock ? _mockProperties : _cachedProperties;
    final matches = list.where((p) => p.id == propertyId);
    if (matches.isNotEmpty) return matches.first;
    final altList = _useMock ? _cachedProperties : _mockProperties;
    final altMatches = altList.where((p) => p.id == propertyId);
    return altMatches.isNotEmpty ? altMatches.first : null;
  }

  Room? getCachedRoomById(String roomId, [String? propertyId]) {
    if (_useMock) {
      final matches = _mockRooms.where((r) => r.id == roomId);
      return matches.isNotEmpty ? matches.first : null;
    } else {
      if (propertyId != null && _cachedRooms[propertyId] != null) {
        final matches = _cachedRooms[propertyId]!.where((r) => r.id == roomId);
        if (matches.isNotEmpty) return matches.first;
      }
      for (final roomList in _cachedRooms.values) {
        final matches = roomList.where((r) => r.id == roomId);
        if (matches.isNotEmpty) return matches.first;
      }
      return null;
    }
  }

  List<Room> getCachedRooms(String propertyId) {
    if (_useMock) {
      return _mockRooms.where((r) => r.propertyId == propertyId).toList();
    }
    return _cachedRooms[propertyId] ?? [];
  }

  Future<List<GuestStayHistory>> getGuestStayHistory(String personId) async {
    if (_useMock) {
      // Reconstruct history from mock stays & properties & rooms
      final history = <GuestStayHistory>[];
      for (var stay in _mockStays.where((s) => s.personId == personId)) {
        final prop = _mockProperties.firstWhere((p) => p.id == stay.propertyId,
            orElse: () => Property(
                  id: '',
                  ownerId: '',
                  name: 'Unknown PG',
                  address: '',
                  city: 'City',
                  state: '',
                  pincode: '',
                  propertyType: 'PG',
                  contactNo: '',
                  photos: [],
                  createdAt: DateTime.now(),
                ));
        final room = _mockRooms.firstWhere((r) => r.id == stay.roomId,
            orElse: () => Room(
                  id: '',
                  propertyId: '',
                  roomNumber: 'N/A',
                  capacity: 0,
                  currentOccupancy: 0,
                  rentalType: 'both',
                  dailyRate: 0,
                  monthlyRate: 0,
                  hourlyRate: 0,
                  status: RoomStatus.available,
                  photos: [],
                  createdAt: DateTime.now(),
                ));

        history.add(GuestStayHistory(
          stayId: stay.id,
          personId: personId,
          checkInDate: stay.checkInDate,
          checkOutDate: stay.checkOutDate,
          status: stay.status,
          propertyType: prop.propertyType,
          propertyName: prop.name,
          propertyCity: prop.city,
          roomNumber: room.roomNumber,
        ));
      }
      return history;
    } else {
      if (!isOnlineStorageAllowed) return _stayHistoryOnPhone(personId);
      try {
        final res = await Supabase.instance.client
            .rpc('get_guest_stay_history', params: {'p_person_id': personId});
        return (res as List)
            .map((json) => GuestStayHistory.fromJson(Map<String, dynamic>.from(json as Map)))
            .toList();
      } catch (e) {
        debugPrint('Error fetching guest stay history: $e');
        return [];
      }
    }
  }

  /// Stays of a guest with this owner, newest first, from this phone's records.
  List<GuestStayHistory> _stayHistoryOnPhone(String personId) {
    final stays = _cachedStays.where((s) => s.personId == personId).toList()
      ..sort((a, b) => b.checkInDate.compareTo(a.checkInDate));
    return [
      for (final stay in stays)
        GuestStayHistory(
          stayId: stay.id,
          personId: personId,
          checkInDate: stay.checkInDate,
          checkOutDate: stay.checkOutDate,
          status: stay.status,
          propertyType: getCachedPropertyById(stay.propertyId)?.propertyType ?? 'PG',
          propertyName: getCachedPropertyById(stay.propertyId)?.name ?? '',
          propertyCity: getCachedPropertyById(stay.propertyId)?.city ?? '',
          roomNumber: getCachedRoomById(stay.roomId, stay.propertyId)?.roomNumber ?? '',
        ),
    ];
  }

  Future<GuestStayHistory?> getActiveStayForPerson(String personId) async {
    if (_useMock) {
      final active = _mockStays.where((s) => s.personId == personId && s.status == 'active');
      if (active.isNotEmpty) {
        final stay = active.first;
        final prop = _mockProperties.firstWhere(
          (p) => p.id == stay.propertyId,
          orElse: () => Property(
            id: '',
            ownerId: '',
            name: 'Previous Property',
            address: '',
            city: 'Kerala',
            state: 'Kerala',
            pincode: '',
            propertyType: 'PG',
            contactNo: '',
            photos: [],
            createdAt: DateTime.now(),
          ),
        );
        final room = _mockRooms.firstWhere(
          (r) => r.id == stay.roomId,
          orElse: () => Room(
            id: '',
            propertyId: '',
            roomNumber: 'N/A',
            capacity: 0,
            currentOccupancy: 0,
            rentalType: 'monthly',
            dailyRate: 0,
            monthlyRate: 0,
            hourlyRate: 0,
            status: RoomStatus.available,
            photos: [],
            createdAt: DateTime.now(),
          ),
        );
        return GuestStayHistory(
          stayId: stay.id,
          personId: personId,
          checkInDate: stay.checkInDate,
          checkOutDate: stay.checkOutDate,
          status: stay.status,
          propertyType: prop.propertyType,
          propertyName: prop.name,
          propertyCity: prop.city,
          roomNumber: room.roomNumber,
        );
      }
      return null;
    } else {
      if (!isOnlineStorageAllowed) {
        final active = _stayHistoryOnPhone(personId).where((s) => s.status == 'active');
        return active.isEmpty ? null : active.first;
      }
      try {
        // Cross-owner check ("is this guest already staying somewhere else?")
        // goes through an RPC; stays of other owners are not directly readable.
        final res = await Supabase.instance.client
            .rpc('get_active_stay_for_person', params: {'p_person_id': personId});
        final rows = res as List;
        if (rows.isNotEmpty) {
          return GuestStayHistory.fromJson(Map<String, dynamic>.from(rows.first as Map));
        }
        return null;
      } catch (e) {
        debugPrint('Error checking active stay for person: $e');
        return null;
      }
    }
  }

  // --- Stays / Bookings API ---

  /// Loads the whole payment ledger visible to this owner in one paginated pass.
  ///
  /// Dashboard balances are computed from the local payment cache, which used to be
  /// filled lazily per stay - so on a fresh install / new device every stay looked
  /// completely unpaid until it was opened. Payments still waiting to sync are kept.
  Future<void> _syncAllPayments() async {
    try {
      final all = <Payment>[];
      const pageSize = 1000; // PostgREST caps a response at 1000 rows
      for (var from = 0;; from += pageSize) {
        final res = await Supabase.instance.client
            .from('payments')
            .select()
            .order('created_at', ascending: true)
            .order('id', ascending: true)
            .range(from, from + pageSize - 1);
        final rows = res as List;
        all.addAll(rows.map((j) => Payment.fromJson(Map<String, dynamic>.from(j as Map))));
        if (rows.length < pageSize) break;
      }

      final byStay = <String, List<Payment>>{};
      for (final p in all) {
        byStay.putIfAbsent(p.stayId, () => []).add(p);
      }
      for (final list in byStay.values) {
        list.sort((a, b) => b.paidAt.compareTo(a.paidAt));
      }

      final stayIds = {..._cachedPayments.keys, ...byStay.keys};
      for (final sid in stayIds) {
        _cachedPayments[sid] = _mergePendingPayments(sid, byStay[sid] ?? const []);
      }
      await _saveOfflineDataToDisk();
    } catch (e) {
      debugPrint('Notice syncing payment ledger: $e');
    }
  }

  /// Server list + local payments that are queued but not yet uploaded, so a
  /// background refresh never makes an offline-recorded payment disappear.
  List<Payment> _mergePendingPayments(String stayId, List<Payment> server) {
    final pendingIds = _pendingSyncQueue
        .where((i) => i['table'] == 'payments' && i['action'] == 'insert')
        .map((i) => (i['data'] as Map?)?['id']?.toString())
        .whereType<String>()
        .toSet();
    if (pendingIds.isEmpty) return List<Payment>.from(server);
    final serverIds = server.map((p) => p.id).toSet();
    final local = (_cachedPayments[stayId] ?? const <Payment>[])
        .where((p) => pendingIds.contains(p.id) && !serverIds.contains(p.id));
    return [...local, ...server];
  }

  // --- Daily accounts calculation ---

  static String _dayKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Runs the daily accounts calculation on the FIRST app open of each calendar day
  /// (later opens the same day do nothing, so the owner sees one consistent set of
  /// figures all day). It uploads anything still waiting to sync, then reloads stays
  /// and the full payment ledger from the server, so every balance - which is derived
  /// from check-in date, room tariff rules and payments - is recalculated for today.
  ///
  /// Returns true when the calculation actually ran.
  Future<bool> runDailyCalculationIfNeeded() async {
    if (_useMock) return false;
    final ownerId = currentOwnerId;
    if (ownerId == null || ownerId.isEmpty) return false;

    final today = _dayKey(DateTime.now());
    final key = 'daily_calc_date_$ownerId';
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
      if (prefs.getString(key) == today) return false;
    } catch (_) {
      // can't read the marker: fall through and run once for this session
    }

    try {
      await _processPendingSyncQueue();
      await _backgroundSyncStays(ownerId, force: true);
      await prefs?.setString(key, today);
      return true;
    } catch (e) {
      // Offline etc.: don't mark the day as done, try again on the next open.
      debugPrint('Daily accounts calculation postponed: $e');
      return false;
    }
  }

  /// Date of the last completed daily calculation for the signed-in owner (or null).
  Future<DateTime?> lastDailyCalculationDate() async {
    try {
      final ownerId = currentOwnerId;
      if (ownerId == null) return null;
      final prefs = await SharedPreferences.getInstance();
      final v = prefs.getString('daily_calc_date_$ownerId');
      return v == null ? null : DateTime.tryParse(v);
    } catch (_) {
      return null;
    }
  }

  Future<List<Stay>> getStays({bool activeOnly = false}) async {
    if (_useMock) {
      var filtered = _mockStays.where((s) => s.ownerId == _currentOwnerId);
      if (activeOnly) {
        filtered = filtered.where((s) => s.status == 'active');
      }
      return filtered.toList();
    } else {
      final ownerId = currentOwnerId;
      if (ownerId == null || ownerId.isEmpty) {
        return [];
      }

      // Offline First: Return cached stays immediately
      final cachedStaysForOwner = _cachedStays.where((s) => s.ownerId == ownerId).map((stay) {
        if (stay.person == null) {
          final p = getCachedPersonById(stay.personId);
          if (p != null) {
            return Stay(
              id: stay.id,
              personId: stay.personId,
              roomId: stay.roomId,
              propertyId: stay.propertyId,
              ownerId: stay.ownerId,
              checkInDate: stay.checkInDate,
              checkOutDate: stay.checkOutDate,
              rentalTypeUsed: stay.rentalTypeUsed,
              agreedRate: stay.agreedRate,
              status: stay.status,
              createdAt: stay.createdAt,
              rentHistory: stay.rentHistory,
              person: p,
              room: stay.room,
            );
          }
        }
        return stay;
      }).toList();

      if (cachedStaysForOwner.isNotEmpty) {
        _backgroundSyncStays(ownerId);
        var filtered = cachedStaysForOwner;
        if (activeOnly) {
          filtered = filtered.where((s) => s.status == 'active').toList();
        }
        return List.from(filtered);
      }
      if (_isPhoneOnly) return [];

      try {
        var query = Supabase.instance.client
            .from('stays')
            .select('*, persons(*), rooms(*)')
            .eq('owner_id', ownerId);

        if (activeOnly) {
          query = query.eq('status', 'active');
        }

        final res = await query;
        final list = (res as List).map((json) {
          final s = Stay.fromJson(json);
          if (s.person != null) {
            final pIdx = _cachedPersons.indexWhere((p) => p.id == s.person!.id);
            if (pIdx == -1) {
              _cachedPersons.add(s.person!);
            } else {
              _cachedPersons[pIdx] = s.person!;
            }
          }
          return s;
        }).toList();

        await _syncAllPayments();

        // Changes still waiting to upload win over the server copy.
        final merged = _mergePending<Stay>(
            'stays', list, _cachedStays.where((s) => s.ownerId == ownerId), (s) => s.id);
        _cachedStays.removeWhere((s) => s.ownerId == ownerId);
        _cachedStays.addAll(merged);
        await _saveOfflineDataToDisk();
        return activeOnly ? merged.where((s) => s.status == 'active').toList() : merged;
      } catch (e) {
        debugPrint('Error fetching stays from Supabase (serving cache): $e');
        var filtered = cachedStaysForOwner;
        if (activeOnly) {
          filtered = filtered.where((s) => s.status == 'active').toList();
        }
        return filtered;
      }
    }
  }

  Future<void> _backgroundSyncStays(String ownerId, {bool force = false}) {
    if (_isPhoneOnly) return Future.value();
    if (!force &&
        _lastStaysSync != null &&
        DateTime.now().difference(_lastStaysSync!).inMinutes < 3) {
      return Future.value(); // Throttled to minimize Supabase reads
    }
    _lastStaysSync = DateTime.now();
    return Future(() async {
      try {
        final res = await Supabase.instance.client
            .from('stays')
            .select('*, persons(*), rooms(*)')
            .eq('owner_id', ownerId);
        final list = (res as List).map((json) {
          final s = Stay.fromJson(json);
          if (s.person != null) {
            final pIdx = _cachedPersons.indexWhere((p) => p.id == s.person!.id);
            if (pIdx == -1) {
              _cachedPersons.add(s.person!);
            } else {
              _cachedPersons[pIdx] = s.person!;
            }
          }
          return s;
        }).toList();

        await _syncAllPayments();

        // Changes still waiting to upload win over the server copy.
        final merged = _mergePending<Stay>(
            'stays', list, _cachedStays.where((s) => s.ownerId == ownerId), (s) => s.id);
        _cachedStays.removeWhere((s) => s.ownerId == ownerId);
        _cachedStays.addAll(merged);
        await _saveOfflineDataToDisk();
      } catch (e) {
        debugPrint('Notice in background stays sync: $e');
      }
    });
  }

  Future<Stay> addStay(Stay stay) async {
    final ownerId = currentOwnerId ?? _currentOwnerId ?? '';
    if (!_useMock && ownerId.isEmpty) {
      throw Exception(tr('Please sign in again to continue.'));
    }
    if (_useMock) {
      final id = 'stay-${DateTime.now().millisecondsSinceEpoch}';
      final guest = _mockPersons.firstWhere((p) => p.id == stay.personId);
      final room = _mockRooms.firstWhere((r) => r.id == stay.roomId);

      // Increment room occupancy
      final roomIdx = _mockRooms.indexWhere((r) => r.id == stay.roomId);
      if (roomIdx != -1) {
        final r = _mockRooms[roomIdx];
        _mockRooms[roomIdx] = Room(
          id: r.id,
          propertyId: r.propertyId,
          roomNumber: r.roomNumber,
          capacity: r.capacity,
          currentOccupancy: r.currentOccupancy + 1,
          rentalType: r.rentalType,
          dailyRate: r.dailyRate,
          monthlyRate: r.monthlyRate,
          hourlyRate: r.hourlyRate,
          minimumDays: r.minimumDays,
          minimumCharge: r.minimumCharge,
          status: r.currentOccupancy + 1 >= r.capacity ? RoomStatus.full : RoomStatus.available,
          photos: r.photos,
          createdAt: r.createdAt,
        );
      }

      final newStay = Stay(
        id: id,
        personId: stay.personId,
        roomId: stay.roomId,
        propertyId: stay.propertyId,
        ownerId: _currentOwnerId!,
        checkInDate: stay.checkInDate,
        rentalTypeUsed: stay.rentalTypeUsed,
        agreedRate: stay.agreedRate,
        status: 'active',
        createdAt: DateTime.now(),
        person: guest,
        room: room,
      );
      _mockStays.add(newStay);
      _recalculateMockBilling(id);
      await _saveMockDataToDisk();
      return newStay;
    } else {
      final stayId = stay.id.isNotEmpty ? stay.id : const Uuid().v4();

      // Find local person and room if available to populate stay
      Person? guest = stay.person;
      if (guest == null) {
        final personMatches = _cachedPersons.where((p) => p.id == stay.personId);
        if (personMatches.isNotEmpty) guest = personMatches.first;
      }

      Room? room = stay.room;
      if (room == null) {
        final propRooms = _cachedRooms[stay.propertyId];
        if (propRooms != null) {
          final roomMatches = propRooms.where((r) => r.id == stay.roomId);
          if (roomMatches.isNotEmpty) room = roomMatches.first;
        }
      }

      final undoRooms = _roomsUndo({stay.propertyId});
      // Optimistically increment room occupancy locally
      final propRooms = _cachedRooms[stay.propertyId];
      if (propRooms != null) {
        final rIdx = propRooms.indexWhere((r) => r.id == stay.roomId);
        if (rIdx != -1) {
          final r = propRooms[rIdx];
          final updatedRoom = Room(
            id: r.id,
            propertyId: r.propertyId,
            roomNumber: r.roomNumber,
            capacity: r.capacity,
            currentOccupancy: r.currentOccupancy + 1,
            rentalType: r.rentalType,
            dailyRate: r.dailyRate,
            monthlyRate: r.monthlyRate,
            hourlyRate: r.hourlyRate,
            minimumDays: r.minimumDays,
            minimumCharge: r.minimumCharge,
            status: r.currentOccupancy + 1 >= r.capacity ? RoomStatus.full : RoomStatus.available,
            photos: r.photos,
            createdAt: r.createdAt,
          );
          propRooms[rIdx] = updatedRoom;
          room = updatedRoom;
        }
      }

      final newStay = Stay(
        id: stayId,
        personId: stay.personId,
        roomId: stay.roomId,
        propertyId: stay.propertyId,
        ownerId: ownerId,
        checkInDate: stay.checkInDate,
        rentalTypeUsed: stay.rentalTypeUsed,
        agreedRate: stay.agreedRate,
        status: 'active',
        createdAt: stay.createdAt,
        rentHistory: stay.rentHistory,
        person: guest,
        room: room,
      );

      // Optimistically add to local cache & disk
      _cachedStays.removeWhere((s) => s.id == stayId);
      _cachedStays.add(newStay);
      await _saveOfflineDataToDisk();

      final payload = newStay.toDatabaseJson();
      payload['owner_id'] = ownerId;

      final serverStay = await _sendOrQueue<Stay>(
        table: 'stays',
        action: 'insert',
        data: payload,
        send: () async {
          final res = await Supabase.instance.client
              .from('stays')
              .insert(payload)
              .select('*, persons(*), rooms(*)')
              .single();
          return Stay.fromJson(res);
        },
        undo: () {
          _cachedStays.removeWhere((s) => s.id == stayId);
          undoRooms();
        },
      );
      if (serverStay == null) return newStay;
      final idx = _cachedStays.indexWhere((s) => s.id == stayId);
      if (idx != -1) _cachedStays[idx] = serverStay;
      await _saveOfflineDataToDisk();
      return serverStay;
    }
  }

  Future<void> checkOutStay(String stayId, DateTime checkOutDate) async {
    if (_useMock) {
      final idx = _mockStays.indexWhere((s) => s.id == stayId);
      if (idx != -1) {
        final stay = _mockStays[idx];
        if (stay.status == 'checked_out') return; // already settled: don't double-decrement

        // Decrement room occupancy
        final roomIdx = _mockRooms.indexWhere((r) => r.id == stay.roomId);
        if (roomIdx != -1) {
          final r = _mockRooms[roomIdx];
          _mockRooms[roomIdx] = Room(
            id: r.id,
            propertyId: r.propertyId,
            roomNumber: r.roomNumber,
            capacity: r.capacity,
            currentOccupancy: (r.currentOccupancy - 1).clamp(0, r.capacity),
            rentalType: r.rentalType,
            dailyRate: r.dailyRate,
            monthlyRate: r.monthlyRate,
            hourlyRate: r.hourlyRate,
            minimumDays: r.minimumDays,
            minimumCharge: r.minimumCharge,
            // Don't turn a room that is under maintenance back into "available".
            status: r.status == RoomStatus.maintenance
                ? r.status
                : (((r.currentOccupancy - 1).clamp(0, r.capacity)) >= r.capacity
                    ? RoomStatus.full
                    : RoomStatus.available),
            photos: r.photos,
            createdAt: r.createdAt,
          );
        }

        _mockStays[idx] = Stay(
          id: stay.id,
          personId: stay.personId,
          roomId: stay.roomId,
          propertyId: stay.propertyId,
          ownerId: stay.ownerId,
          checkInDate: stay.checkInDate,
          checkOutDate: checkOutDate,
          rentalTypeUsed: stay.rentalTypeUsed,
          agreedRate: stay.agreedRate,
          status: 'checked_out',
          createdAt: stay.createdAt,
          rentHistory: stay.rentHistory,
          person: stay.person,
          room: _mockRooms[roomIdx],
        );
        _recalculateMockBilling(stayId);
        await _saveMockDataToDisk();
      }
    } else {
      // 1. Optimistically update local stay in cache
      final idx = _cachedStays.indexWhere((s) => s.id == stayId);
      final previous = idx != -1 ? _cachedStays[idx] : null;
      final undoRooms = _roomsUndo({if (previous != null) previous.propertyId});
      if (idx != -1) {
        final stay = _cachedStays[idx];
        if (stay.status == 'checked_out') return; // already settled: don't double-decrement

        // Decrement room occupancy locally
        final propRooms = _cachedRooms[stay.propertyId];
        if (propRooms != null) {
          final rIdx = propRooms.indexWhere((r) => r.id == stay.roomId);
          if (rIdx != -1) {
            final r = propRooms[rIdx];
            propRooms[rIdx] = Room(
              id: r.id,
              propertyId: r.propertyId,
              roomNumber: r.roomNumber,
              capacity: r.capacity,
              currentOccupancy: (r.currentOccupancy - 1).clamp(0, r.capacity),
              rentalType: r.rentalType,
              dailyRate: r.dailyRate,
              monthlyRate: r.monthlyRate,
              hourlyRate: r.hourlyRate,
              minimumDays: r.minimumDays,
              minimumCharge: r.minimumCharge,
              // Don't turn a room that is under maintenance back into "available".
              status: r.status == RoomStatus.maintenance
                  ? r.status
                  : (((r.currentOccupancy - 1).clamp(0, r.capacity)) >= r.capacity
                      ? RoomStatus.full
                      : RoomStatus.available),
              photos: r.photos,
              createdAt: r.createdAt,
            );
          }
        }

        _cachedStays[idx] = Stay(
          id: stay.id,
          personId: stay.personId,
          roomId: stay.roomId,
          propertyId: stay.propertyId,
          ownerId: stay.ownerId,
          checkInDate: stay.checkInDate,
          checkOutDate: checkOutDate,
          rentalTypeUsed: stay.rentalTypeUsed,
          agreedRate: stay.agreedRate,
          status: 'checked_out',
          createdAt: stay.createdAt,
          rentHistory: stay.rentHistory,
          person: stay.person,
          room: stay.room,
        );
        await _saveOfflineDataToDisk();
      }

      // 2. Try Supabase update or queue
      final updateData = {
        'check_out_date': checkOutDate.toIso8601String(),
        'status': 'checked_out',
      };
      await _sendOrQueue<void>(
        table: 'stays',
        action: 'update',
        id: stayId,
        data: updateData,
        send: () => Supabase.instance.client.from('stays').update(updateData).eq('id', stayId),
        undo: () {
          _putBack(_cachedStays, previous, (s) => s.id == stayId);
          undoRooms();
        },
      );
    }
  }

  Future<void> updateStayRate(String stayId, double newRate, {RentalBillingType? billingType}) async {
    if (_useMock) {
      final idx = _mockStays.indexWhere((s) => s.id == stayId);
      if (idx != -1) {
        final stay = _mockStays[idx];
        _mockStays[idx] = Stay(
          id: stay.id,
          personId: stay.personId,
          roomId: stay.roomId,
          propertyId: stay.propertyId,
          ownerId: stay.ownerId,
          checkInDate: stay.checkInDate,
          checkOutDate: stay.checkOutDate,
          rentalTypeUsed: billingType ?? stay.rentalTypeUsed,
          agreedRate: newRate,
          status: stay.status,
          createdAt: stay.createdAt,
          rentHistory: stay.rentHistory,
          person: stay.person,
          room: stay.room,
        );
        _recalculateMockBilling(stayId);
        await _saveMockDataToDisk();
      }
    } else {
      final idx = _cachedStays.indexWhere((s) => s.id == stayId);
      final previous = idx != -1 ? _cachedStays[idx] : null;
      if (idx != -1) {
        final stay = _cachedStays[idx];
        _cachedStays[idx] = Stay(
          id: stay.id,
          personId: stay.personId,
          roomId: stay.roomId,
          propertyId: stay.propertyId,
          ownerId: stay.ownerId,
          checkInDate: stay.checkInDate,
          checkOutDate: stay.checkOutDate,
          rentalTypeUsed: billingType ?? stay.rentalTypeUsed,
          agreedRate: newRate,
          status: stay.status,
          createdAt: stay.createdAt,
          rentHistory: stay.rentHistory,
          person: stay.person,
          room: stay.room,
        );
        await _saveOfflineDataToDisk();
      }

      final updateData = <String, dynamic>{
        'agreed_rate': newRate,
        if (billingType != null) 'rental_type_used': billingType.toString().split('.').last,
      };
      await _sendOrQueue<void>(
        table: 'stays',
        action: 'update',
        id: stayId,
        data: updateData,
        send: () => Supabase.instance.client.from('stays').update(updateData).eq('id', stayId),
        undo: () => _putBack(_cachedStays, previous, (s) => s.id == stayId),
      );
    }
  }

  Future<void> updateStayCheckInDate(String stayId, DateTime newCheckInDate) async {
    if (_useMock) {
      final idx = _mockStays.indexWhere((s) => s.id == stayId);
      if (idx != -1) {
        final stay = _mockStays[idx];
        _mockStays[idx] = Stay(
          id: stay.id,
          personId: stay.personId,
          roomId: stay.roomId,
          propertyId: stay.propertyId,
          ownerId: stay.ownerId,
          checkInDate: newCheckInDate,
          checkOutDate: stay.checkOutDate,
          rentalTypeUsed: stay.rentalTypeUsed,
          agreedRate: stay.agreedRate,
          status: stay.status,
          createdAt: stay.createdAt,
          rentHistory: stay.rentHistory,
          person: stay.person,
          room: stay.room,
        );
        _recalculateMockBilling(stayId);
        await _saveMockDataToDisk();
      }
    } else {
      final idx = _cachedStays.indexWhere((s) => s.id == stayId);
      final previous = idx != -1 ? _cachedStays[idx] : null;
      if (idx != -1) {
        final stay = _cachedStays[idx];
        _cachedStays[idx] = Stay(
          id: stay.id,
          personId: stay.personId,
          roomId: stay.roomId,
          propertyId: stay.propertyId,
          ownerId: stay.ownerId,
          checkInDate: newCheckInDate,
          checkOutDate: stay.checkOutDate,
          rentalTypeUsed: stay.rentalTypeUsed,
          agreedRate: stay.agreedRate,
          status: stay.status,
          createdAt: stay.createdAt,
          rentHistory: stay.rentHistory,
          person: stay.person,
          room: stay.room,
        );
        await _saveOfflineDataToDisk();
      }

      final updateData = <String, dynamic>{
        'check_in_date': newCheckInDate.toIso8601String(),
      };
      await _sendOrQueue<void>(
        table: 'stays',
        action: 'update',
        id: stayId,
        data: updateData,
        send: () => Supabase.instance.client.from('stays').update(updateData).eq('id', stayId),
        undo: () => _putBack(_cachedStays, previous, (s) => s.id == stayId),
      );
    }
  }

  Future<void> transferStayRoom({
    required String stayId,
    required String targetPropertyId,
    required String targetRoomId,
    required double newRate,
    RentalBillingType? newBillingType,
    DateTime? transferDate,
    String? remarks,
  }) async {
    if (_useMock) {
      final idx = _mockStays.indexWhere((s) => s.id == stayId);
      if (idx == -1) return;
      final stay = _mockStays[idx];
      final oldRoomId = stay.roomId;

      // 1. Decrement old room occupancy
      final oldRoomIdx = _mockRooms.indexWhere((r) => r.id == oldRoomId);
      if (oldRoomIdx != -1) {
        final r = _mockRooms[oldRoomIdx];
        final newOcc = (r.currentOccupancy - 1).clamp(0, r.capacity);
        _mockRooms[oldRoomIdx] = Room(
          id: r.id,
          propertyId: r.propertyId,
          roomNumber: r.roomNumber,
          capacity: r.capacity,
          currentOccupancy: newOcc,
          rentalType: r.rentalType,
          dailyRate: r.dailyRate,
          monthlyRate: r.monthlyRate,
          hourlyRate: r.hourlyRate,
          minimumDays: r.minimumDays,
          minimumCharge: r.minimumCharge,
          status: RoomStatus.available,
          photos: r.photos,
          createdAt: r.createdAt,
        );
      }

      // 2. Increment new room occupancy
      final newRoomIdx = _mockRooms.indexWhere((r) => r.id == targetRoomId);
      Room? targetRoom;
      if (newRoomIdx != -1) {
        final r = _mockRooms[newRoomIdx];
        final newOcc = (r.currentOccupancy + 1).clamp(0, r.capacity);
        targetRoom = Room(
          id: r.id,
          propertyId: r.propertyId,
          roomNumber: r.roomNumber,
          capacity: r.capacity,
          currentOccupancy: newOcc,
          rentalType: r.rentalType,
          dailyRate: r.dailyRate,
          monthlyRate: r.monthlyRate,
          hourlyRate: r.hourlyRate,
          minimumDays: r.minimumDays,
          minimumCharge: r.minimumCharge,
          status: newOcc >= r.capacity ? RoomStatus.full : RoomStatus.available,
          photos: r.photos,
          createdAt: r.createdAt,
        );
        _mockRooms[newRoomIdx] = targetRoom;
      }
      final oldRoom = oldRoomIdx != -1 ? _mockRooms[oldRoomIdx] : stay.room;

      // 3. Update Stay
      _mockStays[idx] = Stay(
        id: stay.id,
        personId: stay.personId,
        roomId: targetRoomId,
        propertyId: targetPropertyId,
        ownerId: stay.ownerId,
        checkInDate: stay.checkInDate,
        checkOutDate: stay.checkOutDate,
        rentalTypeUsed: newBillingType ?? stay.rentalTypeUsed,
        agreedRate: newRate,
        status: stay.status,
        createdAt: stay.createdAt,
        rentHistory: _rentHistoryAfterTransfer(stay, oldRoom, transferDate),
        person: stay.person,
        room: targetRoom ?? stay.room,
      );

      _recalculateMockBilling(stayId);
      await _saveMockDataToDisk();
    } else {
      final idx = _cachedStays.indexWhere((s) => s.id == stayId);
      final previous = idx != -1 ? _cachedStays[idx] : null;
      if (idx == -1) return;
      final stay = _cachedStays[idx];
      final oldRoomId = stay.roomId;
      final oldPropertyId = stay.propertyId;
      final undoRooms = _roomsUndo({oldPropertyId, targetPropertyId});
      final rentHistory = _rentHistoryAfterTransfer(
          stay, getCachedRoomById(oldRoomId, oldPropertyId) ?? stay.room, transferDate);

      // 1. Decrement old room occupancy locally
      final oldPropRooms = _cachedRooms[oldPropertyId];
      if (oldPropRooms != null) {
        final rIdx = oldPropRooms.indexWhere((r) => r.id == oldRoomId);
        if (rIdx != -1) {
          final r = oldPropRooms[rIdx];
          final newOcc = (r.currentOccupancy - 1).clamp(0, r.capacity);
          oldPropRooms[rIdx] = Room(
            id: r.id,
            propertyId: r.propertyId,
            roomNumber: r.roomNumber,
            capacity: r.capacity,
            currentOccupancy: newOcc,
            rentalType: r.rentalType,
            dailyRate: r.dailyRate,
            monthlyRate: r.monthlyRate,
            hourlyRate: r.hourlyRate,
            minimumDays: r.minimumDays,
            minimumCharge: r.minimumCharge,
            status: RoomStatus.available,
            photos: r.photos,
            createdAt: r.createdAt,
          );
        }
      }

      // 2. Increment new room occupancy locally
      Room? targetRoom;
      final targetPropRooms = _cachedRooms[targetPropertyId];
      if (targetPropRooms != null) {
        final rIdx = targetPropRooms.indexWhere((r) => r.id == targetRoomId);
        if (rIdx != -1) {
          final r = targetPropRooms[rIdx];
          final newOcc = (r.currentOccupancy + 1).clamp(0, r.capacity);
          targetRoom = Room(
            id: r.id,
            propertyId: r.propertyId,
            roomNumber: r.roomNumber,
            capacity: r.capacity,
            currentOccupancy: newOcc,
            rentalType: r.rentalType,
            dailyRate: r.dailyRate,
            monthlyRate: r.monthlyRate,
            hourlyRate: r.hourlyRate,
            minimumDays: r.minimumDays,
            minimumCharge: r.minimumCharge,
            status: newOcc >= r.capacity ? RoomStatus.full : RoomStatus.available,
            photos: r.photos,
            createdAt: r.createdAt,
          );
          targetPropRooms[rIdx] = targetRoom;
        }
      }

      // 3. Update Stay locally
      final updatedStay = Stay(
        id: stay.id,
        personId: stay.personId,
        roomId: targetRoomId,
        propertyId: targetPropertyId,
        ownerId: stay.ownerId,
        checkInDate: stay.checkInDate,
        checkOutDate: stay.checkOutDate,
        rentalTypeUsed: newBillingType ?? stay.rentalTypeUsed,
        agreedRate: newRate,
        status: stay.status,
        createdAt: stay.createdAt,
        rentHistory: rentHistory,
        person: stay.person,
        room: targetRoom ?? stay.room,
      );
      _cachedStays[idx] = updatedStay;
      await _saveOfflineDataToDisk();

      // 4. Update Supabase stays
      final stayUpdates = <String, dynamic>{
        'room_id': targetRoomId,
        'property_id': targetPropertyId,
        'agreed_rate': newRate,
        if (newBillingType != null) 'rental_type_used': newBillingType.toString().split('.').last,
        'rent_history': rentHistory.map((p) => p.toJson()).toList(),
      };

      await _sendOrQueue<void>(
        table: 'stays',
        action: 'update',
        id: stayId,
        data: stayUpdates,
        send: () => Supabase.instance.client.from('stays').update(stayUpdates).eq('id', stayId),
        undo: () {
          _putBack(_cachedStays, previous, (s) => s.id == stayId);
          undoRooms();
        },
      );

      // 5. Update Supabase rooms occupancy & reconcile
      reconcileRoomsWithActiveStays(_cachedRooms[oldPropertyId] ?? [], propertyId: oldPropertyId);
      if (targetPropertyId != oldPropertyId) {
        reconcileRoomsWithActiveStays(_cachedRooms[targetPropertyId] ?? [], propertyId: targetPropertyId);
      }
    }
  }

  // --- Payments API ---

  Future<List<Payment>> getPayments(String stayId) async {
    if (_useMock || stayId.startsWith('person-')) {
      return _mockPayments.where((p) => p.stayId == stayId).toList();
    } else {
      final cached = _cachedPayments[stayId];
      if (cached != null && cached.isNotEmpty) {
        _backgroundSyncPayments(stayId);
        return List.from(cached);
      }
      if (_isPhoneOnly) return [];

      try {
        final res = await Supabase.instance.client
            .from('payments')
            .select()
            .eq('stay_id', stayId)
            .order('paid_at', ascending: false);
        final list = _mergePendingPayments(
            stayId, (res as List).map((json) => Payment.fromJson(json)).toList());
        _cachedPayments[stayId] = list;
        await _saveOfflineDataToDisk();
        return list;
      } catch (e) {
        debugPrint('Error fetching payments from Supabase (serving cache): $e');
        return cached ?? [];
      }
    }
  }

  void _backgroundSyncPayments(String stayId) {
    if (_isPhoneOnly) return;
    final lastSync = _lastPaymentsSync[stayId];
    if (lastSync != null && DateTime.now().difference(lastSync).inMinutes < 3) {
      return;
    }
    _lastPaymentsSync[stayId] = DateTime.now();
    Future.microtask(() async {
      try {
        final res = await Supabase.instance.client
            .from('payments')
            .select()
            .eq('stay_id', stayId)
            .order('paid_at', ascending: false);
        final list = _mergePendingPayments(
            stayId, (res as List).map((json) => Payment.fromJson(json)).toList());
        _cachedPayments[stayId] = list;
        await _saveOfflineDataToDisk();
      } catch (e) {
        debugPrint('Notice in background payments sync: $e');
      }
    });
  }

  Future<Payment> addPayment(Payment payment) async {
    final ownerId = currentOwnerId ?? _currentOwnerId ?? '';
    if (!_useMock && ownerId.isEmpty) {
      throw Exception(tr('Please sign in again to continue.'));
    }
    if (payment.amount <= 0) {
      throw Exception(tr('Payment amount must be greater than zero.'));
    }
    if (_useMock) {
      final id = 'pay-${DateTime.now().millisecondsSinceEpoch}';
      final newPayment = Payment(
        id: id,
        stayId: payment.stayId,
        personId: payment.personId,
        ownerId: _currentOwnerId!,
        paymentType: payment.paymentType,
        amount: payment.amount,
        paymentMode: payment.paymentMode,
        paidAt: payment.paidAt,
        notes: payment.notes,
        recordedBy: _currentOwnerId!,
        createdAt: DateTime.now(),
      );
      _mockPayments.add(newPayment);
      _recalculateMockBilling(payment.stayId);
      await _saveMockDataToDisk();
      return newPayment;
    } else {
      final payId = payment.id.isNotEmpty ? payment.id : const Uuid().v4();
      final newPayment = Payment(
        id: payId,
        stayId: payment.stayId,
        personId: payment.personId,
        ownerId: ownerId,
        paymentType: payment.paymentType,
        amount: payment.amount,
        paymentMode: payment.paymentMode,
        paidAt: payment.paidAt,
        notes: payment.notes,
        recordedBy: ownerId,
        createdAt: payment.createdAt,
      );

      // Optimistically add to local cache & disk
      _cachedPayments.putIfAbsent(payment.stayId, () => []);
      _cachedPayments[payment.stayId]!.removeWhere((p) => p.id == payId);
      _cachedPayments[payment.stayId]!.insert(0, newPayment);
      await _saveOfflineDataToDisk();

      final payload = newPayment.toJson();
      payload['id'] = payId;
      payload['owner_id'] = ownerId;
      payload['recorded_by'] = ownerId;

      final serverPayment = await _sendOrQueue<Payment>(
        table: 'payments',
        action: 'insert',
        data: payload,
        send: () async {
          final res =
              await Supabase.instance.client.from('payments').insert(payload).select().single();
          return Payment.fromJson(res);
        },
        undo: () => _cachedPayments[payment.stayId]?.removeWhere((p) => p.id == payId),
      );
      if (serverPayment == null) return newPayment;
      final list = _cachedPayments[payment.stayId];
      final idx = list?.indexWhere((p) => p.id == payId) ?? -1;
      if (idx != -1) list![idx] = serverPayment;
      await _saveOfflineDataToDisk();
      return serverPayment;
    }
  }

  // --- Billing Summary API ---

  Future<BillingSummary?> getBillingSummary(String stayId) async {
    if (_useMock || stayId.startsWith('person-')) {
      final matches = _mockBillingSummaries.where((s) => s.stayId == stayId);
      if (matches.isNotEmpty) return matches.first;
      return _calculateLocalBillingSummary(stayId);
    } else {
      // Single source of truth: the on-device calculation (billing rules live in
      // calculateMonthlyRentDue & friends). The database has no billing function /
      // table, and a second server-side formula would silently disagree with this one.
      return _calculateLocalBillingSummary(stayId);
    }
  }

  BillingSummary getLocalBillingSummary(String stayId) => _calculateLocalBillingSummary(stayId);

  BillingSummary _calculateLocalBillingSummary(String stayId) {
    final stays = _useMock ? _mockStays : _cachedStays;
    final payments = _useMock
        ? _mockPayments.where((p) => p.stayId == stayId).toList()
        : (_cachedPayments[stayId] ?? []);

    Stay? stay;
    for (var s in stays) {
      if (s.id == stayId) {
        stay = s;
        break;
      }
    }

    if (stay == null) {
      return BillingSummary(
        stayId: stayId,
        totalAmountDue: 0.0,
        totalPaid: 0.0,
        pendingAmount: 0.0,
        lastCalculatedAt: DateTime.now(),
      );
    }

    final due = rentDueForStay(stay, room: stay.room ?? getCachedRoomById(stay.roomId, stay.propertyId));

    double paid = 0.0;
    for (var p in payments) {
      if (p.paymentType == PaymentCategory.refund) {
        paid -= p.amount;
      } else {
        paid += p.amount;
      }
    }

    return BillingSummary(
      stayId: stayId,
      totalAmountDue: double.parse(due.toStringAsFixed(2)),
      totalPaid: double.parse(paid.toStringAsFixed(2)),
      pendingAmount: double.parse((due - paid).toStringAsFixed(2)),
      lastCalculatedAt: DateTime.now(),
    );
  }

  // --- Storage API ---

  Future<String> uploadImage(String bucketName, File imageFile) async {
    try {
      // 1. Optimize image resolution & compress to lightweight JPEG before storing or uploading
      final optimizedFile = await AppImageOptimizer.optimizeForBucket(bucketName, imageFile);

      final appDir = await getApplicationDocumentsDirectory();
      const ext = 'jpg';
      final fileName = '${DateTime.now().millisecondsSinceEpoch}_${const Uuid().v4().substring(0, 8)}.$ext';
      final localDir = Directory('${appDir.path}/offline_photos/$bucketName');
      if (!await localDir.exists()) await localDir.create(recursive: true);
      final localFile = await optimizedFile.copy('${localDir.path}/$fileName');

      if (_useMock || !isOnlineStorageAllowed) {
        return localFile.path;
      }

      try {
        return await _uploadPhoto(bucketName, localFile);
      } on StorageException catch (se) {
        // (Buckets are provisioned by migrations; the client must never create
        // buckets - least of all public ones.)
        debugPrint('Supabase StorageException on $bucketName: ${se.message} (${se.statusCode})');
        // Fallback gracefully to permanent local file so check-in never fails
        return localFile.path;
      } catch (e) {
        debugPrint('Storage upload failed ($e): falling back to local file ${localFile.path}');
        return localFile.path;
      }
    } catch (e) {
      debugPrint('Local photo copy failed ($e): returning original file ${imageFile.path}');
      return imageFile.path;
    }
  }

  Future<void> sendContactMessage({
    required String name,
    required String contact,
    required String subject,
    required String message,
  }) async {
    if (_useMock) {
      await Future.delayed(const Duration(milliseconds: 600));
      return;
    }
    final ownerId = currentOwnerId;
    await Supabase.instance.client.from('contact_messages').insert({
      if (ownerId != null && ownerId.isNotEmpty) 'owner_id': ownerId,
      'name': name,
      'contact': contact,
      'subject': subject,
      'message': message,
    });
  }
}

class ReportsLog {
  final String id;
  final String personId;
  final String reportedByOwnerId;
  final ReportCategory reportType;
  final String description;
  final DateTime createdAt;

  ReportsLog({
    required this.id,
    required this.personId,
    required this.reportedByOwnerId,
    required this.reportType,
    required this.description,
    required this.createdAt,
  });
}
