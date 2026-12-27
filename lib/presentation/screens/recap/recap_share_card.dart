import 'package:flutter/material.dart';
import 'package:jugendkompass_app/core/config/app_fonts.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/data/models/recap_data.dart';
import 'package:jugendkompass_app/presentation/screens/recap/recap_background.dart';
import 'package:jugendkompass_app/presentation/screens/recap/recap_design.dart';
import 'package:jugendkompass_app/presentation/screens/recap/recap_texts.dart';

/// Image for status and story (9:16). Also drawn without the app around it,
/// so it brings its own MediaQuery and text direction.
class RecapShareCard extends StatelessWidget {
  const RecapShareCard({super.key, required this.data});

  final RecapData data;

  static const size = Size(360, 640);

  @override
  Widget build(BuildContext context) {
    const p = RecapPalette.ink;
    final top = data.counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final tiles = <(String, String)>[
      for (final e in top.take(data.rich ? 3 : 4)) ('${e.value}', recapTypeLabel(e.key)),
      if (data.rich) ('${data.activeDays}', AppTranslations.t('recap_days')),
    ];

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
                padding: const EdgeInsets.fromLTRB(26, 40, 26, 34),
                child: Column(children: [
                  const RecapMark(size: 60, palette: p),
                  const SizedBox(height: 22),
                  RecapHeadline(AppTranslations.t('recap_share_title'), size: 43, palette: p, center: true),
                  const SizedBox(height: 18),
                  if (data.rich) ...[
                    Text(recapTime(data.time).$1, maxLines: 1, style: AppFonts.serif(fontSize: 25, color: p.text)),
                    const SizedBox(height: 4),
                    RecapBarText(recapPersona(data.type).$1, size: 25, palette: p),
                  ],
                  const Spacer(),
                  Wrap(spacing: 12, runSpacing: 14, children: [
                    for (final (i, (value, label)) in tiles.indexed)
                      Transform.rotate(
                        angle: const [-0.035, 0.025, 0.03, -0.025][i],
                        child: Container(
                          width: 148,
                          height: 88,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: p.card,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: p.text.withValues(alpha: 0.1)),
                            boxShadow: const [
                              BoxShadow(color: Color(0x66000000), blurRadius: 16, offset: Offset(0, 8)),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(value, maxLines: 1, style: AppFonts.display(fontSize: 28, color: p.text)),
                              const SizedBox(height: 2),
                              Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppFonts.uiStyle(
                                    fontSize: 13, fontWeight: FontWeight.w600, color: p.text.withValues(alpha: 0.75)),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ]),
                  const Spacer(),
                  Text(
                    AppTranslations.t('recap_share_footer'),
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: AppFonts.uiStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.text),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
