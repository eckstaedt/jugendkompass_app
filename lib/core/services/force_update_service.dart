import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:in_app_update/in_app_update.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// Forces the newest store version.
///
/// * Android: Google Play "immediate" in-app update (full-screen Play dialog,
///   app restarts updated). Works only for installs from Google Play.
/// * iOS: compares the installed version with the live App Store version
///   (iTunes lookup); if older, the app shows a blocking screen with a button
///   to the App Store. Skipped when the new version needs a newer iOS than the
///   device has, so nobody gets locked out.
///
/// Builds newer than the store (TestFlight, debug) are never blocked.
class ForceUpdateService {
  ForceUpdateService._();
  static final ForceUpdateService instance = ForceUpdateService._();

  static const bundleId = 'io.stephanus.jugendkompass';
  static const appStoreId = '1559123537';
  static final Uri appStoreUrl = Uri.parse('https://apps.apple.com/app/id$appStoreId');
  static final Uri playStoreUrl =
      Uri.parse('https://play.google.com/store/apps/details?id=$bundleId');

  /// true = the app must be updated before it can be used.
  Future<bool> isUpdateRequired() async {
    if (kIsWeb || kDebugMode) return false;
    try {
      if (Platform.isAndroid) return await _androidUpdateAvailable();
      if (Platform.isIOS) return await _iosUpdateAvailable();
    } catch (e) {
      debugPrint('[ForceUpdate] check failed: $e');
    }
    return false;
  }

  Future<bool> _androidUpdateAvailable() async {
    final info = await InAppUpdate.checkForUpdate();
    return info.updateAvailability == UpdateAvailability.updateAvailable ||
        info.updateAvailability == UpdateAvailability.developerTriggeredUpdateInProgress;
  }

  Future<bool> _iosUpdateAvailable() async {
    final res = await http
        .get(Uri.parse('https://itunes.apple.com/lookup?bundleId=$bundleId&country=de'
            '&t=${DateTime.now().millisecondsSinceEpoch ~/ 60000}'))
        .timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) return false;
    final results = (jsonDecode(res.body) as Map<String, dynamic>)['results'] as List?;
    if (results == null || results.isEmpty) return false;
    final store = results.first as Map<String, dynamic>;
    final storeVersion = store['version'] as String?;
    if (storeVersion == null) return false;

    final minOs = store['minimumOsVersion'] as String?;
    if (minOs != null && compareVersions(_iosVersion(), minOs) < 0) return false;

    final installed = (await PackageInfo.fromPlatform()).version;
    return compareVersions(installed, storeVersion) < 0;
  }

  /// "Version 17.2 (Build 21C62)" → "17.2".
  static String _iosVersion() =>
      RegExp(r'\d+(\.\d+)*').firstMatch(Platform.operatingSystemVersion)?.group(0) ?? '0';

  /// Compares "2.3.12" style versions numerically (<0, 0, >0).
  static int compareVersions(String a, String b) {
    List<int> parts(String v) =>
        v.split('+').first.split('.').map((p) => int.tryParse(p.trim()) ?? 0).toList();
    final x = parts(a), y = parts(b);
    for (var i = 0; i < (x.length > y.length ? x.length : y.length); i++) {
      final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
      if (d != 0) return d;
    }
    return 0;
  }

  /// Starts the update: Play's immediate update (Android) or the store page.
  Future<void> startUpdate() async {
    if (kIsWeb) return;
    if (Platform.isAndroid) {
      try {
        final info = await InAppUpdate.checkForUpdate();
        if (info.immediateUpdateAllowed) {
          final result = await InAppUpdate.performImmediateUpdate();
          if (result == AppUpdateResult.success) return;
        }
      } catch (e) {
        debugPrint('[ForceUpdate] in-app update failed: $e');
      }
      await launchUrl(playStoreUrl, mode: LaunchMode.externalApplication);
      return;
    }
    await launchUrl(appStoreUrl, mode: LaunchMode.externalApplication);
  }
}
