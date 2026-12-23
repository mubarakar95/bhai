import 'package:flutter_test/flutter_test.dart';
import 'package:room_rental/core/models/models.dart';
import 'package:room_rental/web/data/web_api.dart';
import 'package:room_rental/web/data/web_store.dart';

import 'fake_web_api.dart';

Future<WebStore> openStore(FakeWebApi api) async {
  final store = WebStore(api);
  addTearDown(store.dispose);
  for (var i = 0; i < 50 && {WebPhase.starting, WebPhase.loading}.contains(store.phase); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
  return store;
}

Person newGuest({String id = '', String owner = ''}) => Person(
      id: id, name: 'New Person', mobileNo: '9812345678', aadhaarNo: '111122223333', fatherName: 'F',
      policeStationCircle: 'PS', personPhoto: 'x', address: 'A', city: 'C', state: 'Kerala', pincode: '1',
      dob: DateTime(1990), isBlacklisted: false, createdByOwnerId: owner, createdAt: DateTime.now(),
    );

void main() {
  group('who may open the web app', () {
    Owner owner(String plan, DateTime? expires) => Owner(
        id: 'o', fullName: '', mobileNo: '', email: '', subscriptionPlan: plan, planExpiresAt: expires, createdAt: DateTime(2026));
    final now = DateTime(2026, 12, 23);

    test('only a paid plan with an end date in the future', () {
      expect(hasWebAccess(owner('plan_699', DateTime(2027)), now: now), isTrue);
      expect(hasWebAccess(owner('plan_1899', DateTime(2027)), now: now), isTrue);
      expect(hasWebAccess(owner('plan_699', DateTime(2026, 12, 22)), now: now), isFalse);
      expect(hasWebAccess(owner('plan_699', null), now: now), isFalse);
      expect(hasWebAccess(owner('free', DateTime(2027)), now: now), isFalse);
      expect(hasWebAccess(null, now: now), isFalse);
    });

    test('a free account is not opened and its records are not read', () async {
      final store = await openStore(FakeWebApi(plan: 'free'));
      expect(store.phase, WebPhase.needsPremium);
      expect(store.stays, isEmpty);
    });

    test('a plan that ends while the page is open closes it', () async {
      final api = FakeWebApi();
      final store = await openStore(api);
      expect(store.phase, WebPhase.ready);
      api.owner['subscription_plan'] = 'free';
      await store.reload();
      expect(store.phase, WebPhase.needsPremium);
    });

    test('signing out forgets the records', () async {
      final store = await openStore(FakeWebApi());
      await store.signOut();
      expect(store.phase, WebPhase.signedOut);
      expect(store.stays, isEmpty);
      expect(store.owner, isNull);
    });

    test('no internet shows the retry page, and retrying works', () async {
      final api = FakeWebApi()..offline = true;
      final store = await openStore(api);
      expect(store.phase, WebPhase.failed);
      api.offline = false;
      await store.open();
      expect(store.phase, WebPhase.ready);
    });
  });

  test('rent uses the same rules as the phone app', () async {
    final store = await openStore(FakeWebApi());
    // 75 days: two months, plus the short-stay charge for the 15 extra days.
    expect(store.billing(store.stay('s0')!).totalAmountDue, 11250);
    expect(store.billing(store.stay('s0')!).pendingAmount, 6750);
    // 10 days: only the short-stay charge; the deposit is more than that.
    expect(store.billing(store.stay('s3')!).pendingAmount, -1500);
  });

  group('check-in', () {
    Future<bool> checkIn(WebStore store, Person p, String room, {double paid = 0}) => store.checkIn(
        person: p, room: store.room(room)!, checkInDate: DateTime.now(), billingType: RentalBillingType.monthly,
        rate: 5000, firstPayment: (type: PaymentCategory.advance, amount: paid, mode: 'cash', notes: ''));

    test('saves the guest, stay, payment and room count', () async {
      final api = FakeWebApi();
      final store = await openStore(api);
      expect(await checkIn(store, newGuest(), 'r2', paid: 500), isTrue);
      final stay = store.stays.firstWhere((s) => s.person?.name == 'New Person');
      expect(stay.status, 'active');
      expect(store.paymentsOf(stay.id).single.amount, 500);
      expect(api.row('rooms', 'r2')!['current_occupancy'], 2);
      expect(api.row('rooms', 'r2')!['status'], 'full');
      expect(api.row('persons', stay.personId)!['created_by_owner_id'], FakeWebApi.me);
    });

    test('refuses a full room, also when it filled up on a phone just now', () async {
      final api = FakeWebApi();
      final store = await openStore(api);
      await expectLater(checkIn(store, newGuest(), 'r3'), throwsA(isA<RoomFullException>()));
      api.tables['stays']!.add({...api.row('stays', 's2')!, 'id': 'phone', 'person_id': 'g5'});
      await expectLater(checkIn(store, newGuest(), 'r2'), throwsA(isA<RoomFullException>()));
      expect(api.tables['persons']!.where((p) => p['name'] == 'New Person'), isEmpty);
    });

    test('never overwrites a guest registered by another owner', () async {
      final api = FakeWebApi();
      final store = await openStore(api);
      await checkIn(store, newGuest(id: 'x1', owner: 'other-owner'), 'r1');
      expect(api.row('persons', 'x1')!['name'], 'Deepak Test');
      expect(store.stays.any((s) => s.personId == 'x1'), isTrue);
    });

    test('says so when only the payment failed', () async {
      final api = FakeWebApi()..refuse.add('payments');
      final store = await openStore(api);
      expect(await checkIn(store, newGuest(), 'r1', paid: 500), isFalse);
      expect(store.stays.any((s) => s.person?.name == 'New Person'), isTrue);
    });
  });

  group('check-out', () {
    test('records the money and leaves nothing owed', () async {
      final api = FakeWebApi();
      final store = await openStore(api);
      expect(await store.checkOut(store.stay('s0')!, at: DateTime.now(), settleMode: 'upi'), isTrue);
      final stay = store.stay('s0')!;
      expect(stay.status, 'checked_out');
      expect(store.billing(stay).pendingAmount, 0);
      expect(store.paymentsOf('s0').first.amount, 6750);
      expect(api.row('rooms', 'r1')!['current_occupancy'], 1);
    });

    test('returns extra money as a refund', () async {
      final store = await openStore(FakeWebApi());
      await store.checkOut(store.stay('s3')!, at: DateTime.now(), settleMode: 'cash');
      expect(store.paymentsOf('s3').first.paymentType, PaymentCategory.refund);
      expect(store.billing(store.stay('s3')!).pendingAmount, 0);
    });

    test('does not take the money twice if a phone checked the guest out first', () async {
      final api = FakeWebApi();
      final store = await openStore(api);
      final old = store.stay('s0')!;
      api.row('stays', 's0')!['status'] = 'checked_out';
      await expectLater(store.checkOut(old, at: DateTime.now(), settleMode: 'cash'), throwsA(isA<RecordChangedException>()));
      expect(store.paymentsOf('s0'), hasLength(1));
      expect(store.stay('s0')!.status, 'checked_out');
    });
  });

  test('moving rooms keeps the old rent for the days already stayed', () async {
    final store = await openStore(FakeWebApi());
    final before = store.billing(store.stay('s0')!).totalAmountDue;
    await store.moveRoom(store.stay('s0')!,
        to: store.room('r4')!, rate: 3500, billingType: RentalBillingType.monthly, date: DateTime.now());
    final moved = store.stay('s0')!;
    expect(moved.roomId, 'r4');
    expect(moved.propertyId, 'p2');
    expect(moved.rentHistory.single.rate, 4500);
    expect(store.billing(moved).totalAmountDue, before);
  });

  test('a room or property with guests in it is not deleted', () async {
    final api = FakeWebApi();
    final store = await openStore(api);
    await expectLater(store.deleteRoom('r1'), throwsA(isA<RoomOccupiedException>()));
    await expectLater(store.deleteProperty('p2'), throwsA(isA<RoomOccupiedException>()));
    expect(api.row('rooms', 'r1'), isNotNull);
    expect(api.row('properties', 'p2'), isNotNull);
  });

  test("only this owner's reported guests are listed", () async {
    final api = FakeWebApi();
    final store = await openStore(api);
    expect(store.blacklist, isEmpty);
    await store.blacklistGuest('g0', 'Damage', ReportCategory.blacklist);
    expect(store.blacklist.map((p) => p.id), ['g0']);
    expect(api.row('persons', 'x1')!['is_blacklisted'], isTrue);
  });

  test('blacklist and plan fields are never sent when editing a guest', () async {
    final api = FakeWebApi();
    final store = await openStore(api);
    await store.updateGuest(store.stay('s0')!.person!);
    await store.blacklistGuest('g0', 'Damage', ReportCategory.blacklist);
    final stale = newGuest(id: 'g0', owner: FakeWebApi.me);
    await store.updateGuest(stale);
    expect(api.row('persons', 'g0')!['is_blacklisted'], isTrue);
    expect(api.row('persons', 'g0')!['name'], 'New Person');
  });
}
