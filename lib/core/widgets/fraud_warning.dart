import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../constants/app_style.dart';
import '../constants/colors.dart';
import '../l10n/app_language.dart';
import '../models/models.dart';
import '../services/supabase_service.dart';
import '../utils/image_helper.dart';

/// Warns about a guest that any owner has reported, as soon as their Aadhaar or mobile
/// number is entered. Keep one for each form, so the same warning is not shown again
/// after the owner chose to continue.
class FraudCheck {
  FraudCheck(this._db);

  final SupabaseService _db;
  final Set<String> _accepted = {};
  Future<bool>? _running;

  /// False if there is a report and the owner chose to stop. Numbers that are not complete
  /// yet are left out. [guestId] is the guest being edited, who needs no warning.
  Future<bool> passes(
    BuildContext context, {
    String aadhaar = '',
    String mobile = '',
    String guestId = '',
    VoidCallback? onNotChecked,
  }) async {
    // One warning at a time, also when the next button is pressed while typing is checked.
    while (_running != null) {
      await _running;
    }
    if (!context.mounted) return false;
    final run = _check(context, _complete(aadhaar, 12), _complete(mobile, 10), guestId, onNotChecked);
    _running = run;
    try {
      return await run;
    } finally {
      _running = null;
    }
  }

  static String _complete(String number, int length) {
    final digits = number.replaceAll(RegExp(r'\D'), '');
    return digits.length == length ? digits : '';
  }

  Future<bool> _check(BuildContext context, String aadhaar, String mobile, String guestId,
      VoidCallback? onNotChecked) async {
    final reported =
        await _db.checkIfBlacklisted(aadhaar: aadhaar, mobile: mobile, onNotChecked: onNotChecked);
    if (reported == null || reported.id == guestId || _accepted.contains(reported.id)) return true;
    if (!context.mounted) return false;
    final goOn = await showFraudWarning(context, _db, reported, aadhaar: aadhaar);
    if (goOn) _accepted.add(reported.id);
    return goOn;
  }
}

/// Shows who was reported, why and by whom. Returns true if the owner wants to continue.
/// With [addedGuest], the guest was already added while there was no internet, so there is
/// nothing to stop any more.
Future<bool> showFraudWarning(
  BuildContext context,
  SupabaseService db,
  Person reported, {
  required String aadhaar,
  Person? addedGuest,
}) async {
  final sameAadhaar = aadhaar.isNotEmpty && reported.aadhaarNo == aadhaar;
  final reporterId = reported.blacklistedBy ?? '';
  final reporter = reporterId.isEmpty ? Future<Owner?>.value() : db.getOwnerById(reporterId);
  final goOn = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(styled(24, 14))),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      icon: const Icon(Icons.gpp_bad_rounded, color: AppColors.alertRed, size: 56),
      title: Text(
        tr('Be careful! This guest was reported'),
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppColors.alertRed),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (addedGuest != null) ...[
              Text(
                tr('You added {0} when there was no internet. We have checked now.', [addedGuest.name]),
                style: const TextStyle(fontSize: 17, height: 1.4),
              ),
              const SizedBox(height: 14),
            ],
            Row(children: [
              CircleAvatar(
                radius: 34,
                backgroundColor: AppColors.alertBg,
                backgroundImage: AppImageHelper.getImageProvider(reported.personPhoto),
                child: AppImageHelper.getImageProvider(reported.personPhoto) == null
                    ? const Icon(Icons.person_rounded, size: 36, color: AppColors.alertRed)
                    : null,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(reported.name,
                    style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
              ),
            ]),
            const SizedBox(height: 14),
            Text(
              sameAadhaar
                  ? tr('The Aadhaar number is the same.')
                  : tr('The mobile number is the same. It may be another person, so check the photo and Aadhaar.'),
              style: const TextStyle(fontSize: 18, height: 1.4, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: AppColors.alertBg, borderRadius: BorderRadius.circular(16)),
              child: Text(
                tr('Reason: {0}', [
                  (reported.blacklistReason ?? '').trim().isEmpty
                      ? tr('Violation of conduct standards / unpaid dues')
                      : reported.blacklistReason,
                ]),
                style: const TextStyle(fontSize: 18, height: 1.4, fontWeight: FontWeight.bold),
              ),
            ),
            FutureBuilder<Owner?>(
              future: reporter,
              builder: (context, snapshot) {
                final owner = snapshot.data;
                if (owner == null) return const SizedBox.shrink();
                final isMe = owner.id == db.currentOwnerId;
                return Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(
                      isMe ? tr('You reported this guest.') : tr('Reported by {0}', [owner.fullName]),
                      style: const TextStyle(fontSize: 17),
                    ),
                    if (!isMe && owner.mobileNo.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(minimumSize: Size.fromHeight(styled(52, 44))),
                        onPressed: () => launchUrl(Uri(scheme: 'tel', path: owner.mobileNo)),
                        icon: const Icon(Icons.phone_rounded),
                        label: Text(tr('Call'),
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ]),
                );
              },
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.alertRed,
                foregroundColor: Colors.white,
                minimumSize: Size.fromHeight(styled(56, 44)),
              ),
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(addedGuest == null ? tr('Stop') : tr('OK'),
                  style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
            ),
            if (addedGuest == null) ...[
              const SizedBox(height: 10),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.textMain,
                  minimumSize: Size.fromHeight(styled(54, 44)),
                ),
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(tr('Continue anyway'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              ),
            ],
          ],
        ),
      ),
    ),
  );
  return goOn ?? false;
}
