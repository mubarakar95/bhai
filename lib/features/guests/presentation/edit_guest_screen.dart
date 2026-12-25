import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/widgets/fraud_warning.dart';
import '../../../core/constants/colors.dart';
import '../../../core/constants/indian_states.dart';
import '../../../core/models/models.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/utils/image_helper.dart';
import '../../../core/widgets/replica_header_scaffold.dart';
import '../../../core/widgets/photo_crop_screen.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/widgets/fit_text.dart';
import '../../../core/constants/app_style.dart';

class EditGuestScreen extends ConsumerStatefulWidget {
  final Person guest;

  const EditGuestScreen({Key? key, required this.guest}) : super(key: key);

  @override
  ConsumerState<EditGuestScreen> createState() => _EditGuestScreenState();
}

class _EditGuestScreenState extends ConsumerState<EditGuestScreen> {
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _nameController;
  late TextEditingController _mobileController;
  late TextEditingController _fatherNameController;
  late TextEditingController _policeController;
  late TextEditingController _addressController;
  late TextEditingController _cityController;
  late TextEditingController _stateController;
  late TextEditingController _pincodeController;

  File? _personPhotoFile;
  File? _aadhaarPhotoFile;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.guest.name);
    _mobileController = TextEditingController(text: widget.guest.mobileNo);
    _fatherNameController = TextEditingController(text: widget.guest.fatherName);
    _policeController = TextEditingController(text: widget.guest.policeStationCircle);
    _addressController = TextEditingController(text: widget.guest.address);
    _cityController = TextEditingController(text: widget.guest.city);
    _stateController = TextEditingController(text: widget.guest.state);
    _pincodeController = TextEditingController(text: widget.guest.pincode);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _mobileController.dispose();
    _fatherNameController.dispose();
    _policeController.dispose();
    _addressController.dispose();
    _cityController.dispose();
    _stateController.dispose();
    _pincodeController.dispose();
    super.dispose();
  }

  Future<void> _pickImage(bool isPersonPhoto) async {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: styled(16, 10)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: const BoxDecoration(color: AppColors.primaryPill, shape: BoxShape.circle),
                  child: const Icon(Icons.photo_camera_rounded, color: Colors.white, size: 20),
                ),
                title: Text(tr('Take Photo with Camera'), style: TextStyle(fontWeight: FontWeight.w600)),
                onTap: () async {
                  Navigator.pop(ctx);
                  final file = await pickAndCropImage(
                    context,
                    source: ImageSource.camera,
                    cropShape: isPersonPhoto ? CropShape.circle : CropShape.rectangle,
                    title: isPersonPhoto ? tr('Crop Guest Face Photo') : tr('Crop Aadhaar Card'),
                  );
                  if (file != null) {
                    setState(() {
                      if (isPersonPhoto) {
                        _personPhotoFile = file;
                      } else {
                        _aadhaarPhotoFile = file;
                      }
                    });
                  }
                },
              ),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: const BoxDecoration(color: AppColors.primaryPill, shape: BoxShape.circle),
                  child: const Icon(Icons.photo_library_rounded, color: Colors.white, size: 20),
                ),
                title: Text(tr('Choose from Photo Gallery'), style: TextStyle(fontWeight: FontWeight.w600)),
                onTap: () async {
                  Navigator.pop(ctx);
                  final file = await pickAndCropImage(
                    context,
                    source: ImageSource.gallery,
                    cropShape: isPersonPhoto ? CropShape.circle : CropShape.rectangle,
                    title: isPersonPhoto ? tr('Crop Guest Face Photo') : tr('Crop Aadhaar Card'),
                  );
                  if (file != null) {
                    setState(() {
                      if (isPersonPhoto) {
                        _personPhotoFile = file;
                      } else {
                        _aadhaarPhotoFile = file;
                      }
                    });
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  final _fraudCheck = FraudCheck(SupabaseService.instance);

  /// Warns if a changed mobile number belongs to a guest that any owner reported.
  Future<bool> _passesFraudCheck() async {
    String digits(String v) => v.replaceAll(RegExp(r'\D'), '');
    if (digits(_mobileController.text) == digits(widget.guest.mobileNo)) return true;
    return _fraudCheck.passes(context, mobile: _mobileController.text, guestId: widget.guest.id);
  }

  Future<void> _saveChanges() async {
    if (!_formKey.currentState!.validate()) return;
    if (!await _passesFraudCheck() || !mounted) return;

    setState(() => _isSaving = true);

    try {
      final db = SupabaseService.instance;
      String personPhotoUrl = widget.guest.personPhoto;
      String? aadhaarPhotoUrl = widget.guest.aadhaarCardPhoto;

      if (_personPhotoFile != null) {
        try {
          personPhotoUrl = await db.uploadImage('person-photos', _personPhotoFile!);
        } catch (e) {
          personPhotoUrl = _personPhotoFile!.path;
        }
      }
      if (_aadhaarPhotoFile != null) {
        try {
          aadhaarPhotoUrl = await db.uploadImage('aadhaar-photos', _aadhaarPhotoFile!);
        } catch (e) {
          aadhaarPhotoUrl = _aadhaarPhotoFile!.path;
        }
      }

      final updatedGuest = Person(
        id: widget.guest.id,
        name: _nameController.text.trim(),
        mobileNo: _mobileController.text.trim(),
        aadhaarNo: widget.guest.aadhaarNo,
        fatherName: _fatherNameController.text.trim(),
        motherName: widget.guest.motherName,
        wifeName: widget.guest.wifeName,
        wifeMobileNo: widget.guest.wifeMobileNo,
        policeStationCircle: _policeController.text.trim(),
        aadhaarCardPhoto: aadhaarPhotoUrl,
        personPhoto: personPhotoUrl,
        address: _addressController.text.trim(),
        city: _cityController.text.trim(),
        state: _stateController.text.trim(),
        pincode: _pincodeController.text.trim(),
        dob: widget.guest.dob,
        isBlacklisted: widget.guest.isBlacklisted,
        blacklistReason: widget.guest.blacklistReason,
        blacklistedBy: widget.guest.blacklistedBy,
        blacklistedAt: widget.guest.blacklistedAt,
        createdByOwnerId: widget.guest.createdByOwnerId,
        createdAt: widget.guest.createdAt,
      );

      await db.updateGuest(updatedGuest);

      if (mounted) {
        ref.read(staysProvider.notifier).loadStays();
        ref.invalidate(guestStayHistoryProvider(widget.guest.id));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('Guest details updated successfully.'))),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('Failed to update guest details: {0}', [e])), backgroundColor: AppColors.alertRed),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  void _confirmDeleteGuest(BuildContext context) {
    if (widget.guest.isBlacklisted) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(styled(24, 14))),
          title: Row(
            children: [
              Icon(Icons.block_rounded, color: AppColors.alertRed, size: 28),
              SizedBox(width: 10),
              Expanded(
                child: Text(tr('Cannot Delete Blacklisted Guest'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20)),
              ),
            ],
          ),
          content: Text(
            tr('Guest "{0}" is currently blacklisted.\n\nA blacklisted guest profile cannot be deleted. If you need to delete this profile, you must first remove their blacklist status (un-blacklist) and then proceed with deletion.', [widget.guest.name]),
            style: const TextStyle(fontSize: 16, height: 1.4),
          ),
          actions: [
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryPill,
                foregroundColor: Colors.white,
                shape: buttonShape(),
              ),
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('OK'), style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(styled(24, 14))),
        title: Row(
          children: [
            Icon(Icons.delete_forever_rounded, color: AppColors.alertRed, size: 28),
            SizedBox(width: 10),
            Expanded(child: Text(tr('Delete Guest Profile?'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20))),
          ],
        ),
        content: Text(
          tr('Are you sure you want to delete "{0}"?\n\nThis will permanently delete this guest\'s identity record and remove all associated stay and payment ledger history. This action cannot be undone.', [widget.guest.name]),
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
              shape: buttonShape(),
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              setState(() => _isSaving = true);
              try {
                await ref.read(staysProvider.notifier).deleteGuest(widget.guest.id);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(tr('Guest profile "{0}" deleted successfully.', [widget.guest.name]))),
                  );
                  Navigator.of(context).popUntil((route) => route.isFirst);
                }
              } catch (e) {
                if (mounted) {
                  setState(() => _isSaving = false);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(tr('Failed to delete guest profile: {0}', [e])), backgroundColor: AppColors.alertRed),
                  );
                }
              }
            },
            child: Text(tr('Delete guest'), style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ReplicaHeaderScaffold(
      title: tr('Edit Guest Profile'),
      showBackButton: true,
      body: SingleChildScrollView(
        padding: EdgeInsets.all(styled(16, 12)),
        child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Identity Card Header
                Container(
                  padding: EdgeInsets.all(styled(18, 14)),
                  decoration: BoxDecoration(
                    color: AppColors.glassCard,
                    borderRadius: BorderRadius.circular(styled(24, 14)),
                    border: Border.all(color: AppColors.glassBorder),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.primaryPill.withOpacity(0.12),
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
                              widget.guest.name,
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              tr('Aadhaar: {0} (Verified ID)', [widget.guest.aadhaarNo]),
                              style: const TextStyle(fontSize: 14, color: AppColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: styled(20, 14)),

                // Photo Pickers Card
                Container(
                  padding: EdgeInsets.all(styled(20, 14)),
                  decoration: BoxDecoration(
                    color: AppColors.glassCard,
                    borderRadius: BorderRadius.circular(styled(24, 14)),
                    border: Border.all(color: AppColors.glassBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('Photos'),
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                              fontSize: 13.5,
                              color: AppColors.primaryPill,
                            ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Face Photo Card
                          Expanded(
                            child: Column(
                              children: [
                                GestureDetector(
                                  onTap: () => _pickImage(true),
                                  child: Container(
                                    height: 120,
                                    clipBehavior: Clip.antiAlias,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(color: AppColors.primaryPill.withOpacity(0.5)),
                                      color: Colors.white,
                                    ),
                                    child: _personPhotoFile != null
                                        ? Image.file(_personPhotoFile!, fit: BoxFit.cover, width: double.infinity)
                                        : (widget.guest.personPhoto.isNotEmpty)
                                            ? AppImageHelper.buildImage(widget.guest.personPhoto, fit: BoxFit.cover, width: double.infinity)
                                            : const Center(
                                                child: Icon(Icons.add_a_photo_outlined, size: 28, color: AppColors.primaryPill),
                                              ),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(tr('Face Photo (tap)'), style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                              ],
                            ),
                          ),
                          const SizedBox(width: 16),

                          // Aadhaar Photo Card
                          Expanded(
                            child: Column(
                              children: [
                                GestureDetector(
                                  onTap: () => _pickImage(false),
                                  child: Container(
                                    height: 120,
                                    clipBehavior: Clip.antiAlias,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(color: AppColors.primaryPill.withOpacity(0.5)),
                                      color: Colors.white,
                                    ),
                                    child: _aadhaarPhotoFile != null
                                        ? Image.file(_aadhaarPhotoFile!, fit: BoxFit.cover, width: double.infinity)
                                        : (widget.guest.aadhaarCardPhoto != null && widget.guest.aadhaarCardPhoto!.isNotEmpty)
                                            ? AppImageHelper.buildImage(widget.guest.aadhaarCardPhoto!, fit: BoxFit.cover, width: double.infinity)
                                            : const Center(
                                                child: Icon(Icons.add_photo_alternate_outlined, size: 28, color: AppColors.primaryPill),
                                              ),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(tr('Aadhaar Card (tap)'), style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                SizedBox(height: styled(20, 14)),

                // Main Details Form Card
                Container(
                  padding: EdgeInsets.all(styled(20, 14)),
                  decoration: BoxDecoration(
                    color: AppColors.glassCard,
                    borderRadius: BorderRadius.circular(styled(24, 14)),
                    border: Border.all(color: AppColors.glassBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('Personal details'),
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                              fontSize: 13.5,
                              color: AppColors.primaryPill,
                            ),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _nameController,
                        decoration: InputDecoration(labelText: tr('Full Name *'), prefixIcon: Icon(Icons.person_rounded)),
                        validator: (v) => v == null || v.trim().isEmpty ? tr('Required') : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _mobileController,
                        decoration: InputDecoration(labelText: tr('Mobile Number *'), prefixIcon: Icon(Icons.phone_rounded)),
                        keyboardType: TextInputType.phone,
                        onChanged: (v) {
                          if (v.replaceAll(RegExp(r'\D'), '').length == 10) _passesFraudCheck();
                        },
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return tr('Required');
                          final cleaned = v.trim().replaceAll(RegExp(r'\D'), '');
                          if (cleaned.length != 10) return tr('Must be a 10-digit mobile number');
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _fatherNameController,
                        decoration: InputDecoration(labelText: tr('Father\'s Name *'), prefixIcon: Icon(Icons.family_restroom_rounded)),
                        validator: (v) => v == null || v.trim().isEmpty ? tr('Required') : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _policeController,
                        decoration: InputDecoration(labelText: tr('Police Station Circle *'), prefixIcon: Icon(Icons.local_police_rounded)),
                        validator: (v) => v == null || v.trim().isEmpty ? tr('Required') : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _addressController,
                        decoration: InputDecoration(labelText: tr('Address *'), prefixIcon: Icon(Icons.location_on_rounded)),
                        validator: (v) => v == null || v.trim().isEmpty ? tr('Required') : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _cityController,
                        decoration: InputDecoration(labelText: tr('City *'), prefixIcon: Icon(Icons.location_city_rounded)),
                        validator: (v) => v == null || v.trim().isEmpty ? tr('Required') : null,
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        isExpanded: true,
                        value: indianStatesAndUTs.contains(_stateController.text) ? _stateController.text : null,
                        decoration: InputDecoration(labelText: tr('State *'), prefixIcon: Icon(Icons.map_rounded)),
                        items: indianStatesAndUTs
                            .map((s) => DropdownMenuItem(value: s, child: FitText(tr(s))))
                            .toList(),
                        onChanged: (val) {
                          if (val != null) setState(() => _stateController.text = val);
                        },
                        validator: (v) => _stateController.text.trim().isEmpty ? tr('Required') : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _pincodeController,
                        decoration: InputDecoration(labelText: tr('Pincode *'), prefixIcon: Icon(Icons.pin_drop_rounded)),
                        keyboardType: TextInputType.number,
                        validator: (v) => v == null || v.trim().isEmpty ? tr('Required') : null,
                      ),
                    ],
                  ),
                ),
                SizedBox(height: styled(24, 14)),

                // Save Action Button
                ConstrainedBox(
constraints: BoxConstraints(minHeight: styled(56, 44)),
child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryPill,
                      shape: buttonShape(),
                    ),
                    onPressed: _isSaving ? null : _saveChanges,
                    icon: _isSaving
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                        : const Icon(Icons.save_rounded, size: 20),
                    label: Text(
                      _isSaving ? tr('Saving...') : tr('Save changes'),
                      style: const TextStyle(fontWeight: FontWeight.bold, ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                ConstrainedBox(
constraints: BoxConstraints(minHeight: styled(56, 44)),
child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: widget.guest.isBlacklisted ? const Color(0xFF94A3B8) : AppColors.alertRed,
                      side: BorderSide(
                        color: widget.guest.isBlacklisted ? const Color(0xFFCBD5E1) : AppColors.alertRed,
                        width: 1.5,
                      ),
                      shape: buttonShape(),
                    ),
                    onPressed: _isSaving ? null : () => _confirmDeleteGuest(context),
                    icon: Icon(
                      widget.guest.isBlacklisted ? Icons.lock_outline_rounded : Icons.delete_outline_rounded,
                      size: 20,
                    ),
                    label: Text(
                      widget.guest.isBlacklisted ? tr('Cannot delete (blacklisted)') : tr('Delete guest'),
                      style: const TextStyle(fontWeight: FontWeight.bold, ),
                    ),
                  ),
                ),
                SizedBox(height: styled(24, 14)),
              ],
            ),
          ),
        ),
      );
    }
  }
