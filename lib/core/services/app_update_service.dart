import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:in_app_update/in_app_update.dart' as play;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../constants/colors.dart';
import '../l10n/app_language.dart';

/// A version the owner has to install before going on.
class RequiredUpdate {
  final String? version;
  final String storeUrl;

  const RequiredUpdate({this.version, required this.storeUrl});
}

/// Makes everybody use the newest version. Google Play and the App Store are asked
/// directly, so each new release is required as soon as the store offers it.
/// `min_build_number` in the app_config table can also close old versions by hand.
///
/// Without internet the app opens as usual.
class AppUpdateService {
  static final AppUpdateService _instance = AppUpdateService._internal();
  factory AppUpdateService() => _instance;
  AppUpdateService._internal();

  static const String _playStoreUrl =
      'https://play.google.com/store/apps/details?id=com.bhaiapp.bhaiapp';
  static const String _appStoreUrl = 'https://apps.apple.com/in/app/bhai-app/id1672741263';

  bool _busy = false;
  DateTime? _lastCheck;

  Future<void> requireLatestVersion(BuildContext context) async {
    final last = _lastCheck;
    if (_busy || (last != null && DateTime.now().difference(last).inMinutes < 10)) return;
    _busy = true;
    try {
      final update = await _findRequiredUpdate();
      _lastCheck = DateTime.now();
      if (update != null && context.mounted) await showUpdateRequired(context, update);
    } finally {
      _busy = false;
    }
  }

  Future<RequiredUpdate?> _findRequiredUpdate() async {
    if (kIsWeb) return null;
    final PackageInfo installed;
    try {
      installed = await PackageInfo.fromPlatform();
    } catch (e) {
      debugPrint('Installed version unknown: $e');
      return null;
    }
    final fromStore = switch (defaultTargetPlatform) {
      TargetPlatform.android => await _askGooglePlay(),
      TargetPlatform.iOS => await _askAppStore(installed),
      _ => null,
    };
    return fromStore ?? await _askServer(installed);
  }

  /// Shows Google Play's own full-screen update. Returns an update only if the owner
  /// closed that screen without installing.
  Future<RequiredUpdate?> _askGooglePlay() async {
    try {
      final info = await play.InAppUpdate.checkForUpdate();
      final available = info.updateAvailability == play.UpdateAvailability.updateAvailable ||
          info.updateAvailability ==
              play.UpdateAvailability.developerTriggeredUpdateInProgress;
      if (!available) return null;
      if (info.immediateUpdateAllowed &&
          await play.InAppUpdate.performImmediateUpdate() == play.AppUpdateResult.success) {
        return null;
      }
      return const RequiredUpdate(storeUrl: _playStoreUrl);
    } catch (e) {
      // Also the answer for copies that were not installed from Google Play.
      debugPrint('Google Play update check: $e');
      return null;
    }
  }

  Future<RequiredUpdate?> _askAppStore(PackageInfo installed) async {
    try {
      final response = await http
          .get(Uri.https('itunes.apple.com', '/lookup', {
            'bundleId': installed.packageName,
            'country': 'in',
            // The answer is cached for a long time without a changing address.
            't': '${DateTime.now().millisecondsSinceEpoch ~/ 600000}',
          }))
          .timeout(const Duration(seconds: 10));
      final results = (jsonDecode(response.body) as Map)['results'] as List;
      if (results.isEmpty) return null;
      final app = results.first as Map;
      final version = app['version'] as String;
      if (!isOlderVersion(installed.version, version)) return null;
      return RequiredUpdate(version: version, storeUrl: app['trackViewUrl'] as String);
    } catch (e) {
      debugPrint('App Store update check: $e');
      return null;
    }
  }

  Future<RequiredUpdate?> _askServer(PackageInfo installed) async {
    try {
      final row = await Supabase.instance.client
          .from('app_config')
          .select('value')
          .eq('key', 'app_version_config')
          .maybeSingle();
      final config = row?['value'] as Map?;
      final minBuild = config?['min_build_number'] as int?;
      final build = int.tryParse(installed.buildNumber);
      if (minBuild == null || build == null || build >= minBuild) return null;
      final isIos = defaultTargetPlatform == TargetPlatform.iOS;
      return RequiredUpdate(
        version: config?['min_version'] as String?,
        storeUrl: (config?[isIos ? 'app_store_url' : 'play_store_url'] as String?) ??
            (isIos ? _appStoreUrl : _playStoreUrl),
      );
    } catch (e) {
      debugPrint('Server update check: $e');
      return null;
    }
  }

  @visibleForTesting
  static bool isOlderVersion(String installed, String latest) {
    List<int> parts(String v) => [for (final p in v.split('.')) int.tryParse(p) ?? 0];
    final a = parts(installed);
    final b = parts(latest);
    for (var i = 0; i < a.length || i < b.length; i++) {
      final x = i < a.length ? a[i] : 0;
      final y = i < b.length ? b[i] : 0;
      if (x != y) return x < y;
    }
    return false;
  }

  /// Stays on screen until the app is updated.
  static Future<void> showUpdateRequired(BuildContext context, RequiredUpdate update) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PopScope(
        canPop: false,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          icon: const Icon(Icons.system_update_rounded, size: 56, color: AppColors.primaryPill),
          title: Text(
            tr('Please update the app'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppColors.textMain),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  tr('A new version is ready. Update now to continue. Your records will not be lost.'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 17, height: 1.4, color: AppColors.textMain),
                ),
                if (update.version != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    tr('New version: {0}', [update.version]),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 16, color: AppColors.textSecondary),
                  ),
                ],
                const SizedBox(height: 20),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryPill,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(56),
                  ),
                  onPressed: () => launchUrl(
                    Uri.parse(update.storeUrl),
                    mode: LaunchMode.externalApplication,
                  ),
                  child: Text(
                    tr('Update the app'),
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
