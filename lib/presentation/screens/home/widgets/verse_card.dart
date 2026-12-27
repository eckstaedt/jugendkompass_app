import 'package:jugendkompass_app/core/services/verse_wallpaper_service.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:jugendkompass_app/data/models/verse_model.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:jugendkompass_app/presentation/widgets/common/cors_network_image.dart';
import 'package:jugendkompass_app/presentation/widgets/common/design_system_widgets.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/core/services/verse_share_service.dart';
import 'package:jugendkompass_app/core/utils/snackbar_utils.dart';
import 'package:jugendkompass_app/presentation/navigation/fade_page_route.dart';
import 'package:jugendkompass_app/presentation/screens/verse/verse_archive_screen.dart';

class VerseCard extends StatefulWidget {
  final VerseModel verse;

  const VerseCard({
    super.key,
    required this.verse,
  });

  @override
  State<VerseCard> createState() => _VerseCardState();
}

class _VerseCardState extends State<VerseCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _scaleAnimation;
  late Animation<double> _opacityAnimation;

  bool _isSharing = false;
  bool _isSaving = false;

  Future<void> _shareVerse() async {
    if (_isSharing) return;
    setState(() => _isSharing = true);
    try {
      await VerseShareService.shareVerse(widget.verse);
    } catch (e) {
      if (mounted) {
        SnackBarUtils.showError(context, context.tr('share_error'));
      }
    }
    if (mounted) setState(() => _isSharing = false);
  }

  Future<void> _saveToGallery() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);

    // Check/request permission
    bool hasAccess = await VerseShareService.hasGalleryAccess();
    if (!hasAccess) {
      hasAccess = await VerseShareService.requestGalleryAccess();
    }

    if (!hasAccess) {
      if (mounted) {
        SnackBarUtils.showError(context, context.tr('gallery_permission_denied'));
      }
      setState(() => _isSaving = false);
      return;
    }

    final success = await VerseShareService.saveToGallery(widget.verse);

    if (mounted) {
      if (success) {
        SnackBarUtils.showSuccess(context, context.tr('image_saved_to_gallery'));
      } else {
        SnackBarUtils.showError(context, context.tr('save_error'));
      }
      setState(() => _isSaving = false);
    }
  }

  Future<void> _setAsWallpaper() async {
    setState(() => _isSharing = true);
    try {
      await VerseWallpaperService.setAsWallpaper(context, widget.verse);
    } catch (e) {
      debugPrint('[VerseCard] wallpaper failed: $e');
      if (mounted) SnackBarUtils.showError(context, context.tr('wallpaper_failed'));
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  void _showShareOptions() {
    // On web, just share directly (no gallery save option)
    if (kIsWeb) {
      _shareVerse();
      return;
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: DesignTokens.getCardBackground(Theme.of(context).brightness),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          top: 16,
          bottom: DesignTokens.overlayPaddingBase + MediaQuery.of(context).padding.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade400,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 20),
            ListTile(
              leading: const Icon(Icons.share_outlined),
              title: Text(context.tr('share')),
              subtitle: Text(context.tr('share_via_apps')),
              onTap: () {
                Navigator.pop(context);
                _shareVerse();
              },
            ),
            ListTile(
              leading: _isSaving
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_alt_outlined),
              title: Text(context.tr('save_to_gallery')),
              subtitle: Text(context.tr('save_image_to_photos')),
              onTap: _isSaving
                  ? null
                  : () {
                      Navigator.pop(context);
                      _saveToGallery();
                    },
            ),
            ListTile(
              leading: const Icon(Icons.wallpaper_outlined),
              title: Text(context.tr('set_as_wallpaper')),
              subtitle: Text(context.tr('set_as_wallpaper_hint')),
              onTap: () {
                Navigator.pop(context);
                _setAsWallpaper();
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 200),
      vsync: this,
    );

    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.98).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );

    _opacityAnimation = Tween<double>(begin: 1.0, end: 0.8).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  void _onTapDown(TapDownDetails details) {
    _animationController.forward();
  }

  void _onTapUp(TapUpDetails details) {
    _animationController.reverse();
  }

  void _onTapCancel() {
    _animationController.reverse();
  }

  void _openArchive(BuildContext context) {
    Navigator.push(
      context,
      FadePageRoute(builder: (_) => const VerseArchiveScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final verse = widget.verse;
    final photo = verse.backgroundImageUrl ?? '';
    final onPhoto = photo.startsWith('http');
    final primary = onPhoto ? Colors.white : DesignTokens.getTextPrimary(theme.brightness);
    final secondary = onPhoto ? Colors.white.withValues(alpha: 0.88) : DesignTokens.getTextSecondary(theme.brightness);

    // The verse is already localized from the RPC function get_verse_of_day_localized
    // in verse_repository.dart, so we just display it directly without additional translation
    return GestureDetector(
      onTapDown: _onTapDown,
      onTapUp: _onTapUp,
      onTapCancel: _onTapCancel,
      child: ScaleTransition(
        scale: _scaleAnimation,
        child: FadeTransition(
          opacity: _opacityAnimation,
          child: RoundedCard(
            radius: DesignTokens.radiusVerseCard,
            padding: onPhoto ? EdgeInsets.zero : const EdgeInsets.all(DesignTokens.spacingMedium),
            glass: !onPhoto,
            backgroundColor: onPhoto ? _photoBase : DesignTokens.glassBackgroundDeep(0.30),
            withShadow: true,
            onTap: () => _openArchive(context),
            child: _onPhoto(onPhoto ? photo : null, Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header with label and share icon
          Row(
            children: [
              BadgeWidget(
                // Easter / Pentecost / Christmas: festive label instead
                label: context.tr(holidayKey(widget.verse.date) ?? 'verse_of_day_badge'),
                icon: holidayIcon(holidayKey(widget.verse.date)),
                tone: BadgeTone.reading,
                backgroundColor: onPhoto ? DesignTokens.primaryRed : null,
                textColor: onPhoto ? Colors.white : null,
              ),
              const Spacer(),
              IconButton(
                onPressed: (_isSharing || _isSaving) ? null : _showShareOptions,
                icon: (_isSharing || _isSaving)
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(Icons.share_outlined, color: onPhoto ? Colors.white : null),
                iconSize: 20,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                tooltip: context.tr('share'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Verse text itself uses Merriweather (serif) per design request.
          Text(
            verse.verse,
            style: GoogleFonts.merriweather(
              textStyle: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    height: 1.5,
                    color: primary,
                    shadows: onPhoto ? _shadows : null,
                  ) ??
                  TextStyle(fontWeight: FontWeight.w600, height: 1.5, color: primary),
            ),
          ),
          const SizedBox(height: DesignTokens.spacingMedium),
          Text(
            '— ${verse.reference}',
            style: theme.textTheme.titleMedium?.copyWith(
              color: secondary,
              fontStyle: FontStyle.italic,
              shadows: onPhoto ? _shadows : null,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(
                context.tr('view_archive'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: secondary,
                  fontWeight: FontWeight.w600,
                  shadows: onPhoto ? _shadows : null,
                ),
              ),
              Icon(
                Icons.chevron_right,
                size: 16,
                color: secondary,
              ),
            ],
          ),
        ],
            )),
          ),
        ),
      ),
    );
  }

  /// Dark even without the photo (offline, still loading): the text is white.
  static const _photoBase = Color(0xFF2A2023);
  static const _shadows = [Shadow(color: Color(0x99000000), blurRadius: 8)];

  /// The photo of the day behind [child], darkened so the text stays readable
  /// on bright pictures too. Without [photo] just the content.
  Widget _onPhoto(String? photo, Widget child) {
    if (photo == null) return child;
    return Stack(children: [
      Positioned.fill(
        child: CorsNetworkImage(
          imageUrl: photo,
          fit: BoxFit.cover,
          placeholder: const SizedBox.expand(),
          errorWidget: const SizedBox.expand(),
        ),
      ),
      const Positioned.fill(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x7A000000), Color(0x9E000000)],
            ),
          ),
        ),
      ),
      Padding(padding: const EdgeInsets.all(DesignTokens.spacingMedium), child: child),
    ]);
  }
}

/// Translation key of the church holiday on [d] (Easter, Pentecost,
/// Christmas), or null.
String? holidayKey(DateTime d) {
  // Easter Sunday (Gregorian computus)
  final y = d.year, a = y % 19, b = y ~/ 100, c = y % 100, dd = b ~/ 4, e = b % 4;
  final f = (b + 8) ~/ 25, g = (b - f + 1) ~/ 3, h = (19 * a + b - dd - g + 15) % 30;
  final i = c ~/ 4, k = c % 4, l = (32 + 2 * e + 2 * i - h - k) % 7, m = (a + 11 * h + 22 * l) ~/ 451;
  final month = (h + l - 7 * m + 114) ~/ 31, day = ((h + l - 7 * m + 114) % 31) + 1;
  // UTC: whole days even across the clock change.
  final easter = DateTime.utc(y, month, day);
  final date = DateTime.utc(d.year, d.month, d.day);
  final diff = date.difference(easter).inDays;
  if (diff == -2) return 'holiday_good_friday';
  if (diff == 0 || diff == 1) return 'holiday_easter';
  if (diff == 49 || diff == 50) return 'holiday_pentecost';
  if (d.month == 12 && d.day >= 24 && d.day <= 26) return 'holiday_christmas';
  return null;
}

/// Icon for the holiday label (same rounded Material style as the rest).
IconData? holidayIcon(String? key) => switch (key) {
      'holiday_good_friday' => Icons.church_outlined,
      'holiday_easter' => Icons.wb_twilight_rounded,
      'holiday_pentecost' => Icons.local_fire_department_rounded,
      'holiday_christmas' => Icons.star_rounded,
      _ => null,
    };
