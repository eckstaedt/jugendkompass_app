import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens the page of this app in the phone settings (after a denied
/// permission the system does not ask again).
class PhoneSettings {
  PhoneSettings._();

  static const _channel = MethodChannel('jugendkompass/phone_settings');

  static Future<void> openNotifications() async {
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        await _channel.invokeMethod<void>('openNotifications');
      } else {
        await launchUrl(Uri.parse('app-settings:'));
      }
    } catch (e) {
      debugPrint('[PhoneSettings] $e');
    }
  }
}
