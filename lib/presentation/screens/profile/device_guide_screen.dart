import 'package:jugendkompass_app/core/services/app_image_cache.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/core/config/app_fonts.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/data/models/audio_model.dart';
import 'package:jugendkompass_app/domain/providers/audio_player_provider.dart';
import 'package:jugendkompass_app/domain/providers/language_provider.dart';

/// Kurze Anleitungen aus den Einstellungen: Vers-Widget und Apple CarPlay.
enum DeviceGuide { widget, carPlay, androidAuto }

class DeviceGuideScreen extends ConsumerWidget {
  const DeviceGuideScreen({super.key, required this.guide});

  final DeviceGuide guide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(languageProvider);
    final brightness = Theme.of(context).brightness;
    final isAndroid = defaultTargetPlatform == TargetPlatform.android;

    final String title;
    final String intro;
    final Widget illustration;
    final List<String> steps;
    final List<String> hints;

    switch (guide) {
      case DeviceGuide.widget:
        title = context.tr('guide_widget_title');
        intro = context.tr('guide_widget_intro');
        illustration = const _WidgetIllustration();
        steps = isAndroid
            ? [
                context.tr('guide_widget_android_1'),
                context.tr('guide_widget_android_2'),
                context.tr('guide_widget_android_3'),
              ]
            : [
                context.tr('guide_widget_ios_1'),
                context.tr('guide_widget_ios_2'),
                context.tr('guide_widget_ios_3'),
              ];
        hints = [context.tr('guide_widget_hint')];
      case DeviceGuide.carPlay:
        title = 'Apple CarPlay';
        intro = context.tr('guide_carplay_intro');
        illustration = const _CarPlayIllustration();
        steps = [
          context.tr('guide_carplay_1'),
          context.tr('guide_carplay_2'),
          context.tr('guide_carplay_3'),
        ];
        hints = [
          context.tr('guide_carplay_hint_missing'),
          context.tr('guide_carplay_hint_safety'),
        ];
      case DeviceGuide.androidAuto:
        title = 'Android Auto';
        intro = context.tr('guide_carplay_intro');
        illustration = const _CarPlayIllustration(android: true);
        steps = [
          context.tr('guide_aa_1'),
          context.tr('guide_aa_2'),
          context.tr('guide_carplay_3'),
        ];
        hints = [
          context.tr('guide_aa_hint_missing'),
          context.tr('guide_carplay_hint_safety'),
        ];
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        elevation: 0,
        backgroundColor: Colors.transparent,
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          DesignTokens.paddingHorizontal,
          8,
          DesignTokens.paddingHorizontal,
          ref.watch(currentAudioProvider) != null
              ? DesignTokens.overlayPaddingWithMiniPlayer
              : DesignTokens.overlayPaddingBase,
        ),
        children: [
          illustration,
          const SizedBox(height: DesignTokens.spacingMedium),
          Text(
            intro,
            style: AppFonts.uiStyle(
              fontSize: 16,
              height: 1.45,
              color: DesignTokens.getTextPrimary(brightness),
            ),
          ),
          const SizedBox(height: DesignTokens.spacingMedium),
          _SectionLabel(context.tr('guide_how_it_works')),
          const SizedBox(height: 8),
          for (var i = 0; i < steps.length; i++) _Step(number: i + 1, text: steps[i]),
          const SizedBox(height: 12),
          for (final hint in hints) _Hint(text: hint),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: AppFonts.uiStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        letterSpacing: 1.2,
        color: DesignTokens.getTextSecondary(Theme.of(context).brightness),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.number, required this.text});
  final int number;
  final String text;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: DesignTokens.primaryRed,
              shape: BoxShape.circle,
            ),
            child: Text(
              '$number',
              style: AppFonts.uiStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                text,
                style: AppFonts.uiStyle(
                  fontSize: 15,
                  height: 1.4,
                  color: DesignTokens.getTextPrimary(brightness),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: DesignTokens.getGlassBackground(brightness, 0.22),
        borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
        border: DesignTokens.cardBorder(brightness),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 20, color: DesignTokens.getTextSecondary(brightness)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: AppFonts.uiStyle(
                fontSize: 14,
                height: 1.4,
                color: DesignTokens.getTextSecondary(brightness),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Abbildungen ─────────────────────────────────────────────────────────────

/// Das echte Widget (Bild aus der Widget-Ankündigung) auf einem angedeuteten Home-Bildschirm.
class _WidgetIllustration extends StatelessWidget {
  const _WidgetIllustration();

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(DesignTokens.radiusLargeCards),
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF2F4A3F), Color(0xFF1B2A33), Color(0xFF3A2A3A)],
          ),
        ),
        child: Column(
          children: [
            Image.asset('assets/images/guides/verse_widget.webp', fit: BoxFit.contain),
            const SizedBox(height: 14),
            // Angedeutete App-Symbole darunter
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: List.generate(
                4,
                (_) => Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Nachbau der Auto-Oberfläche der App (Liste „Audios“ mit Tab-Leiste), mit echten Audios.
/// [android]: im Stil von Android Auto (runde Symbole, andere Akzentfarbe), sonst CarPlay.
class _CarPlayIllustration extends ConsumerWidget {
  const _CarPlayIllustration({this.android = false});

  final bool android;

  static const _bg = Color(0xFF0E0E10);
  static const _row = Color(0xFF1C1C1F);
  static const _blue = Color(0xFF0A84FF);
  static const _androidBlue = Color(0xFF8AB4F8);

  Color get _accent => android ? _androidBlue : _blue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final audios = ref.watch(audioListProvider).valueOrNull
            ?.where((a) => (a.title ?? a.post?.title ?? '').trim().isNotEmpty)
            .take(3)
            .toList() ??
        const <AudioModel>[];

    return AspectRatio(
      aspectRatio: 16 / 10,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: const Color(0xFF2A2A2D),
          borderRadius: BorderRadius.circular(DesignTokens.radiusLargeCards),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Container(
            color: _bg,
            child: Row(
              children: [
                // Seitenleiste (CarPlay-Dock bzw. Android-Auto-Leiste)
                Container(
                  width: 46,
                  color: const Color(0xFF151517),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Column(
                    children: [
                      Text('9:41', style: AppFonts.uiStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Colors.white)),
                      const Spacer(),
                      _dock(Icons.map_rounded, const Color(0xFF34C759)),
                      _dock(Icons.music_note_rounded, android ? const Color(0xFFF4B400) : const Color(0xFFFF2D55)),
                      _dockLogo(),
                      const Spacer(),
                      Icon(android ? Icons.apps_rounded : Icons.grid_view_rounded,
                          color: Colors.white70, size: 18),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                        child: Row(
                          children: [
                            Text(
                              context.tr('audios'),
                              style: AppFonts.uiStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white),
                            ),
                            const Spacer(),
                            Icon(Icons.graphic_eq_rounded, color: _accent, size: 18),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Column(
                            children: [
                              for (var i = 0; i < 3; i++)
                                _listRow(i < audios.length ? audios[i] : null, i),
                            ],
                          ),
                        ),
                      ),
                      // Tab-Leiste
                      Container(
                        height: 34,
                        decoration: BoxDecoration(
                          border: Border(top: BorderSide(color: Colors.white.withValues(alpha: 0.08))),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            _tab(Icons.headphones_rounded, context.tr('audios'), true),
                            _tab(Icons.grid_view_rounded, context.tr('carplay_categories'), false),
                            _tab(Icons.smart_display_outlined, context.tr('videos'), false),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static const _dockSize = 28.0;

  BorderRadius get _dockRadius => BorderRadius.circular(android ? _dockSize / 2 : 7);

  Widget _dock(IconData icon, Color color) => Container(
        width: _dockSize,
        height: _dockSize,
        margin: const EdgeInsets.symmetric(vertical: 4),
        decoration: BoxDecoration(color: color, borderRadius: _dockRadius),
        child: Icon(icon, size: 16, color: Colors.white),
      );

  /// Das echte App-Symbol (wie es im Auto erscheint), nicht das freigestellte Logo:
  /// das wirkt so klein wie ein Verbotsschild.
  Widget _dockLogo() => Container(
        width: _dockSize,
        height: _dockSize,
        margin: const EdgeInsets.symmetric(vertical: 4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: _dockRadius,
          border: Border.all(color: Colors.white, width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: Image.asset(
          'assets/images/app_icon_small.png',
          fit: BoxFit.cover,
          filterQuality: FilterQuality.medium,
        ),
      );

  Widget _listRow(AudioModel? audio, int index) {
    final title = audio?.title ?? audio?.post?.title;
    final subtitle = audio?.post?.categoryName;
    final image = audio?.imageUrl;
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 2.5),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(color: _row, borderRadius: BorderRadius.circular(8)),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: SizedBox(
                width: 30,
                height: 30,
                child: image != null
                    ? CachedNetworkImage(
                        imageUrl: AppImageCache.sized(image, 30),
                        cacheManager: AppImageCache.manager,
                        fit: BoxFit.cover,
                        errorWidget: (_, _, _) => _placeholderImage(),
                        placeholder: (_, _) => _placeholderImage(),
                      )
                    : _placeholderImage(),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (title != null)
                    Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.uiStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Colors.white))
                  else
                    _bar(0.7),
                  const SizedBox(height: 2),
                  if (subtitle != null)
                    Text(subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.uiStyle(fontSize: 9.5, color: Colors.white60))
                  else if (title == null)
                    _bar(0.4),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _placeholderImage() => Container(
        color: const Color(0xFF2C2C30),
        child: const Icon(Icons.graphic_eq_rounded, size: 16, color: Colors.white54),
      );

  Widget _bar(double widthFactor) => FractionallySizedBox(
        widthFactor: widthFactor,
        child: Container(
          height: 7,
          decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(4)),
        ),
      );

  Widget _tab(IconData icon, String label, bool active) {
    final color = active ? _accent : Colors.white54;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 4),
        Text(label, style: AppFonts.uiStyle(fontSize: 10, fontWeight: FontWeight.w600, color: color)),
      ],
    );
  }
}
