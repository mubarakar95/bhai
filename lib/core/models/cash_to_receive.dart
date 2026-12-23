import 'models.dart';

/// One guest who still owes money, as listed on the "Cash to Receive" PDF.
class CashToReceiveEntry {
  final String guestName;
  final String mobileNo;
  final String propertyName;
  final String roomNumber;
  final DateTime checkInDate;
  final DateTime? checkOutDate;
  final bool isCheckedOut;
  final double totalDue;
  final double totalPaid;
  final double pending;

  const CashToReceiveEntry({
    required this.guestName,
    required this.mobileNo,
    required this.propertyName,
    required this.roomNumber,
    required this.checkInDate,
    this.checkOutDate,
    required this.isCheckedOut,
    required this.totalDue,
    required this.totalPaid,
    required this.pending,
  });
}

/// Every stay with a positive pending balance: guests staying now, plus guests who
/// checked out without settling. Cancelled stays are left out. Sorted by property,
/// room, then guest name, so a collector can work through it in walking order.
List<CashToReceiveEntry> buildCashToReceiveEntries({
  required List<Stay> stays,
  required BillingSummary Function(String stayId) billingFor,
  required Person? Function(Stay stay) personFor,
  required Room? Function(Stay stay) roomFor,
  required Property? Function(Stay stay) propertyFor,
}) {
  final entries = <CashToReceiveEntry>[];
  for (final stay in stays) {
    if (stay.status == 'cancelled') continue;
    final billing = billingFor(stay.id);
    if (billing.pendingAmount <= 0) continue;
    final person = personFor(stay);
    entries.add(CashToReceiveEntry(
      guestName: person?.name ?? 'Unknown Guest',
      mobileNo: person?.mobileNo ?? '',
      propertyName: propertyFor(stay)?.name ?? '',
      roomNumber: roomFor(stay)?.roomNumber ?? '',
      checkInDate: stay.checkInDate,
      checkOutDate: stay.checkOutDate,
      isCheckedOut: stay.status != 'active',
      totalDue: billing.totalAmountDue,
      totalPaid: billing.totalPaid,
      pending: billing.pendingAmount,
    ));
  }
  entries.sort((a, b) {
    var c = a.propertyName.toLowerCase().compareTo(b.propertyName.toLowerCase());
    if (c == 0) c = _compareRooms(a.roomNumber, b.roomNumber);
    if (c == 0) c = a.guestName.toLowerCase().compareTo(b.guestName.toLowerCase());
    return c;
  });
  return entries;
}

/// Room 2 before room 10 when both are plain numbers; alphabetical otherwise.
int _compareRooms(String a, String b) {
  final na = int.tryParse(a);
  final nb = int.tryParse(b);
  if (na != null && nb != null) return na.compareTo(nb);
  if (na != null) return -1;
  if (nb != null) return 1;
  return a.compareTo(b);
}
