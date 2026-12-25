import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/colors.dart';
import '../../../core/models/models.dart';
import '../../../core/models/subscription_plan.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/services/pdf_service.dart';
import '../../../core/widgets/replica_header_scaffold.dart';
import 'pdf_report_viewer_screen.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/widgets/fit_text.dart';
import '../../../core/constants/app_style.dart';

class GenerateReportsScreen extends ConsumerStatefulWidget {
  const GenerateReportsScreen({Key? key}) : super(key: key);

  @override
  ConsumerState<GenerateReportsScreen> createState() => _GenerateReportsScreenState();
}

class _GenerateReportsScreenState extends ConsumerState<GenerateReportsScreen> {
  String _selectedPropertyId = 'ALL';
  String _selectedStatus = 'all'; // 'all', 'active', 'checked_out'
  bool _filterBlacklistedOnly = false;
  DateTimeRange? _checkInDateRange;
  DateTimeRange? _checkOutDateRange;
  bool _isGenerating = false;

  List<Stay> _getFilteredStays(List<Stay> rawStays) {
    return rawStays.map((s) {
      final person = dbService.getCachedPersonById(s.personId) ?? s.person;
      final room = dbService.getCachedRoomById(s.roomId, s.propertyId) ?? s.room;
      return Stay(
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
        room: room,
      );
    }).where((s) {
      // 1. Property Filter
      if (_selectedPropertyId != 'ALL' && s.propertyId != _selectedPropertyId) {
        return false;
      }

      // 2. Status Filter
      if (_selectedStatus == 'active' && s.status != 'active') {
        return false;
      }
      if (_selectedStatus == 'checked_out' && s.status == 'active') {
        return false;
      }

      // 3. Blacklist Filter
      if (_filterBlacklistedOnly && s.person?.isBlacklisted != true) {
        return false;
      }

      // 4. Check-in Date Filter (boundary-safe in local time)
      if (_checkInDateRange != null) {
        final start = DateTime(
          _checkInDateRange!.start.year,
          _checkInDateRange!.start.month,
          _checkInDateRange!.start.day,
        );
        final end = DateTime(
          _checkInDateRange!.end.year,
          _checkInDateRange!.end.month,
          _checkInDateRange!.end.day,
          23,
          59,
          59,
          999,
        );
        final checkIn = s.checkInDate.toLocal();
        if (checkIn.isBefore(start) || checkIn.isAfter(end)) {
          return false;
        }
      }

      // 5. Check-out Date Filter (boundary-safe in local time)
      if (_checkOutDateRange != null) {
        if (s.checkOutDate == null) return false;
        final start = DateTime(
          _checkOutDateRange!.start.year,
          _checkOutDateRange!.start.month,
          _checkOutDateRange!.start.day,
        );
        final end = DateTime(
          _checkOutDateRange!.end.year,
          _checkOutDateRange!.end.month,
          _checkOutDateRange!.end.day,
          23,
          59,
          59,
          999,
        );
        final checkOut = s.checkOutDate!.toLocal();
        if (checkOut.isBefore(start) || checkOut.isAfter(end)) {
          return false;
        }
      }

      return true;
    }).toList();
  }

  Future<void> _generateReport(List<Stay> filteredStays, List<Property> properties) async {
    if (filteredStays.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('No guests match the selected filters. Please adjust the filters and try again.')),
          backgroundColor: AppColors.alertRed,
        ),
      );
      return;
    }

    setState(() => _isGenerating = true);

    try {
      String propertyName;
      String propertyAddress;

      if (_selectedPropertyId == 'ALL') {
        propertyName = properties.length == 1
            ? properties.first.name
            : 'All Properties (${properties.length})';
        propertyAddress = properties.isNotEmpty
            ? '${properties.first.city}, ${properties.first.state}'
            : 'Consolidated Property Portfolio';
      } else {
        final selectedProp = properties.firstWhere(
          (p) => p.id == _selectedPropertyId,
          orElse: () => properties.first,
        );
        propertyName = selectedProp.name;
        propertyAddress =
            '${selectedProp.address}, ${selectedProp.city}, ${selectedProp.state} - ${selectedProp.pincode}';
      }

      final owner = ref.read(authProvider).value;
      final isFree = SubscriptionPlanConfig.isFreeTier(owner);

      final pdfBytes = await PdfService.instance.generatePoliceReport(
        propertyName: propertyName,
        propertyAddress: propertyAddress,
        businessName: (owner?.fullName.trim().isNotEmpty ?? false) ? owner!.fullName.trim() : owner?.businessName,
        businessAddress: owner?.businessAddress,
        stays: filteredStays,
        dateRange: _checkInDateRange ?? _checkOutDateRange,
        isFreeTier: isFree,
        hideAppName: ref.read(pdfWithoutLogoProvider),
      );

      if (mounted) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => PdfReportViewerScreen(
              pdfBytes: pdfBytes,
              title: tr('{0} Report', [propertyName]),
              fileName: 'official_guest_registration_${DateTime.now().millisecondsSinceEpoch}.pdf',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tr('Failed to generate report: {0}', [e])),
            backgroundColor: AppColors.alertRed,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isGenerating = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final properties = ref.watch(propertiesProvider).value ?? [];
    final rawStays = ref.watch(staysProvider).value ?? [];
    final filteredStays = _getFilteredStays(rawStays);

    return ReplicaHeaderScaffold(
      title: tr('Make a report'),
      showBackButton: true,
      body: Container(
        decoration: AppColors.backgroundGradient,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: styled(16, 10)),
              child: Container(
                padding: EdgeInsets.all(styled(22, 14)),
                decoration: BoxDecoration(
                  color: AppColors.glassCard,
                  borderRadius: BorderRadius.circular(styled(28, 14)),
                  border: Border.all(color: AppColors.glassBorder),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x0F000000),
                      blurRadius: 20,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.primaryPill.withOpacity(0.12),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.tune_rounded,
                            color: AppColors.primaryPill,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tr('Choose what to include'),
                                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 19,
                                    ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                tr('The report can be given to the police.'),
                                style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: styled(20, 14)),

                    // Target Property Dropdown
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      value: _selectedPropertyId,
                      items: [
                        DropdownMenuItem(
                          value: 'ALL',
                          child: FitText(tr('All properties'), style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                        ...properties.map(
                          (p) => DropdownMenuItem(
                            value: p.id,
                            child: Text(p.name, overflow: TextOverflow.ellipsis),
                          ),
                        ),
                      ],
                      onChanged: (val) {
                        if (val != null) setState(() => _selectedPropertyId = val);
                      },
                      decoration: InputDecoration(
                        labelText: tr('Property'),
                        prefixIcon: Icon(Icons.business_rounded),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Stay Status Dropdown
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      value: _selectedStatus,
                      items: [
                        DropdownMenuItem(
                          value: 'all',
                          child: FitText(tr('All guests')),
                        ),
                        DropdownMenuItem(
                          value: 'active',
                          child: FitText(tr('Only guests staying now')),
                        ),
                        DropdownMenuItem(
                          value: 'checked_out',
                          child: FitText(tr('Only guests who left')),
                        ),
                      ],
                      onChanged: (val) {
                        if (val != null) setState(() => _selectedStatus = val);
                      },
                      decoration: InputDecoration(
                        labelText: tr('Which guests'),
                        prefixIcon: Icon(Icons.people_outline_rounded),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Check-in Date range picker
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: EdgeInsets.symmetric(horizontal: 16, vertical: styled(14, 10)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      onPressed: () async {
                        final picked = await showDateRangePicker(
                          context: context,
                          firstDate: DateTime(2020),
                          lastDate: DateTime.now().add(const Duration(days: 365)),
                          initialDateRange: _checkInDateRange,
                          helpText: tr('Select Check-in Date Range'),
                        );
                        if (picked != null) {
                          setState(() => _checkInDateRange = picked);
                        }
                      },
                      icon: const Icon(Icons.login_rounded, size: 20),
                      label: Row(
                        children: [
                          Expanded(
                            child: Text(
                              _checkInDateRange == null
                                  ? tr('Check-in dates')
                                  : tr('Check-in: {0} - {1}', [_formatDate(_checkInDateRange!.start), _formatDate(_checkInDateRange!.end)]),
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: _checkInDateRange != null ? FontWeight.bold : FontWeight.normal,
                              ),
                            ),
                          ),
                          if (_checkInDateRange != null)
                            GestureDetector(
                              onTap: () => setState(() => _checkInDateRange = null),
                              child: const Icon(Icons.close_rounded, size: 18, color: AppColors.alertRed),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Check-out Date range picker
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: EdgeInsets.symmetric(horizontal: 16, vertical: styled(14, 10)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      onPressed: () async {
                        final picked = await showDateRangePicker(
                          context: context,
                          firstDate: DateTime(2020),
                          lastDate: DateTime.now().add(const Duration(days: 365)),
                          initialDateRange: _checkOutDateRange,
                          helpText: tr('Select Check-out Date Range'),
                        );
                        if (picked != null) {
                          setState(() => _checkOutDateRange = picked);
                        }
                      },
                      icon: const Icon(Icons.logout_rounded, size: 20),
                      label: Row(
                        children: [
                          Expanded(
                            child: Text(
                              _checkOutDateRange == null
                                  ? tr('Check-out dates')
                                  : tr('Check-out: {0} - {1}', [_formatDate(_checkOutDateRange!.start), _formatDate(_checkOutDateRange!.end)]),
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: _checkOutDateRange != null ? FontWeight.bold : FontWeight.normal,
                              ),
                            ),
                          ),
                          if (_checkOutDateRange != null)
                            GestureDetector(
                              onTap: () => setState(() => _checkOutDateRange = null),
                              child: const Icon(Icons.close_rounded, size: 18, color: AppColors.alertRed),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Blacklist Toggle Card
                    Container(
                      decoration: BoxDecoration(
                        color: _filterBlacklistedOnly
                            ? AppColors.alertRed.withOpacity(0.08)
                            : Colors.black.withOpacity(0.03),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: _filterBlacklistedOnly
                              ? AppColors.alertRed.withOpacity(0.3)
                              : Colors.transparent,
                        ),
                      ),
                      child: CheckboxListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                        title: Text(
                          tr('Only blacklisted guests'),
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          tr('Leave this off to include everyone'),
                          style: TextStyle(fontSize: 13.5, color: AppColors.textSecondary),
                        ),
                        activeColor: AppColors.alertRed,
                        value: _filterBlacklistedOnly,
                        onChanged: (val) {
                          setState(() => _filterBlacklistedOnly = val ?? false);
                        },
                      ),
                    ),
                    SizedBox(height: styled(20, 14)),

                    // Live Filter Matching Count Card
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(
                        color: filteredStays.isNotEmpty
                            ? AppColors.verifiedGreen.withOpacity(0.1)
                            : AppColors.alertRed.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: filteredStays.isNotEmpty
                              ? AppColors.verifiedGreen.withOpacity(0.3)
                              : AppColors.alertRed.withOpacity(0.3),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            filteredStays.isNotEmpty
                                ? Icons.check_circle_outline_rounded
                                : Icons.info_outline_rounded,
                            color: filteredStays.isNotEmpty
                                ? AppColors.verifiedGreen
                                : AppColors.alertRed,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              filteredStays.isNotEmpty
                                  ? (filteredStays.length == 1
                                      ? tr('1 guest in this report')
                                      : tr('{0} guests in this report', [filteredStays.length]))
                                  : tr('No guests match the selected filter combination'),
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: filteredStays.isNotEmpty
                                    ? AppColors.verifiedGreen
                                    : AppColors.alertRed,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: styled(24, 14)),

                    // Generate Button
                    ConstrainedBox(
constraints: BoxConstraints(minHeight: styled(56, 44)),
child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryPill,
                          shape: buttonShape(),
                          elevation: 2,
                        ),
                        onPressed: _isGenerating
                            ? null
                            : () => _generateReport(filteredStays, properties),
                        icon: _isGenerating
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.picture_as_pdf_rounded),
                        label: Text(
                          _isGenerating
                              ? tr('Making report...')
                              : tr('Make report'),
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _formatDate(DateTime dt) => '${dt.day}/${dt.month}/${dt.year}';
}
