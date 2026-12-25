import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/constants/app_style.dart';
import '../../../core/constants/colors.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/models/models.dart';
import '../../../core/models/cash_to_receive.dart';
import '../../../core/models/subscription_plan.dart';
import '../../../core/services/pdf_service.dart';
import '../../guests/presentation/guests_screen.dart';
import '../../guests/presentation/add_guest_flow.dart';
import '../../properties/presentation/add_edit_property_screen.dart';
import '../../reports/presentation/generate_reports_screen.dart';
import '../../reports/presentation/pdf_report_viewer_screen.dart';
import '../../../core/utils/image_helper.dart';
import '../../../core/widgets/replica_header_scaffold.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/widgets/fit_text.dart';
import 'youth_home.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({Key? key}) : super(key: key);

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  @override
  Widget build(BuildContext context) {
    final propertiesState = ref.watch(propertiesProvider);
    final staysState = ref.watch(staysProvider);
    final firstName = (ref.watch(authProvider).value?.fullName ?? '').trim().split(' ').first;

    return ReplicaHeaderScaffold(
      title: firstName.isEmpty ? tr('Home') : tr('Hello, {0}', [firstName]),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.read(propertiesProvider.notifier).loadProperties();
          await ref.read(staysProvider.notifier).loadStays();
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Consolidated Glass Stat Cards & Circular Occupancy Ring
                propertiesState.when(
                  data: (properties) => staysState.when(
                    data: (stays) {
                      final totalProperties = properties.length;
                      final activeStays = stays.where((s) => s.status == 'active').toList();
                      final totalGuests = activeStays.length;

                      double totalToReceive = 0;
                      double totalToGive = 0;
                      final List<Map<String, dynamic>> toReceiveItems = [];
                      final List<Map<String, dynamic>> toGiveItems = [];

                      for (var stay in activeStays) {
                        final billing = dbService.getLocalBillingSummary(stay.id);
                        final pending = billing.pendingAmount;
                        if (pending > 0) {
                          totalToReceive += pending;
                          toReceiveItems.add({'stay': stay, 'amount': pending});
                        } else if (pending < 0) {
                          totalToGive += pending.abs();
                          toGiveItems.add({'stay': stay, 'amount': pending.abs()});
                        }
                      }

                      // Calculate occupancy percentage from local cached rooms instantly
                      int totalCapacity = 0;
                      int currentOccupancy = 0;
                      for (var p in properties) {
                        final rooms = dbService.getCachedRooms(p.id);
                        for (var r in rooms) {
                          totalCapacity += r.capacity;
                          currentOccupancy += r.currentOccupancy;
                        }
                      }

                      if (isYouthStyle) {
                        return _buildYouthHome(
                          stays: stays,
                          toReceive: totalToReceive,
                          toReceiveItems: toReceiveItems,
                          toReturn: totalToGive,
                          toReturnItems: toGiveItems,
                          guests: totalGuests,
                          properties: totalProperties,
                          occupiedBeds: currentOccupancy,
                          totalBeds: totalCapacity,
                        );
                      }

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildMoneyCard(
                            label: tr('Guests have to pay you'),
                            amount: totalToReceive,
                            detail: toReceiveItems.isEmpty
                                ? tr('Nobody has to pay now')
                                : tr('{0}. Tap to see who', [_guestCount(toReceiveItems.length)]),
                            icon: Icons.south_west_rounded,
                            color: AppColors.verifiedGreen,
                            onTap: () => _showBalanceGuestSheet(
                              context,
                              tr('Guests have to pay you'),
                              toReceiveItems,
                              isReceive: true,
                              pdfEntries: _cashToReceiveEntries(stays),
                            ),
                          ),
                          const SizedBox(height: 12),
                          _buildMoneyCard(
                            label: tr('You have to return'),
                            amount: totalToGive,
                            detail: toGiveItems.isEmpty
                                ? tr('Nothing to return now')
                                : tr('{0}. Tap to see who', [_guestCount(toGiveItems.length)]),
                            icon: Icons.north_east_rounded,
                            color: AppColors.alertRed,
                            onTap: () => _showBalanceGuestSheet(
                              context,
                              tr('You have to return'),
                              toGiveItems,
                              isReceive: false,
                            ),
                          ),
                          const SizedBox(height: 20),
                          _buildActionButton(
                            label: tr('Add new guest'),
                            icon: Icons.person_add_rounded,
                            isPrimary: true,
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(builder: (context) => const AddGuestFlow()),
                            ),
                          ),
                          const SizedBox(height: 12),
                          _buildActionButton(
                            label: tr('Make a report'),
                            icon: Icons.picture_as_pdf_rounded,
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(builder: (context) => const GenerateReportsScreen()),
                            ),
                          ),
                          const SizedBox(height: 24),
                          _buildBedsCard(currentOccupancy, totalCapacity),
                          const SizedBox(height: 12),
                          IntrinsicHeight(
                            child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: _buildCountCard(
                                  label: tr('Guests now'),
                                  count: totalGuests,
                                  icon: Icons.people_alt_rounded,
                                  tabIndex: 1,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _buildCountCard(
                                  label: tr('Properties'),
                                  count: totalProperties,
                                  icon: Icons.business_rounded,
                                  tabIndex: 2,
                                ),
                              ),
                            ],
                          )),
                          const SizedBox(height: 12),
                          _buildThisMonthCard(stays),
                          const SizedBox(height: 24),
                        ],
                      );
                    },
                    loading: () => const Center(child: CircularProgressIndicator()),
                    error: (e, s) => Text(tr('Error loading stats: {0}', [e])),
                  ),
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (e, s) => Text(tr('Error loading stats: {0}', [e])),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _guestCount(int n) => n == 1 ? tr('1 guest') : tr('{0} guests', [n]);

  Widget _buildYouthHome({
    required List<Stay> stays,
    required double toReceive,
    required List<Map<String, dynamic>> toReceiveItems,
    required double toReturn,
    required List<Map<String, dynamic>> toReturnItems,
    required int guests,
    required int properties,
    required int occupiedBeds,
    required int totalBeds,
  }) {
    void open(Widget screen) =>
        Navigator.push(context, MaterialPageRoute(builder: (context) => screen));
    void showTab(int index) => ref.read(homeNavIndexProvider.notifier).state = index;

    final highestFirst = [...toReceiveItems]
      ..sort((a, b) => (b['amount'] as double).compareTo(a['amount'] as double));
    final month = _thisMonth(stays);

    return YouthHome(
      data: YouthHomeData(
        toReceive: _money(toReceive),
        toReceiveDetail:
            toReceiveItems.isEmpty ? tr('Nobody has to pay now') : _guestCount(toReceiveItems.length),
        toReturn: _money(toReturn),
        toReturnDetail:
            toReturnItems.isEmpty ? tr('Nothing to return now') : _guestCount(toReturnItems.length),
        guestsToPay: [
          for (final item in highestFirst) _guestToPay(item['stay'] as Stay, item['amount'] as double),
        ],
        guests: guests,
        properties: properties,
        occupiedBeds: occupiedBeds,
        totalBeds: totalBeds,
        month: trDate('MMMM', DateTime.now()),
        cameIn: month.cameIn,
        left: month.left,
      ),
      onToReceive: () => _showBalanceGuestSheet(
        context,
        tr('Guests have to pay you'),
        toReceiveItems,
        isReceive: true,
        pdfEntries: _cashToReceiveEntries(stays),
      ),
      onToReturn: () => _showBalanceGuestSheet(
        context,
        tr('You have to return'),
        toReturnItems,
        isReceive: false,
      ),
      onAddGuest: () => open(const AddGuestFlow()),
      onAddProperty: () => open(const AddEditPropertyScreen()),
      onReport: () => open(const GenerateReportsScreen()),
      onGuests: () => showTab(1),
      onProperties: () => showTab(2),
    );
  }

  GuestToPay _guestToPay(Stay stay, double amount) {
    final person = stay.person ?? dbService.getCachedPersonById(stay.personId);
    final hasPhoto = person != null && person.personPhoto.isNotEmpty;
    return (
      name: person?.name ?? tr('Unknown Guest'),
      place: _placeOf(stay),
      amount: _money(amount),
      photo: hasPhoto ? AppImageHelper.getImageProvider(person.personPhoto) : null,
      onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => GuestDetailScreen(stay: stay)),
          ),
    );
  }

  /// Property and room of [stay], in one line.
  String _placeOf(Stay stay) {
    final room = stay.room ?? dbService.getCachedRoomById(stay.roomId, stay.propertyId);
    final property = dbService.getCachedPropertyById(stay.propertyId);
    return [
      if (property != null) property.name,
      if (room != null) tr('Room {0}', [room.roomNumber]),
    ].join(', ');
  }

  ({int cameIn, int left}) _thisMonth(List<Stay> stays) {
    final now = DateTime.now();
    bool isThisMonth(DateTime? d) => d != null && d.year == now.year && d.month == now.month;
    return (
      cameIn: stays.where((s) => isThisMonth(s.checkInDate)).length,
      left: stays.where((s) => isThisMonth(s.checkOutDate)).length,
    );
  }

  /// White rounded card used by every block on this screen. Tappable when [onTap] is set.
  Widget _buildCard({
    required Widget child,
    VoidCallback? onTap,
    Color color = Colors.white,
    Color borderColor = AppColors.glassBorder,
    EdgeInsets padding = const EdgeInsets.all(18),
  }) {
    return Material(
      color: color,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: borderColor),
        borderRadius: BorderRadius.circular(20),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }

  Widget _buildMoneyCard({
    required String label,
    required double amount,
    required String detail,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    final textTheme = Theme.of(context).textTheme;
    // With nothing owed the card stays neutral, so colour always means "money is waiting".
    final accent = amount > 0 ? color : AppColors.textSecondary;
    return _buildCard(
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(color: accent.withOpacity(0.12), shape: BoxShape.circle),
            child: Icon(icon, color: accent, size: 28),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: textTheme.titleMedium),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _money(amount),
                    style: textTheme.displayLarge?.copyWith(
                      color: accent,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                Text(detail, style: textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary)),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary, size: 30),
        ],
      ),
    );
  }

  Widget _buildActionButton({
    required String label,
    required IconData icon,
    required VoidCallback onTap,
    bool isPrimary = false,
  }) {
    final foreground = isPrimary ? Colors.white : AppColors.primary;
    return _buildCard(
      onTap: onTap,
      color: isPrimary ? AppColors.primary : Colors.white,
      borderColor: AppColors.primary,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      child: Row(
        children: [
          Icon(icon, color: foreground, size: 28),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(color: foreground),
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: foreground, size: 30),
        ],
      ),
    );
  }

  Widget _buildBedsCard(int occupied, int capacity) {
    final textTheme = Theme.of(context).textTheme;
    final empty = capacity > occupied ? capacity - occupied : 0;
    return _buildCard(
      onTap: () => ref.read(homeNavIndexProvider.notifier).state = 2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.bed_rounded, color: AppColors.primary, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  capacity == 0
                      ? tr('No beds added yet')
                      : empty == 0
                          ? tr('All beds are full')
                          : empty == 1 ? tr('1 bed is empty') : tr('{0} beds are empty', [empty]),
                  style: textTheme.titleLarge,
                ),
              ),
            ],
          ),
          if (capacity > 0) ...[
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: (occupied / capacity).clamp(0.0, 1.0),
                minHeight: 14,
                backgroundColor: AppColors.primary.withOpacity(0.15),
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              tr('{0} of {1} beds filled', [occupied, capacity]),
              style: textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCountCard({
    required String label,
    required int count,
    required IconData icon,
    required int tabIndex,
  }) {
    final textTheme = Theme.of(context).textTheme;
    return _buildCard(
      onTap: () => ref.read(homeNavIndexProvider.notifier).state = tabIndex,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: AppColors.primary, size: 28),
              const SizedBox(width: 12),
              Expanded(child: Text('$count', style: textTheme.displayMedium)),
            ],
          ),
          const SizedBox(height: 4),
          // Same height in both cards, however much the words had to shrink.
          SizedBox(
            height: MediaQuery.textScalerOf(context).scale(28),
            child: FitText(label, style: textTheme.titleMedium),
          ),
        ],
      ),
    );
  }

  Widget _buildThisMonthCard(List<Stay> stays) {
    final (:cameIn, :left) = _thisMonth(stays);
    final textTheme = Theme.of(context).textTheme;

    Widget line(IconData icon, String label, int count) => Row(
          children: [
            Icon(icon, color: AppColors.textSecondary, size: 24),
            const SizedBox(width: 12),
            Expanded(child: Text(label, style: textTheme.bodyLarge)),
            Text('$count', style: textTheme.titleLarge),
          ],
        );

    return _buildCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr('This month ({0})', [trDate('MMMM', DateTime.now())]), style: textTheme.titleMedium),
          const SizedBox(height: 12),
          line(Icons.login_rounded, tr('Guests who came'), cameIn),
          const Divider(height: 24),
          line(Icons.logout_rounded, tr('Guests who left'), left),
        ],
      ),
    );
  }

  String _money(double v) {
    final whole = v == v.roundToDouble();
    return '₹${NumberFormat(whole ? '#,##,##0' : '#,##,##0.00', 'en_IN').format(v)}';
  }

  /// Builds a short plain-text list for a cash collector: who to collect from,
  /// where they stay, how to reach them and how much. Nothing else (no ID numbers,
  /// photos or rent history). Opens the share sheet so it can go straight to WhatsApp.
  Future<void> _shareCollectionDetails(List<Map<String, dynamic>> items) async {
    final rows = items.map((item) {
      final Stay stay = item['stay'];
      final double amount = item['amount'];
      final person = stay.person ?? dbService.getCachedPersonById(stay.personId);
      return (
        name: person?.name ?? tr('Guest'),
        mobile: person?.mobileNo ?? '',
        place: _placeOf(stay),
        amount: amount,
      );
    }).toList()
      ..sort((a, b) {
        final c = a.place.compareTo(b.place);
        return c != 0 ? c : a.name.compareTo(b.name);
      });

    final total = rows.fold<double>(0, (sum, r) => sum + r.amount);
    final b = StringBuffer()
      ..writeln(tr('*Cash to collect* - {0}', [trDate('dd MMM yyyy', DateTime.now())]))
      ..writeln(tr('Total: *{0}* from {1}', [_money(total), _guestCount(rows.length)]))
      ..writeln();
    for (var i = 0; i < rows.length; i++) {
      final r = rows[i];
      b.writeln('${i + 1}. *${r.name}*');
      if (r.place.isNotEmpty) b.writeln('   ${r.place}');
      if (r.mobile.isNotEmpty) b.writeln(tr('   Mobile: {0}', [r.mobile]));
      b.writeln(tr('   Collect: *{0}*', [_money(r.amount)]));
      if (i != rows.length - 1) b.writeln();
    }

    await SharePlus.instance.share(ShareParams(text: b.toString().trimRight()));
  }

  /// Everyone with a pending payment, including guests who checked out unpaid
  /// (the TO RECEIVE card itself only counts guests staying now).
  List<CashToReceiveEntry> _cashToReceiveEntries(List<Stay> stays) {
    return buildCashToReceiveEntries(
      stays: stays,
      billingFor: dbService.getLocalBillingSummary,
      personFor: (s) => s.person ?? dbService.getCachedPersonById(s.personId),
      roomFor: (s) => s.room ?? dbService.getCachedRoomById(s.roomId, s.propertyId),
      propertyFor: (s) => dbService.getCachedPropertyById(s.propertyId),
    );
  }

  Future<void> _openCashToReceivePdf(List<CashToReceiveEntry> entries) async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final owner = ref.read(authProvider).value;
      final pdfBytes = await PdfService.instance.generateCashToReceiveReport(
        entries: entries,
        businessName: (owner?.fullName.trim().isNotEmpty ?? false) ? owner!.fullName.trim() : owner?.businessName,
        businessAddress: owner?.businessAddress,
        isFreeTier: SubscriptionPlanConfig.isFreeTier(owner),
        hideAppName: ref.read(pdfWithoutLogoProvider),
      );
      if (!mounted) return;
      navigator.push(
        MaterialPageRoute(
          builder: (context) => PdfReportViewerScreen(
            pdfBytes: pdfBytes,
            title: tr('Cash to Receive'),
            fileName: 'cash_to_receive_${DateFormat('yyyy-MM-dd').format(DateTime.now())}.pdf',
          ),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(tr('Failed to generate PDF: {0}', [e])),
          backgroundColor: AppColors.alertRed,
        ),
      );
    }
  }

  void _showBalanceGuestSheet(
    BuildContext context,
    String title,
    List<Map<String, dynamic>> items, {
    required bool isReceive,
    List<CashToReceiveEntry> pdfEntries = const [],
  }) {
    final checkedOutUnpaid = pdfEntries.where((e) => e.isCheckedOut).toList();
    final checkedOutTotal = checkedOutUnpaid.fold<double>(0, (sum, e) => sum + e.pending);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.8,
        decoration: const BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 12),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade400,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: EdgeInsets.all(styled(20, 14)),
              child: Row(
                children: [
                  Icon(
                    isReceive ? Icons.south_west_rounded : Icons.north_east_rounded,
                    color: isReceive ? AppColors.verifiedGreen : AppColors.alertRed,
                    size: 24,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: (isReceive ? AppColors.verifiedGreen : AppColors.alertRed).withOpacity(0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _guestCount(items.length),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: isReceive ? AppColors.verifiedGreen : AppColors.alertRed,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          isReceive ? tr('Nobody has to pay now') : tr('Nothing to return now'),
                          style: const TextStyle(color: AppColors.textSecondary, fontSize: 17),
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: items.length,
                      itemBuilder: (context, index) {
                        final item = items[index];
                        final Stay stay = item['stay'];
                        final double amount = item['amount'];
                        final person = stay.person ?? dbService.getCachedPersonById(stay.personId);

                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(styled(20, 14)),
                            border: Border.all(color: AppColors.glassBorder),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x08000000),
                                blurRadius: 12,
                                offset: Offset(0, 4),
                              ),
                            ],
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Material(
                            type: MaterialType.transparency,
                            child: InkWell(
                              onTap: () {
                                Navigator.pop(context);
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => GuestDetailScreen(stay: stay),
                                  ),
                                );
                              },
                              child: Padding(
                                padding: EdgeInsets.all(styled(16, 10)),
                                child: Row(
                                  children: [
                                    CircleAvatar(
                                      backgroundImage: AppImageHelper.getImageProvider(person?.personPhoto),
                                      radius: 26,
                                      child: person?.personPhoto == null || person!.personPhoto.isEmpty
                                          ? const Icon(Icons.person, color: Colors.white)
                                          : null,
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            person?.name ?? tr('Unknown Guest'),
                                            style: Theme.of(context).textTheme.titleMedium,
                                          ),
                                          Text(
                                            _money(amount),
                                            style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                                                  color: isReceive ? AppColors.verifiedGreen : AppColors.alertRed,
                                                ),
                                          ),
                                          Text(
                                            person?.mobileNo ?? tr('No mobile number'),
                                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                                  color: AppColors.textSecondary,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary, size: 30),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
            if (pdfEntries.isNotEmpty)
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (checkedOutUnpaid.isNotEmpty) ...[
                        Text(
                          checkedOutUnpaid.length == 1
                              ? tr('PDF also lists 1 checked-out guest who still owes {0}', [_money(checkedOutTotal)])
                              : tr('PDF also lists {0} checked-out guests who still owe {1}', [checkedOutUnpaid.length, _money(checkedOutTotal)]),
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 17, color: AppColors.textMain),
                        ),
                        const SizedBox(height: 10),
                      ],
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryPill,
                          foregroundColor: Colors.white,
                          padding: EdgeInsets.symmetric(vertical: styled(16, 10)),
                          shape: buttonShape(),
                        ),
                        onPressed: () {
                          Navigator.pop(context);
                          _openCashToReceivePdf(pdfEntries);
                        },
                        icon: const Icon(Icons.picture_as_pdf_rounded, size: 24),
                        label: Text(
                          tr('Make PDF list'),
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                        ),
                      ),
                      if (items.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        // Ready-to-send collection list, e.g. to WhatsApp
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primary,
                            side: const BorderSide(color: AppColors.primary),
                            padding: EdgeInsets.symmetric(vertical: styled(16, 10)),
                            shape: buttonShape(),
                          ),
                          onPressed: () => _shareCollectionDetails(items),
                          icon: const Icon(Icons.share_rounded, size: 24),
                          label: Text(
                            tr('Send this list'),
                            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
