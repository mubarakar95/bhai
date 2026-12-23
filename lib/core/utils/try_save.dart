import 'package:flutter/material.dart';

import '../constants/colors.dart';

/// Runs [save] and returns true if it worked. If it fails, says so on screen and returns
/// false, so the caller never goes on to show a success message.
Future<bool> trySave(
  BuildContext context,
  Future<void> Function() save, {
  String? failedMessage,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await save();
    return true;
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 8),
        backgroundColor: AppColors.alertRed,
        content: Text(
          failedMessage ?? e.toString().replaceFirst('Exception: ', ''),
          style: const TextStyle(fontSize: 16),
        ),
      ),
    );
    return false;
  }
}
