import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:screenshot/screenshot.dart';
import 'package:share_plus/share_plus.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/core/utils/share_origin.dart';
import 'package:jugendkompass_app/data/models/recap_data.dart';
import 'package:jugendkompass_app/presentation/screens/recap/recap_share_card.dart';

/// Image of the yearly recap (1080 × 1920) for sharing and saving.
class RecapShareService {
  RecapShareService._();

  static Future<File> _file(BuildContext context, RecapData data) async {
    // The logo must be decoded before the picture is taken.
    await precacheImage(const AssetImage('assets/images/logo.png'), context);
    final Uint8List bytes = await ScreenshotController().captureFromWidget(
      RecapShareCard(data: data),
      pixelRatio: 3,
      targetSize: RecapShareCard.size,
      delay: const Duration(milliseconds: 200),
    );
    final dir = await getTemporaryDirectory();
    return File('${dir.path}/jugendkompass_${RecapData.year}.png').writeAsBytes(bytes);
  }

  static Future<void> share(BuildContext context, RecapData data) async {
    final file = await _file(context, data);
    await Share.shareXFiles(
      [XFile(file.path, mimeType: 'image/png')],
      subject: AppTranslations.t('recap_share_title'),
      sharePositionOrigin: shareOrigin(),
    );
  }

  /// False = no access to the photos.
  static Future<bool> save(BuildContext context, RecapData data) async {
    if (!await Gal.hasAccess() && !await Gal.requestAccess()) return false;
    if (!context.mounted) return false;
    final file = await _file(context, data);
    await Gal.putImage(file.path, album: 'Jugendkompass');
    return true;
  }
}
