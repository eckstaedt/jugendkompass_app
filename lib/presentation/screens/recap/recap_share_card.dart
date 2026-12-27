import 'package:flutter/material.dart';
import 'package:jugendkompass_app/core/config/app_fonts.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/data/models/recap_data.dart';
import 'package:jugendkompass_app/presentation/screens/recap/recap_background.dart';
import 'package:jugendkompass_app/presentation/screens/recap/recap_texts.dart';

/// Image for status and story (9:16). Also drawn without the app around it,
/// so it brings its own MediaQuery and text direction.
class RecapShareCard extends StatelessWidget {
  const RecapShareCard({super.key, required this.data});

  final RecapData data;

  static const size = Size(360, 640);

  @override
  Widget build(BuildContext context) {
    const p = RecapPalette.wine;
    final top = data.counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final tiles = <(String, String)>[
      for (final e in top.take(data.rich ? 3 : 4)) ('${e.value}', recapTypeLabel(e.key)),
      if (data.rich) ('${data.activeDays}', AppTranslations.t('recap_days')),
    ];

    Widget text(String s, double size, FontWeight w, {Color? color, double? height, int lines = 2}) => Text(
          s,
          maxLines: lines,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
              fontFamily: AppFonts.ui, fontSize: size, fontWeight: w, height: height, color: color ?? p.text),
        );

    return MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: Directionality(
        textDirection: AppTranslations.currentLanguage.isRtl ? TextDirection.rtl : TextDirection.ltr,
        child: Material(
          type: MaterialType.transparency,
          child: SizedBox.fromSize(
            size: size,
            child: Stack(children: [
              const Positioned.fill(child: RecapBackground(palette: p, page: 0)),
              Padding(
                padding: const EdgeInsets.fromLTRB(28, 52, 28, 40),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  text('JUGENDKOMPASS', 12, FontWeight.w700, color: p.accent),
                  const SizedBox(height: 6),
                  text(AppTranslations.t('recap_share_title'), 40, FontWeight.w800, height: 1.1),
                  const SizedBox(height: 26),
                  if (data.rich) ...[
                    text(recapPersona(data.type).$1, 25, FontWeight.w800, height: 1.2),
                    const SizedBox(height: 4),
                    text(recapTime(data.time).$1, 17, FontWeight.w600, color: p.accent),
                    const SizedBox(height: 26),
                  ],
                  Wrap(spacing: 10, runSpacing: 10, children: [
                    for (final (value, label) in tiles)
                      Container(
                        width: 147,
                        height: 92,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            text(value, 30, FontWeight.w800, height: 1.1),
                            const SizedBox(height: 2),
                            text(label, 13, FontWeight.w600, color: p.accent, lines: 1),
                          ],
                        ),
                      ),
                  ]),
                  if (data.rich) ...[
                    const SizedBox(height: 22),
                    text(AppTranslations.t('recap_month_title'), 13, FontWeight.w600, color: p.accent),
                    text(recapMonth(data.topMonth), 24, FontWeight.w800, lines: 1),
                  ],
                  const Spacer(),
                  Row(children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(9),
                      child: Image.asset('assets/images/logo.png', width: 40, height: 40),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: text(AppTranslations.t('recap_share_footer'), 13, FontWeight.w600)),
                  ]),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

