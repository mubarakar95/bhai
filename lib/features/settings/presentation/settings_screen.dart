import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/constants/colors.dart';
import '../../../core/models/models.dart';
import '../../../core/models/subscription_plan.dart';
import '../../../core/utils/image_helper.dart';
import '../../../core/utils/phone_helper.dart';
import '../../../core/providers/app_providers.dart';
import '../../language/presentation/language_options.dart';
import 'about_us_screen.dart';
import 'contact_us_screen.dart';
import '../../../core/widgets/replica_header_scaffold.dart';
import '../../../core/widgets/photo_crop_screen.dart';
import '../../plans/presentation/premium_plans_screen.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/constants/app_style.dart';
import '../../style/presentation/style_options.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({Key? key}) : super(key: key);

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _isSaving = false;

  Widget _buildAvatarWidget(Owner owner, double size) {
    final avatar = owner.avatarUrl;
    if (avatar != null && avatar.isNotEmpty) {
      return AppImageHelper.buildImage(
        avatar,
        fit: BoxFit.cover,
        width: size,
        height: size,
        placeholder: _buildInitialsAvatar(owner, size),
      );
    }
    return _buildInitialsAvatar(owner, size);
  }

  Widget _buildInitialsAvatar(Owner owner, double size) {
    final name = owner.fullName.trim();
    final initial = name.isNotEmpty ? name[0].toUpperCase() : 'O';
    return Container(
      width: size,
      height: size,
      color: AppColors.primaryPill,
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(
          color: Colors.white,
          fontSize: size * 0.45,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Future<void> _showAvatarPickerModal(BuildContext context, Owner owner) async {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                tr('Update Profile Avatar'),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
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
                    cropShape: CropShape.circle,
                    title: tr('Crop Profile Avatar'),
                  );
                  if (file != null) {
                    setState(() => _isSaving = true);
                    await ref.read(authProvider.notifier).uploadAndSetAvatar(file);
                    if (mounted) {
                      setState(() => _isSaving = false);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(tr('Profile picture updated successfully!'))),
                      );
                    }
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
                    cropShape: CropShape.circle,
                    title: tr('Crop Profile Avatar'),
                  );
                  if (file != null) {
                    setState(() => _isSaving = true);
                    await ref.read(authProvider.notifier).uploadAndSetAvatar(file);
                    if (mounted) {
                      setState(() => _isSaving = false);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(tr('Profile picture updated successfully!'))),
                      );
                    }
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showEditProfileDialog(BuildContext context, Owner owner) {
    final formKey = GlobalKey<FormState>();
    final isPlaceholder = PhoneHelper.isPlaceholderPhoneNumber(owner.mobileNo);
    final nameCtrl = TextEditingController(text: owner.fullName);
    final businessCtrl = TextEditingController(text: owner.businessName ?? '');
    final addressCtrl = TextEditingController(text: owner.businessAddress ?? '');
    final mobileCtrl = TextEditingController(
      text: isPlaceholder ? '' : PhoneHelper.cleanPhoneNumber(owner.mobileNo),
    );

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
            left: 20,
            right: 20,
            top: 12,
          ),
          child: SafeArea(
            top: false,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade300,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(child: Text(
                          tr('Edit Owner Profile'),
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textMain,
                          ),
                        )),
                        IconButton(
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: nameCtrl,
                      decoration: InputDecoration(labelText: tr('Full Name *')),
                      validator: (v) => v == null || v.trim().isEmpty ? tr('Required') : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: businessCtrl,
                      decoration: InputDecoration(labelText: tr('Business / PG Name')),
                    ),
                    const SizedBox(height: 16),
                    // Address label & cursor navigation toolbar
                    Row(
                      children: [
                        Expanded(child: Text(
                          tr('Business / Official Address'),
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textSecondary,
                          ),
                        )),
                        // Move cursor left
                        IconButton(
                          icon: const Icon(Icons.arrow_left_rounded, size: 26, color: AppColors.primary),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                          tooltip: tr('Move cursor left'),
                          onPressed: () {
                            final sel = addressCtrl.selection;
                            if (sel.isValid && sel.baseOffset > 0) {
                              final newPos = sel.baseOffset - 1;
                              addressCtrl.selection = TextSelection.collapsed(offset: newPos);
                            } else if (!sel.isValid && addressCtrl.text.isNotEmpty) {
                              addressCtrl.selection = TextSelection.collapsed(offset: addressCtrl.text.length - 1);
                            }
                          },
                        ),
                        // Move cursor right
                        IconButton(
                          icon: const Icon(Icons.arrow_right_rounded, size: 26, color: AppColors.primary),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                          tooltip: tr('Move cursor right'),
                          onPressed: () {
                            final sel = addressCtrl.selection;
                            if (sel.isValid && sel.baseOffset < addressCtrl.text.length) {
                              final newPos = sel.baseOffset + 1;
                              addressCtrl.selection = TextSelection.collapsed(offset: newPos);
                            } else if (!sel.isValid && addressCtrl.text.isNotEmpty) {
                              addressCtrl.selection = TextSelection.collapsed(offset: addressCtrl.text.length);
                            }
                          },
                        ),
                        if (addressCtrl.text.isNotEmpty)
                          IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 18, color: AppColors.textSecondary),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                            tooltip: tr('Clear address'),
                            onPressed: () {
                              addressCtrl.clear();
                              setSheetState(() {});
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    TextFormField(
                      controller: addressCtrl,
                      minLines: 3,
                      maxLines: 5,
                      keyboardType: TextInputType.multiline,
                      textInputAction: TextInputAction.newline,
                      style: const TextStyle(fontSize: 17, height: 1.45),
                      onChanged: (_) => setSheetState(() {}),
                      decoration: InputDecoration(
                        hintText: tr('Building/House, Street, Locality\nDistrict, State & PIN Code'),
                        hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 15),
                        alignLabelWithHint: true,
                        contentPadding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: AppColors.glassBorder),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: AppColors.glassBorder),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
                        ),
                        helperText: tr('Appears in PDF police reports and receipts'),
                        helperStyle: const TextStyle(fontSize: 13.5, color: AppColors.textMuted),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: mobileCtrl,
                      decoration: InputDecoration(
                        labelText: tr('Mobile Number *'),
                        hintText: '9876543210',
                        prefixText: '+91 ',
                        helperText: isPlaceholder ? tr('Please enter your actual 10-digit mobile') : null,
                        helperStyle: const TextStyle(color: Color(0xFFD97706)),
                      ),
                      keyboardType: TextInputType.phone,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(10),
                      ],
                      validator: PhoneHelper.validateMobileNumber,
                    ),
                    SizedBox(height: styled(20, 14)),
                    Row(
                      children: [
                        Expanded(
                          child: TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.symmetric(vertical: styled(14, 10)),
                            ),
                            child: Text(tr('Cancel')),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () async {
                              if (!formKey.currentState!.validate()) return;
                              Navigator.pop(ctx);
                              setState(() => _isSaving = true);
                              final cleanMobile = PhoneHelper.cleanPhoneNumber(mobileCtrl.text.trim());
                              final error = await ref.read(authProvider.notifier).updateProfile(
                                fullName: nameCtrl.text.trim(),
                                businessName: businessCtrl.text.trim(),
                                businessAddress: addressCtrl.text.trim().isEmpty ? null : addressCtrl.text.trim(),
                                mobileNo: cleanMobile,
                              );
                              if (mounted && context.mounted) {
                                setState(() => _isSaving = false);
                                if (error != null) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(tr('Failed to update: {0}', [error])), backgroundColor: AppColors.alertRed),
                                  );
                                } else {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(tr('Owner profile details updated!'))),
                                  );
                                }
                              }
                            },
                            style: ElevatedButton.styleFrom(
                              padding: EdgeInsets.symmetric(vertical: styled(14, 10)),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            child: Text(tr('Save')),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Always shows the English word "Language" too, so someone who picked a
  /// language they can't read finds the way back.
  Widget _buildLanguageCard(BuildContext context) {
    final title = tr('Language');
    return _buildChoiceCard(
      context,
      icon: Icons.language_rounded,
      title: title == 'Language' ? title : '$title / Language',
      chosen: currentLanguage.nativeName,
      onTap: () => showLanguageSheet(context, ref),
    );
  }

  Widget _buildStyleCard(BuildContext context) => _buildChoiceCard(
        context,
        icon: Icons.palette_rounded,
        title: tr('App style'),
        chosen: styleName(currentStyle),
        onTap: () => showStyleSheet(context, ref),
      );

  /// Card for one setting: its name, what is chosen now, and a tap to change it.
  Widget _buildChoiceCard(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String chosen,
    required VoidCallback onTap,
  }) {
    final textTheme = Theme.of(context).textTheme;
    return Material(
      color: AppColors.glassCard,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(styled(28, 14)),
        side: const BorderSide(color: AppColors.glassBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.all(styled(20, 14)),
          child: Row(
            children: [
              CircleAvatar(
                radius: styled(26, 20),
                backgroundColor: AppColors.gradientStart,
                child: Icon(icon, color: AppColors.primary, size: styled(30, 22)),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
                    ),
                    Text(chosen, style: styled(textTheme.headlineSmall, textTheme.titleMedium)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary, size: 30),
            ],
          ),
        ),
      ),
    );
  }

  void _showSyncResult(ScaffoldMessengerState messenger, int synced) {
    final waiting = dbService.pendingSyncCount;
    final refused = dbService.rejectedSyncItems.length;
    final String message;
    if (waiting > 0) {
      message = tr('{0} change(s) are still waiting. Please check your internet and try again.', [waiting]);
    } else if (refused > 0) {
      message = tr('{0} change(s) could not be saved to the cloud.', [refused]);
    } else if (synced > 0) {
      message = tr('{0} change(s) saved to the cloud.', [synced]);
    } else {
      message = tr('Everything is already saved to the cloud.');
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(fontSize: 16)),
        backgroundColor: waiting > 0 || refused > 0 ? AppColors.alertRed : AppColors.verifiedGreen,
      ),
    );
  }

  /// "2 payments, 1 room" for the changes the server refused.
  String _describeRejectedChanges() {
    const names = {
      'properties': ('1 property', '{0} properties'),
      'rooms': ('1 room', '{0} rooms'),
      'persons': ('1 guest', '{0} guests'),
      'stays': ('1 stay', '{0} stays'),
      'payments': ('1 payment', '{0} payments'),
    };
    final counts = <String, int>{};
    for (final item in dbService.rejectedSyncItems) {
      final table = item['table'] as String;
      counts[table] = (counts[table] ?? 0) + 1;
    }
    return counts.entries.map((e) {
      final name = names[e.key] ?? ('1 other change', '{0} other changes');
      return e.value == 1 ? tr(name.$1) : tr(name.$2, [e.value]);
    }).join(', ');
  }

  Future<bool> _confirmLosingRejectedChanges(
      BuildContext context, String consequence, String confirmLabel) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(styled(24, 14))),
        title: Text(tr('Some changes are not saved'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        content: Text(
          '${tr('Not saved to the cloud: {0}.', [_describeRejectedChanges()])}\n\n$consequence',
          style: const TextStyle(fontSize: 17),
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: AppColors.alertRed,
              minimumSize: Size(0, styled(48, 42)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(confirmLabel, style: const TextStyle(fontSize: 16)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(minimumSize: Size(0, styled(48, 42))),
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr('GO BACK'), style: const TextStyle(fontSize: 16)),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  Future<bool> _confirmFreeSignOut(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(styled(24, 14))),
        title: Text(tr('Sign out?'), style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
        content: Text(
          tr('Your records stay on this phone. Sign in again on this phone to see them. Do not delete the app, or they will be lost.'),
          style: const TextStyle(fontSize: 17, height: 1.4),
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(minimumSize: Size(0, styled(48, 42))),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('Log out'), style: const TextStyle(fontSize: 16)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(minimumSize: Size(0, styled(48, 42))),
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr('GO BACK'), style: const TextStyle(fontSize: 16)),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  Widget _buildRejectedChangesNotice(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(styled(16, 12)),
      decoration: BoxDecoration(
        color: AppColors.alertRed.withOpacity(0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.alertRed),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr('Some changes were not saved to the cloud'),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.alertRed),
          ),
          const SizedBox(height: 6),
          Text(
            tr('{0}. Tap TRY AGAIN. If it keeps failing, enter them again and then tap REMOVE.', [_describeRejectedChanges()]),
            style: const TextStyle(fontSize: 16, color: AppColors.textMain, height: 1.4),
          ),
          const SizedBox(height: 12),
          ElevatedButton(
            style: ElevatedButton.styleFrom(minimumSize: Size.fromHeight(styled(48, 44))),
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              final synced = await dbService.retryRejectedSync();
              if (!mounted) return;
              setState(() {});
              _showSyncResult(messenger, synced);
            },
            child: Text(tr('TRY AGAIN'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(height: 8),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: AppColors.alertRed,
              minimumSize: Size.fromHeight(styled(48, 44)),
            ),
            onPressed: () async {
              if (!await _confirmLosingRejectedChanges(
                  context, tr('If you remove them, they cannot be brought back.'), tr('REMOVE'))) {
                return;
              }
              await dbService.discardRejectedSync();
              if (mounted) setState(() {});
            },
            child: Text(tr('REMOVE'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildCloudSyncAndBackupCard(BuildContext context, Owner owner) {
    final isCloudSyncSupported = !SubscriptionPlanConfig.isFreeTier(owner);
    final pendingCount = dbService.pendingSyncCount;

    return Container(
      padding: EdgeInsets.all(styled(20, 14)),
      decoration: BoxDecoration(
        color: AppColors.glassCard,
        borderRadius: BorderRadius.circular(styled(28, 14)),
        border: Border.all(color: AppColors.glassBorder),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F000000),
            blurRadius: 16,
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
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: (isCloudSyncSupported
                          ? const Color(0xFF10B981)
                          : const Color(0xFF64748B))
                      .withOpacity(0.15),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(
                  isCloudSyncSupported
                      ? Icons.cloud_done_rounded
                      : Icons.cloud_off_rounded,
                  color: isCloudSyncSupported
                      ? const Color(0xFF059669)
                      : const Color(0xFF64748B),
                  size: 24,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isCloudSyncSupported
                          ? tr('Cloud Sync Engine')
                          : tr('Offline Device Storage'),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textMain,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isCloudSyncSupported
                          ? (pendingCount > 0
                              ? tr('{0} changes queued for cloud sync', [pendingCount])
                              : tr('All data saved locally & synced to Cloud (Auto-syncs every 3 mins)'))
                          : tr('Saved only on this phone'),
                      style: TextStyle(
                        fontSize: 14,
                        color: isCloudSyncSupported && pendingCount > 0
                            ? AppColors.alertRed
                            : AppColors.textSecondary,
                        fontWeight: isCloudSyncSupported && pendingCount > 0
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                    const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: isCloudSyncSupported
                      ? (pendingCount > 0
                          ? const Color(0xFFFEE2E2)
                          : const Color(0xFFD1FAE5))
                      : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  isCloudSyncSupported
                      ? (pendingCount > 0 ? tr('QUEUED') : tr('ACTIVE'))
                      : tr('OFFLINE'),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: isCloudSyncSupported
                        ? (pendingCount > 0
                            ? AppColors.alertRed
                            : const Color(0xFF065F46))
                        : const Color(0xFF475569),
                  ),
                ),
              ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            isCloudSyncSupported
                ? tr('Bhai App caches all properties, rooms, guests and payments directly on your device. Database reads and writes are reduced by up to 90% for lightning-fast offline operation. Changes automatically sync to Cloud in the background.')
                : tr('Your records are only on this phone. Use "Save backup" to keep a copy, and "Load backup" to bring it back. Photos are not in the backup. Premium saves everything online by itself.'),
            style: const TextStyle(fontSize: 14, color: AppColors.textSecondary, height: 1.4),
          ),
          const SizedBox(height: 14),

          if (SubscriptionPlanConfig.hasPlans)
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryPill,
                foregroundColor: Colors.white,
                minimumSize: Size.fromHeight(styled(52, 44)),
              ),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const PremiumPlansScreen()),
              ),
              icon: const Icon(Icons.workspace_premium_rounded, size: 24),
              label: Text(
                tr('See Premium plans'),
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
            ),
          if (isCloudSyncSupported)
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  tr('PDFs without our logo'),
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  tr('Hide the Bhai App logo on your reports.'),
                  style: const TextStyle(fontSize: 15, color: AppColors.textSecondary),
                ),
                value: ref.watch(hidePdfLogoProvider),
                onChanged: (hide) => ref.read(hidePdfLogoProvider.notifier).set(hide),
              ),
            ),
          const SizedBox(height: 10),

          if (isCloudSyncSupported)
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(tr('Syncing local data with Cloud...')),
                      duration: Duration(seconds: 1),
                    ),
                  );
                  final synced = await dbService.syncPendingData();
                  if (context.mounted) {
                    setState(() {});
                    _showSyncResult(messenger, synced);
                  }
                },
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: AppColors.primaryPill),
                  foregroundColor: AppColors.primaryPill,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                icon: const Icon(Icons.sync_rounded, size: 18),
                label: Text(
                  tr('Sync now with cloud'),
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
              ),
            ),

          if (isCloudSyncSupported) const SizedBox(height: 10),

          if (dbService.rejectedSyncItems.isNotEmpty) ...[
            _buildRejectedChangesNotice(context),
            const SizedBox(height: 14),
          ],

          // Export & Import Offline Backup Buttons
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              OutlinedButton.icon(
                  onPressed: () async {
                    try {
                      final jsonStr = await dbService.exportOfflineData();
                      final tempDir = await getTemporaryDirectory();
                      final file = File(
                          '${tempDir.path}/bhai_app_backup_${DateTime.now().millisecondsSinceEpoch}.json');
                      await file.writeAsString(jsonStr);

                      await Share.shareXFiles(
                        [XFile(file.path)],
                        subject: 'Bhai App Offline Data Backup',
                        text: tr('Bhai App Offline Data Backup ({0})', [trDate('dd-MMM-yyyy', DateTime.now())]),
                      );
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(tr('Failed to export backup: {0}', [e])),
                            backgroundColor: AppColors.alertRed,
                          ),
                        );
                      }
                    }
                  },
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(
                      color: isCloudSyncSupported
                          ? const Color(0xFFCBD5E1)
                          : AppColors.primaryPill,
                    ),
                    foregroundColor: isCloudSyncSupported
                        ? AppColors.textMain
                        : AppColors.primaryPill,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                  ),
                  icon: const Icon(Icons.file_upload_outlined, size: 18),
                  label: Text(
                    tr('Save backup'),
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                  onPressed: () async {
                    try {
                      final pickedFiles = await FilePicker.pickFiles(
                        type: FileType.custom,
                        allowedExtensions: ['json'],
                      );
                      if (pickedFiles.isNotEmpty && pickedFiles.first.path != null) {
                        final file = File(pickedFiles.first.path!);
                        final content = await file.readAsString();
                        final stats = await dbService.importOfflineData(content);

                        // Refresh providers
                        ref.invalidate(propertiesProvider);
                        ref.invalidate(staysProvider);
                        ref.invalidate(roomsProvider);
                        ref.invalidate(paymentsProvider);
                        ref.invalidate(billingSummaryProvider);

                        if (context.mounted) {
                          setState(() {});
                          final restored = stats.properties +
                              stats.rooms +
                              stats.guests +
                              stats.stays +
                              stats.payments;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              duration: const Duration(seconds: 8),
                              content: Text(
                                restored == 0
                                    ? tr('Everything in this backup is already in the app.')
                                    : !isCloudSyncSupported
                                        ? tr('Backup loaded. {0} records were added to this phone.', [restored])
                                        : tr('Restored {0} properties, {1} rooms, {2} guests, {3} stays and {4} payments. They are now being saved to the cloud. Please keep the app open.', [stats.properties, stats.rooms, stats.guests, stats.stays, stats.payments]),
                                style: const TextStyle(fontSize: 16),
                              ),
                              backgroundColor: AppColors.verifiedGreen,
                            ),
                          );
                        }
                      }
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              e is FormatException
                                  ? tr('This file is not a Bhai App backup.')
                                  : e.toString().replaceFirst('Exception: ', ''),
                              style: const TextStyle(fontSize: 16),
                            ),
                            backgroundColor: AppColors.alertRed,
                          ),
                        );
                      }
                    }
                  },
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(
                      color: isCloudSyncSupported
                          ? const Color(0xFFCBD5E1)
                          : AppColors.primaryPill,
                    ),
                    foregroundColor: isCloudSyncSupported
                        ? AppColors.textMain
                        : AppColors.primaryPill,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                  ),
                  icon: const Icon(Icons.file_download_outlined, size: 18),
                  label: Text(
                    tr('Load backup'),
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ownerState = ref.watch(authProvider);

    return ReplicaHeaderScaffold(
      title: tr('Settings'),
      body: SingleChildScrollView(
        child: Padding(
          padding: EdgeInsets.all(styled(16, 12)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_isSaving) const LinearProgressIndicator(color: AppColors.primaryPill),

              // Owner Profile Card
              ownerState.when(
                data: (owner) {
                  if (owner == null) return const SizedBox();
                  final isPaid = SubscriptionPlanConfig.isPaidPlanActive(owner);
                  final isOwnerPremium = !SubscriptionPlanConfig.isFreeTier(owner);
                  final planBadgeLabel = isPaid
                      ? (owner.planExpiresAt != null
                          ? tr('PREMIUM • Till {0}', [trDate('dd MMM yyyy', owner.planExpiresAt!.toLocal())])
                          : tr('PREMIUM'))
                      : tr('FREE PLAN');

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: EdgeInsets.all(styled(20, 14)),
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
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                // Avatar with Camera Overlay
                                GestureDetector(
                                  onTap: () => _showAvatarPickerModal(context, owner),
                                  child: Stack(
                                    children: [
                                      Container(
                                        width: 60,
                                        height: 60,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          border: Border.all(color: AppColors.primaryPill, width: 2),
                                          boxShadow: const [
                                            BoxShadow(
                                              color: Color(0x1F000000),
                                              blurRadius: 8,
                                              offset: Offset(0, 2),
                                            ),
                                          ],
                                        ),
                                        child: ClipOval(
                                          child: _buildAvatarWidget(owner, 60),
                                        ),
                                      ),
                                      Positioned(
                                        bottom: 0,
                                        right: 0,
                                        child: Container(
                                          padding: const EdgeInsets.all(4),
                                          decoration: const BoxDecoration(
                                            color: AppColors.primaryPill,
                                            shape: BoxShape.circle,
                                          ),
                                          child: const Icon(
                                            Icons.camera_alt_rounded,
                                            size: 17,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        owner.fullName,
                                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 19,
                                            ),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        owner.businessName ?? tr('Personal Ledger'),
                                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                              color: AppColors.textSecondary,
                                            ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      if (owner.businessAddress != null && owner.businessAddress!.isNotEmpty) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          owner.businessAddress!,
                                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                                color: AppColors.textMuted,
                                                fontSize: 13.5,
                                              ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                      if (SubscriptionPlanConfig.hasPlans) ...[
                                        const SizedBox(height: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: isOwnerPremium ? const Color(0xFFFEF3C7) : AppColors.verifiedBg,
                                            borderRadius: BorderRadius.circular(10),
                                            border: Border.all(
                                              color: isOwnerPremium ? const Color(0xFFF59E0B) : AppColors.verifiedGreen,
                                              width: 0.8,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              if (isOwnerPremium) ...[
                                                const Icon(Icons.workspace_premium_rounded, size: 15, color: Color(0xFFB45309)),
                                                const SizedBox(width: 4),
                                              ],
                                              Flexible(
                                                child: Text(
                                                  planBadgeLabel,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: isOwnerPremium ? const Color(0xFFB45309) : AppColors.verifiedGreen,
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w800,
                                                    ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                IconButton(
                                  onPressed: () => _showEditProfileDialog(context, owner),
                                  icon: const Icon(Icons.edit_note_rounded, color: AppColors.primaryPill, size: 26),
                                  tooltip: tr('Edit Profile Info'),
                                ),
                              ],
                            ),
                            const Divider(height: 24, color: AppColors.glassBorder),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Builder(
                                  builder: (context) {
                                    final isPlaceholder = PhoneHelper.isPlaceholderPhoneNumber(owner.mobileNo);
                                    return Row(
                                      children: [
                                        Icon(
                                          isPlaceholder ? Icons.warning_amber_rounded : Icons.phone_rounded,
                                          size: 18,
                                          color: isPlaceholder ? const Color(0xFFD97706) : AppColors.primaryPill,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            isPlaceholder
                                                ? tr('Action required: Update mobile')
                                                : PhoneHelper.formatDisplayPhone(owner.mobileNo),
                                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                                  fontWeight: FontWeight.w600,
                                                  color: isPlaceholder ? const Color(0xFFD97706) : AppColors.textMain,
                                                ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        if (isPlaceholder)
                                          GestureDetector(
                                            onTap: () => _showEditProfileDialog(context, owner),
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFFEF3C7),
                                                borderRadius: BorderRadius.circular(8),
                                                border: Border.all(color: const Color(0xFFFDE68A)),
                                              ),
                                              child: Text(
                                                tr('Update'),
                                                style: TextStyle(
                                                  color: Color(0xFF92400E),
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    );
                                  },
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    const Icon(Icons.email_rounded, size: 18, color: AppColors.primaryPill),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        owner.email,
                                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                              color: AppColors.textSecondary,
                                            ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: styled(20, 14)),
                      _buildLanguageCard(context),
                      SizedBox(height: styled(20, 14)),
                      _buildStyleCard(context),
                      SizedBox(height: styled(20, 14)),
                      _buildCloudSyncAndBackupCard(context, owner),
                    ],
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, s) => Text(tr('Error loading profile: {0}', [e])),
              ),
              SizedBox(height: styled(24, 14)),

              // Font Size Customization Card
              Container(
                padding: EdgeInsets.all(styled(20, 14)),
                decoration: BoxDecoration(
                  color: AppColors.glassCard,
                  borderRadius: BorderRadius.circular(styled(28, 14)),
                  border: Border.all(color: AppColors.glassBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('Text size'),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      tr('Choose the size that is easy for you to read.'),
                      style: TextStyle(fontSize: 15, color: AppColors.textSecondary),
                    ),
                    const SizedBox(height: 14),
                    Consumer(
                      builder: (context, ref, child) {
                        final currentScale = ref.watch(textScaleFactorProvider);
                        final options = [
                          {'label': tr('Small'), 'value': 0.85},
                          {'label': tr('Medium'), 'value': 1.0},
                          {'label': tr('Large'), 'value': 1.15},
                          {'label': tr('Extra large'), 'value': 1.3},
                        ];

                        return Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: AppColors.neutralPill,
                            borderRadius: BorderRadius.circular(styled(24, 14)),
                            border: Border.all(color: AppColors.glassBorder),
                          ),
                          // Two per row, so long words stay big enough to read.
                          child: LayoutBuilder(builder: (context, box) => Wrap(
                            children: options.map((opt) {
                              final val = opt['value'] as double;
                              final label = opt['label'] as String;
                              final isSelected = (currentScale - val).abs() < 0.05;

                              return SizedBox(
                                width: box.maxWidth / 2,
                                child: GestureDetector(
                                  onTap: () {
                                    ref.read(textScaleFactorProvider.notifier).setScale(val);
                                  },
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 200),
                                    padding: const EdgeInsets.symmetric(vertical: 10),
                                    decoration: BoxDecoration(
                                      color: isSelected ? AppColors.primaryPill : Colors.transparent,
                                      borderRadius: BorderRadius.circular(styled(20, 14)),
                                    ),
                                    child: Center(
                                      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          label,
                                          maxLines: 1,
                                          style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                                            color: isSelected ? Colors.white : AppColors.textMain,
                                          )),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          )),
                        );
                      },
                    ),
                  ],
                ),
              ),
              SizedBox(height: styled(24, 14)),

              // Info & Navigation Cards
              Text(
                tr('Help and information'),
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Container(
                decoration: BoxDecoration(
                  color: AppColors.glassCard,
                  borderRadius: BorderRadius.circular(styled(28, 14)),
                  border: Border.all(color: AppColors.glassBorder),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(styled(28, 14)),
                  child: Material(
                    type: MaterialType.transparency,
                    child: Column(
                      children: [
                      ListTile(
                        leading: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: const BoxDecoration(
                            color: AppColors.neutralPill,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.info_outline_rounded, color: AppColors.textMain),
                        ),
                        title: Text(tr('About Us'), style: TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text(tr('What this app does')),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (context) => const AboutUsScreen()),
                          );
                        },
                      ),
                      const Divider(height: 1, color: AppColors.glassBorder),
                      ListTile(
                        leading: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: const BoxDecoration(
                            color: AppColors.neutralPill,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.support_agent_rounded, color: AppColors.textMain),
                        ),
                        title: Text(tr('Contact Us'), style: TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text(tr('Mubarak Technologies, Kollam, Kerala, India')),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (context) => const ContactUsScreen()),
                          );
                        },
                      ),
                      const Divider(height: 1, color: AppColors.glassBorder),
                      ListTile(
                        leading: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: const BoxDecoration(
                            color: AppColors.neutralPill,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.privacy_tip_outlined, color: AppColors.textMain),
                        ),
                        title: Text(tr('Privacy Policy'), style: TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text(tr('How your data is kept safe')),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => _showPrivacyPolicyDialog(context),
                      ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 32),

              // Logout & Account Deletion Actions
              Center(
                child: Column(
                  children: [
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.textSecondary,
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                      ),
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        if (dbService.rejectedSyncItems.isNotEmpty &&
                            !await _confirmLosingRejectedChanges(
                              context,
                              tr('If you sign out now, they will be lost.'),
                              tr('SIGN OUT ANYWAY'),
                            )) {
                          return;
                        }
                        if (SubscriptionPlanConfig.isFreeTier(ref.read(authProvider).value)) {
                          if (!context.mounted || !await _confirmFreeSignOut(context)) return;
                        }
                        try {
                          await ref.read(authProvider.notifier).logout();
                        } catch (e) {
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text(e.toString().replaceFirst('Exception: ', '')),
                              backgroundColor: AppColors.alertRed,
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.logout_rounded),
                      label: Text(tr('Log out'), style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                    const SizedBox(height: 8),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.alertRed,
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                      ),
                      onPressed: () => _showDeleteAccountDialog(context),
                      icon: const Icon(Icons.delete_forever_rounded, size: 20),
                      label: Text(tr('Delete Account & All Data'), style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }

  void _showPrivacyPolicyDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(styled(24, 14))),
        title: Row(
          children: [
            Icon(Icons.shield_rounded, color: AppColors.primary, size: 28),
            SizedBox(width: 10),
            Expanded(child: Text(tr('Privacy Policy'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20))),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  tr('Bhai App Privacy & Data Protection Policy'),
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
                ),
                SizedBox(height: 8),
                Text(
                  tr('Last Updated: October 2026\nOperated by Mubarak Technologies (Kollam, Kerala, India).\n'),
                  style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
                ),
                Text(
                  tr('1. Information We Collect\n'
                  '• Account Info: Name, mobile number, business/camp name, and email address.\n'
                  '• Property & Rental Records: Room identifiers, tariffs, and check-in/out records.\n'
                  '• Tenant Identity Data: Tenant names, contact numbers, Aadhaar details, emergency contacts, and photos collected strictly for mandatory local police reporting and tenant verification.\n'),
                  style: TextStyle(fontSize: 15, height: 1.4),
                ),
                Text(
                  tr('2. Camera & Photo Permissions\n'
                  'Camera and Photo Library permissions are used exclusively to allow property managers to photograph tenant physical ID proofs, capture facial identity photos for police verification reports, and upload property images.\n'),
                  style: TextStyle(fontSize: 15, height: 1.4),
                ),
                Text(
                  tr('3. Data Protection & Security\n'
                  'All data in transit is encrypted using industry-standard TLS 1.3 / HTTPS. Cloud databases enforce strict Row Level Security (RLS) ensuring property owners can only access records they have created.\n'),
                  style: TextStyle(fontSize: 15, height: 1.4),
                ),
                Text(
                  tr('4. Tenant & Owner Rights\n'
                  'Camp owners have full authority to modify, export (as official PDF), or delete any guest profile, stay record, or ledger entry at any time.\n'),
                  style: TextStyle(fontSize: 15, height: 1.4),
                ),
                Text(
                  tr('5. Account & Data Deletion\n'
                  'You may delete your account and all associated data at any time via the "Delete Account & All Data" button in Settings. Upon confirmation, all properties, rooms, tenant logs, and payment records are immediately and permanently wiped.\n'),
                  style: TextStyle(fontSize: 15, height: 1.4),
                ),
                Text(
                  tr('6. Contact Information\n'
                  'For privacy inquiries or compliance questions, contact us via the Contact Us screen or at privacy@mubaraktech.com.'),
                  style: TextStyle(fontSize: 15, height: 1.4),
                ),
              ],
            ),
          ),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryPill,
              shape: buttonShape(),
            ),
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('I understand')),
          ),
        ],
      ),
    );
  }

  void _showDeleteAccountDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(styled(24, 14))),
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: AppColors.alertRed, size: 28),
            SizedBox(width: 10),
            Expanded(child: Text(tr('Delete Account?'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20))),
          ],
        ),
        content: Text(
          tr('Are you sure you want to delete your account?\n\n'
          '⚠️ This action is irreversible. All your registered properties, rooms, tenant check-in records, payment ledgers, and identity proofs will be permanently erased from both our Cloud database and this device.\n\n'
          'Complies with Google Play & Apple App Store account deletion requirements.'),
          style: TextStyle(fontSize: 16, height: 1.4),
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
                await ref.read(authProvider.notifier).deleteAccount();
              } catch (e) {
                if (mounted) {
                  setState(() => _isSaving = false);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(tr('Failed to delete account: {0}', [e])),
                      backgroundColor: AppColors.alertRed,
                    ),
                  );
                }
              }
            },
            child: Text(tr('Delete forever'), style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}
