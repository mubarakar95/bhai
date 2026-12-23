import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/constants/colors.dart';
import '../../../core/models/models.dart';
import '../../../core/models/subscription_plan.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/widgets/replica_header_scaffold.dart';
import '../../../core/widgets/subscription_upgrade_dialog.dart';
import 'add_edit_property_screen.dart';
import 'room_occupants_screen.dart';
import 'property_occupants_screen.dart';
import '../../guests/presentation/add_guest_flow.dart';
import '../../guests/presentation/select_previous_guest_sheet.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/widgets/fit_text.dart';
import '../../../core/utils/try_save.dart';

class PropertyDetailScreen extends ConsumerStatefulWidget {
  final Property property;

  const PropertyDetailScreen({Key? key, required this.property}) : super(key: key);

  @override
  ConsumerState<PropertyDetailScreen> createState() => _PropertyDetailScreenState();
}

class _PropertyDetailScreenState extends ConsumerState<PropertyDetailScreen> {
  final _roomFormKey = GlobalKey<FormState>();
  final _roomNoController = TextEditingController();
  final _roomCapacityController = TextEditingController();
  final _roomSingleRateController = TextEditingController();
  final _roomMinDaysController = TextEditingController();
  final _roomMinChargeController = TextEditingController();
  String _selectedRateMode = 'monthly';

  @override
  void dispose() {
    _roomNoController.dispose();
    _roomCapacityController.dispose();
    _roomSingleRateController.dispose();
    _roomMinDaysController.dispose();
    _roomMinChargeController.dispose();
    super.dispose();
  }

  void _showAddOrEditRoomDialog(String propertyId, {Room? roomToEdit}) {
    if (roomToEdit != null) {
      _roomNoController.text = roomToEdit.roomNumber;
      _roomCapacityController.text = roomToEdit.capacity.toString();
      _selectedRateMode = (roomToEdit.rentalType == 'daily' || roomToEdit.rentalType == 'hourly')
          ? roomToEdit.rentalType
          : 'monthly';
      if (_selectedRateMode == 'hourly') {
        _roomSingleRateController.text = roomToEdit.hourlyRate.toStringAsFixed(0);
      } else if (_selectedRateMode == 'daily') {
        _roomSingleRateController.text = roomToEdit.dailyRate.toStringAsFixed(0);
      } else {
        _roomSingleRateController.text = roomToEdit.monthlyRate.toStringAsFixed(0);
      }
      // Defaults: 15 days, charge = half the monthly rent
      _roomMinDaysController.text =
          (roomToEdit.minimumDays > 0 ? roomToEdit.minimumDays : 15).toString();
      _roomMinChargeController.text =
          (roomToEdit.minimumCharge > 0 ? roomToEdit.minimumCharge : roomToEdit.monthlyRate / 2)
              .toStringAsFixed(0);
    } else {
      _roomNoController.clear();
      _roomCapacityController.text = '4';
      _selectedRateMode = 'monthly';
      _roomSingleRateController.text = '0';
      _roomMinDaysController.text = '15';
      _roomMinChargeController.text = '0';
    }

    bool isSavingRoom = false;
    // While the owner has not typed their own minimum charge it follows half the rent.
    bool minChargeEdited = roomToEdit != null &&
        roomToEdit.minimumCharge > 0 &&
        roomToEdit.minimumCharge != roomToEdit.monthlyRate / 2;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          title: Row(
            children: [
              const Icon(Icons.meeting_room_rounded, color: AppColors.primaryPill),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  roomToEdit == null ? tr('Add room') : tr('Edit room'),
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
                ),
              ),
            ],
          ),
          content: Form(
            key: _roomFormKey,
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(top: 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: _roomNoController,
                    decoration: InputDecoration(
                      labelText: tr('Room number or name *'),
                      prefixIcon: Icon(Icons.tag_rounded),
                    ),
                    validator: (v) => v == null || v.trim().isEmpty ? tr('Required') : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _roomCapacityController,
                    decoration: InputDecoration(
                      labelText: tr('Capacity (No. of Beds) *'),
                      prefixIcon: Icon(Icons.single_bed_rounded),
                    ),
                    keyboardType: TextInputType.number,
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) return tr('Required');
                      if (int.tryParse(v.trim()) == null || int.parse(v.trim()) <= 0) return tr('Must be > 0');
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    value: _selectedRateMode,
                    decoration: InputDecoration(
                      labelText: tr('Rent Calculation Type'),
                      prefixIcon: Icon(Icons.currency_rupee_rounded),
                    ),
                    items: [
                      DropdownMenuItem(value: 'monthly', child: FitText(tr('Monthly rent'))),
                      DropdownMenuItem(value: 'daily', child: FitText(tr('Daily rent'))),
                      DropdownMenuItem(value: 'hourly', child: FitText(tr('Hourly rent'))),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        setDialogState(() {
                          _selectedRateMode = val;
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _roomSingleRateController,
                    decoration: InputDecoration(
                      labelText: _selectedRateMode == 'monthly'
                          ? tr('Agreed Monthly Rent (₹) *')
                          : _selectedRateMode == 'daily'
                              ? tr('Daily Tariff Rate (₹) *')
                              : tr('Hourly Tariff Rate (₹) *'),
                      prefixIcon: const Icon(Icons.payments_outlined),
                    ),
                    keyboardType: TextInputType.number,
                    onChanged: (v) {
                      if (_selectedRateMode == 'monthly' && !minChargeEdited) {
                        final r = double.tryParse(v.trim());
                        if (r != null) _roomMinChargeController.text = (r / 2).toStringAsFixed(0);
                      }
                    },
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) return tr('Required');
                      if (double.tryParse(v.trim()) == null || double.parse(v.trim()) < 0) {
                        return tr('Must be valid positive amount');
                      }
                      return null;
                    },
                  ),
                  if (_selectedRateMode == 'monthly') ...[
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _roomMinDaysController,
                      decoration: InputDecoration(
                        labelText: tr('Fewest days to stay'),
                        helperText: tr('Default 15'),
                        prefixIcon: Icon(Icons.calendar_today_rounded),
                      ),
                      keyboardType: TextInputType.number,
                      validator: (v) {
                        if (v != null && v.trim().isNotEmpty) {
                          final d = int.tryParse(v.trim());
                          if (d == null || d < 0 || d > 30) {
                            return tr('0 - 30 days');
                          }
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _roomMinChargeController,
                      decoration: InputDecoration(
                        labelText: tr('Lowest charge (₹)'),
                        helperText: tr('Default: half rent'),
                        prefixIcon: Icon(Icons.shield_outlined),
                      ),
                      keyboardType: TextInputType.number,
                      onChanged: (_) => minChargeEdited = true,
                      validator: (v) {
                        if (v != null && v.trim().isNotEmpty) {
                          final c = double.tryParse(v.trim());
                          if (c == null || c < 0) {
                            return tr('Valid amount');
                          }
                        }
                        return null;
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(tr('Cancel')),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryPill,
                foregroundColor: Colors.white,
                shape: const StadiumBorder(),
              ),
              onPressed: isSavingRoom
                  ? null
                  : () async {
                      if (!_roomFormKey.currentState!.validate()) return;
                      setDialogState(() => isSavingRoom = true);
                      final rateValue = double.tryParse(_roomSingleRateController.text.trim()) ?? 0.0;
                      final minDaysValue = int.tryParse(_roomMinDaysController.text.trim()) ?? 15;
                      final minChargeText = double.tryParse(_roomMinChargeController.text.trim());
                      final minChargeValue =
                          (minChargeText == null || minChargeText <= 0) ? rateValue / 2 : minChargeText;
                      double hourly = 0.0;
                      double daily = 0.0;
                      double monthly = 0.0;
                      int minDays = 0;
                      double minCharge = 0.0;

                      if (_selectedRateMode == 'hourly') {
                        hourly = rateValue;
                      } else if (_selectedRateMode == 'daily') {
                        daily = rateValue;
                      } else {
                        monthly = rateValue;
                        minDays = minDaysValue;
                        minCharge = minChargeValue;
                      }

                      try {
                        if (roomToEdit == null) {
                          final newRoom = Room(
                            id: '',
                            propertyId: propertyId,
                            roomNumber: _roomNoController.text.trim(),
                            capacity: int.parse(_roomCapacityController.text.trim()),
                            currentOccupancy: 0,
                            rentalType: _selectedRateMode,
                            hourlyRate: hourly,
                            dailyRate: daily,
                            monthlyRate: monthly,
                            minimumDays: minDays,
                            minimumCharge: minCharge,
                            status: RoomStatus.available,
                            photos: [],
                            createdAt: DateTime.now(),
                          );

                          await ref.read(roomsProvider(propertyId).notifier).addRoom(newRoom);
                          if (mounted) {
                            Navigator.pop(context);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(tr('Room registered successfully under property.'))),
                            );
                            _roomNoController.clear();
                            _roomCapacityController.clear();
                            _roomSingleRateController.clear();
                            _roomMinDaysController.clear();
                            _roomMinChargeController.clear();
                          }
                        } else {
                          final updatedRoom = Room(
                            id: roomToEdit.id,
                            propertyId: roomToEdit.propertyId,
                            roomNumber: _roomNoController.text.trim(),
                            capacity: int.parse(_roomCapacityController.text.trim()),
                            currentOccupancy: roomToEdit.currentOccupancy,
                            rentalType: _selectedRateMode,
                            hourlyRate: hourly,
                            dailyRate: daily,
                            monthlyRate: monthly,
                            minimumDays: minDays,
                            minimumCharge: minCharge,
                            status: roomToEdit.status,
                            photos: roomToEdit.photos,
                            createdAt: roomToEdit.createdAt,
                          );

                          await ref.read(roomsProvider(propertyId).notifier).updateRoom(updatedRoom);
                          if (mounted) {
                            Navigator.pop(context);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(tr('Room "{0}" updated successfully.', [updatedRoom.roomNumber]))),
                            );
                            _roomNoController.clear();
                            _roomCapacityController.clear();
                            _roomSingleRateController.clear();
                            _roomMinDaysController.clear();
                            _roomMinChargeController.clear();
                          }
                        }
                      } catch (e) {
                        setDialogState(() => isSavingRoom = false);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(tr('Error saving room: {0}', [e])), backgroundColor: AppColors.alertRed),
                          );
                        }
                      }
                    },
              child: isSavingRoom
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                    )
                  : Text(roomToEdit == null ? tr('Save room') : tr('Save changes')),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDeleteProperty(Property prop) {
    final stays = ref.read(staysProvider).value ?? [];
    final activeStays = stays.where((s) => s.propertyId == prop.id && s.status == 'active').toList();
    if (activeStays.isNotEmpty) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: AppColors.alertRed, size: 28),
              SizedBox(width: 10),
              Expanded(child: Text(tr('Cannot Delete Property'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20))),
            ],
          ),
          content: Text(
            tr('Cannot delete "{0}" because it currently has {1} active checked-in guest(s).\n\nPlease check out or reassign all guests before deleting this property.', [prop.name, activeStays.length]),
            style: const TextStyle(fontSize: 16),
          ),
          actions: [
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryPill,
                shape: const StadiumBorder(),
              ),
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('OK')),
            ),
          ],
        ),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Row(
          children: [
            Icon(Icons.delete_forever_rounded, color: AppColors.alertRed, size: 28),
            SizedBox(width: 10),
            Expanded(child: Text(tr('Delete Property?'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20))),
          ],
        ),
        content: Text(
          tr('Are you sure you want to delete "{0}"?\n\nThis will remove all associated rooms and past check-in records under this property. This action cannot be undone.', [prop.name]),
          style: const TextStyle(fontSize: 16),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Cancel')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.alertRed,
              foregroundColor: Colors.white,
              shape: const StadiumBorder(),
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              final deleted = await trySave(
                context,
                () => ref.read(propertiesProvider.notifier).deleteProperty(prop.id),
              );
              if (!deleted) return;
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(tr('Property "{0}" deleted successfully.', [prop.name]))),
                );
                Navigator.pop(context); // Go back to property list
              }
            },
            child: Text(tr('Delete property'), style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _confirmDeleteRoom(String propertyId, Room room) {
    if (room.currentOccupancy > 0) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: AppColors.alertRed, size: 28),
              SizedBox(width: 10),
              Expanded(child: Text(tr('Cannot Delete Room'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20))),
            ],
          ),
          content: Text(
            tr('Cannot delete "{0}" because it currently has {1} active occupant(s).\n\nPlease check out or reassign all guests before deleting this room.', [room.roomNumber, room.currentOccupancy]),
            style: const TextStyle(fontSize: 16),
          ),
          actions: [
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryPill,
                shape: const StadiumBorder(),
              ),
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('OK')),
            ),
          ],
        ),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Row(
          children: [
            Icon(Icons.delete_outline_rounded, color: AppColors.alertRed, size: 28),
            SizedBox(width: 10),
            Expanded(child: Text(tr('Delete Room?'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20))),
          ],
        ),
        content: Text(
          tr('Are you sure you want to delete "{0}"? This action cannot be undone.', [room.roomNumber]),
          style: const TextStyle(fontSize: 16),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Cancel')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.alertRed,
              foregroundColor: Colors.white,
              shape: const StadiumBorder(),
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              final deleted = await trySave(
                context,
                () => ref.read(roomsProvider(propertyId).notifier).deleteRoom(room.id),
              );
              if (!deleted) return;
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(tr('"{0}" removed.', [room.roomNumber]))),
                );
              }
            },
            child: Text(tr('Delete room'), style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _showAddGuestOptions(BuildContext context, Property property) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Colors.grey.withOpacity(0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primaryPill.withOpacity(0.12),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.person_add_alt_1_rounded, color: AppColors.primaryPill, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('Add Guest to {0}', [property.name]),
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 19),
                        ),
                        Text(
                          tr('{0} • Quick check-in or new KYC', [property.city]),
                          style: const TextStyle(fontSize: 14, color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Option 1: Select Previous / Checked-Out Guest
              InkWell(
                onTap: () async {
                  Navigator.pop(ctx);
                  final selectedPerson = await SelectPreviousGuestSheet.show(
                    context,
                    targetPropertyId: property.id,
                  );
                  if (selectedPerson != null && mounted) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => AddGuestFlow(
                          initialPropertyId: property.id,
                          initialPerson: selectedPerson,
                        ),
                      ),
                    );
                  } else if (selectedPerson == null && mounted) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => AddGuestFlow(
                          initialPropertyId: property.id,
                        ),
                      ),
                    );
                  }
                },
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.glassCard,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.glassBorder),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.verifiedGreen.withOpacity(0.15),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.history_rounded, color: AppColors.verifiedGreen, size: 24),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tr('Select Previous / Checked-Out Guest'),
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
                            ),
                            SizedBox(height: 3),
                            Text(
                              tr('Fast check-in using saved KYC, Aadhaar & photo from past stays.'),
                              style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Option 2: Register New Guest (Aadhaar KYC)
              InkWell(
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => AddGuestFlow(
                        initialPropertyId: property.id,
                      ),
                    ),
                  );
                },
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.glassCard,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.glassBorder),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.primaryPill.withOpacity(0.15),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.badge_rounded, color: AppColors.primaryPill, size: 24),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tr('Register New Guest'),
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
                            ),
                            SizedBox(height: 3),
                            Text(
                              tr('Verify 12-digit UID Aadhaar and complete KYC documentation.'),
                              style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final properties = ref.watch(propertiesProvider).value ?? [];
    // Ensure we have latest property updates if edited
    final currentProp = properties.firstWhere(
      (p) => p.id == widget.property.id,
      orElse: () => widget.property,
    );

    final roomsAsync = ref.watch(roomsProvider(currentProp.id));

    return ReplicaHeaderScaffold(
      title: currentProp.name,
      showBackButton: true,
      actions: [
        Container(
          margin: const EdgeInsets.only(right: 6),
          decoration: BoxDecoration(
            color: AppColors.verifiedGreen.withOpacity(0.12),
            shape: BoxShape.circle,
          ),
          child: IconButton(
            icon: const Icon(Icons.people_alt_rounded, color: AppColors.verifiedGreen, size: 20),
            tooltip: tr('See all guests'),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => PropertyOccupantsScreen(property: currentProp),
                ),
              );
            },
          ),
        ),
        Container(
          margin: const EdgeInsets.only(right: 6),
          decoration: BoxDecoration(
            color: AppColors.primaryPill.withOpacity(0.12),
            shape: BoxShape.circle,
          ),
          child: IconButton(
            icon: const Icon(Icons.edit_rounded, color: AppColors.primaryPill, size: 20),
            tooltip: tr('Edit Property Details'),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => AddEditPropertyScreen(property: currentProp),
                ),
              );
            },
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: AppColors.alertRed.withOpacity(0.12),
            shape: BoxShape.circle,
          ),
          child: IconButton(
            icon: const Icon(Icons.delete_outline_rounded, color: AppColors.alertRed, size: 20),
            tooltip: tr('Delete Property'),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            onPressed: () => _confirmDeleteProperty(currentProp),
          ),
        ),
      ],
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primaryPill,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.person_add_rounded),
        label: Text(tr('Add Guest'), style: TextStyle(fontWeight: FontWeight.bold)),
        onPressed: () => _showAddGuestOptions(context, currentProp),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Property Details Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.glassCard,
                borderRadius: BorderRadius.circular(28),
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
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.primaryPill.withOpacity(0.12),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.business_rounded, color: AppColors.primaryPill, size: 28),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              currentProp.name,
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
                            ),
                            const SizedBox(height: 4),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppColors.neutralPill,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                trCode(currentProp.propertyType),
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 24, color: AppColors.glassBorder),
                  Row(
                    children: [
                      const Icon(Icons.location_on_rounded, size: 19, color: AppColors.primaryPill),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${currentProp.address}, ${currentProp.city}, ${currentProp.state} - ${currentProp.pincode}',
                          style: const TextStyle(fontSize: 15, color: AppColors.textSecondary),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(Icons.phone_rounded, size: 19, color: AppColors.primaryPill),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          tr('Contact: {0}', [currentProp.contactNo]),
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.textMain),
                        ),
                      ),
                      if (currentProp.contactNo.isNotEmpty)
                        IconButton(
                          icon: const Icon(Icons.call_rounded, size: 18, color: AppColors.primaryPill),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                          onPressed: () => launchUrl(Uri.parse('tel:${currentProp.contactNo}')),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Capacity & Occupancy Summary Card
            roomsAsync.when(
              data: (rooms) {
                final totalRooms = rooms.length;
                final totalCapacity = rooms.fold<int>(0, (sum, r) => sum + r.capacity);
                final totalOccupancy = rooms.fold<int>(0, (sum, r) => sum + r.currentOccupancy);
                final availableBeds = totalCapacity - totalOccupancy;

                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    color: AppColors.glassCard,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.glassBorder),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildSummaryStat(tr('Rooms'), '$totalRooms', Icons.meeting_room_outlined),
                      Container(height: 32, width: 1, color: AppColors.glassBorder),
                      _buildSummaryStat(tr('Total beds'), '$totalCapacity', Icons.single_bed_rounded),
                      Container(height: 32, width: 1, color: AppColors.glassBorder),
                      _buildSummaryStat(
                        tr('Guests'),
                        '$totalOccupancy',
                        Icons.people_alt_rounded,
                        iconColor: AppColors.verifiedGreen,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => PropertyOccupantsScreen(property: currentProp),
                            ),
                          );
                        },
                      ),
                      Container(height: 32, width: 1, color: AppColors.glassBorder),
                      _buildSummaryStat(tr('Available'), '$availableBeds', Icons.check_circle_outline_rounded),
                    ],
                  ),
                );
              },
              loading: () => const SizedBox(),
              error: (_, __) => const SizedBox(),
            ),
            const SizedBox(height: 20),

            // Rooms Header & Action Buttons
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                Text(
                  tr('Rooms'),
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 19, color: AppColors.textMain),
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.verifiedGreen,
                        side: BorderSide(color: AppColors.verifiedGreen.withOpacity(0.4)),
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                      ),
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => PropertyOccupantsScreen(property: currentProp),
                          ),
                        );
                      },
                      icon: const Icon(Icons.people_alt_rounded, size: 19),
                      label: Text(tr('See guests'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryPill,
                        foregroundColor: Colors.white,
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      ),
                      onPressed: () {
                        final currentRooms = ref.read(roomsProvider(currentProp.id)).value?.length ?? 0;
                        final owner = ref.read(authProvider).value;
                        final check = SubscriptionPlanConfig.checkCanAddRoom(
                          owner: owner,
                          currentRoomCount: currentRooms,
                        );
                        if (!check.canAdd) {
                          SubscriptionUpgradeDialog.show(
                            context,
                            limitWarningTitle: 'Room Limit Reached',
                            limitWarningMessage: check.reason,
                          );
                          return;
                        }
                        _showAddOrEditRoomDialog(currentProp.id);
                      },
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: Text(tr('Add Room'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Rooms List
            roomsAsync.when(
              data: (rooms) {
                if (rooms.isEmpty) {
                  return Container(
                    padding: const EdgeInsets.all(32),
                    decoration: BoxDecoration(
                      color: AppColors.glassCard,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: AppColors.glassBorder),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.meeting_room_outlined, size: 48, color: AppColors.textMuted.withOpacity(0.5)),
                        const SizedBox(height: 12),
                        Text(
                          tr('No rooms registered yet'),
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          tr('Tap the "+ Add Room" button to register rooms and assign beds for guests.'),
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 15, color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: rooms.length,
                  itemBuilder: (context, idx) {
                    final room = rooms[idx];
                    final primaryRate = room.rentalType == 'daily'
                        ? tr('₹{0}/day', [room.dailyRate.toStringAsFixed(0)])
                        : room.rentalType == 'hourly'
                            ? tr('₹{0}/hr', [room.hourlyRate.toStringAsFixed(0)])
                            : (room.minimumDays > 0 && room.minimumCharge > 0
                                ? tr('₹{0}/mo (Min ₹{1} for ≤{2}d)', [room.monthlyRate.toStringAsFixed(0), room.minimumCharge.toStringAsFixed(0), room.minimumDays])
                                : tr('₹{0}/mo', [room.monthlyRate.toStringAsFixed(0)]));

                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: AppColors.glassCard,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.glassBorder),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x08000000),
                            blurRadius: 12,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Material(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(20),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => RoomOccupantsScreen(
                                  property: currentProp,
                                  room: room,
                                ),
                              ),
                            );
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Builder(
                                      builder: (context) {
                                        final isMaint = room.status == RoomStatus.maintenance;
                                        final isFull = room.status == RoomStatus.full || room.currentOccupancy >= room.capacity;
                                        final Color iconColor = isMaint
                                            ? AppColors.alertRed
                                            : (isFull ? const Color(0xFF6366F1) : AppColors.verifiedGreen);
                                        final IconData badgeIcon = isMaint
                                            ? Icons.build_rounded
                                            : (isFull ? Icons.people_rounded : Icons.check_rounded);

                                        return SizedBox(
                                          width: 38,
                                          height: 38,
                                          child: Stack(
                                            clipBehavior: Clip.none,
                                            children: [
                                              Container(
                                                width: 38,
                                                height: 38,
                                                decoration: BoxDecoration(
                                                  color: iconColor.withOpacity(0.12),
                                                  shape: BoxShape.circle,
                                                ),
                                                child: Icon(
                                                  Icons.meeting_room_rounded,
                                                  color: iconColor,
                                                  size: 20,
                                                ),
                                              ),
                                              Positioned(
                                                bottom: -1,
                                                right: -1,
                                                child: Container(
                                                  padding: const EdgeInsets.all(2),
                                                  decoration: BoxDecoration(
                                                    color: iconColor,
                                                    shape: BoxShape.circle,
                                                    border: Border.all(color: Colors.white, width: 1.5),
                                                  ),
                                                  child: Icon(
                                                    badgeIcon,
                                                    size: 11,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        );
                                      },
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        room.roomNumber,
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.edit_outlined, size: 19, color: AppColors.primaryPill),
                                      tooltip: tr('Edit Room'),
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                                      onPressed: () => _showAddOrEditRoomDialog(currentProp.id, roomToEdit: room),
                                    ),
                                    if (room.currentOccupancy < room.capacity)
                                      IconButton(
                                        icon: const Icon(Icons.person_add_alt_1_rounded, size: 20, color: AppColors.verifiedGreen),
                                        tooltip: tr('Check-in Guest to this room'),
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                                        onPressed: () {
                                          Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (context) => AddGuestFlow(
                                                initialPropertyId: currentProp.id,
                                                initialRoomId: room.id,
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline_rounded, size: 19, color: AppColors.alertRed),
                                      tooltip: tr('Delete Room'),
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                                      onPressed: () => _confirmDeleteRoom(currentProp.id, room),
                                    ),
                                  ],
                                ),
                                const Divider(height: 18, color: AppColors.glassBorder),
                                Text(
                                  tr('Capacity: {0} beds • {1}', [room.capacity, primaryRate]),
                                  style: const TextStyle(fontSize: 14, color: AppColors.textSecondary),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Flexible(
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: AppColors.primaryPill.withOpacity(0.1),
                                          borderRadius: BorderRadius.circular(12),
                                        ),
                                        child: Text(
                                          tr('{0} of {1} filled', [room.currentOccupancy, room.capacity]),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 14,
                                            color: AppColors.primaryPill,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    const Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.textSecondary),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, s) => Center(child: Text(tr('Error loading rooms: {0}', [e]))),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryStat(
    String label,
    String value,
    IconData icon, {
    VoidCallback? onTap,
    Color? iconColor,
  }) {
    final content = Column(
      children: [
        Icon(icon, size: 18, color: iconColor ?? AppColors.primaryPill),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: AppColors.textMain),
        ),
        FitText(
          label,
          alignment: Alignment.center,
          style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
        ),
      ],
    );
    if (onTap != null) {
      return Expanded(child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: content,
        ),
      ));
    }
    return Expanded(
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: content),
    );
  }
}
