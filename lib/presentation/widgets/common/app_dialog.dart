import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:jugendkompass_app/core/config/app_fonts.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';

/// Text that never breaks inside a word: when the longest word is wider than
/// the available space, the font gets smaller instead.
class WholeWordText extends StatelessWidget {
  const WholeWordText(this.text, {super.key, required this.style, this.textAlign});

  final String text;
  final TextStyle style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final resolved = DefaultTextStyle.of(context).style.merge(style);
    final scaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        var widest = 0.0;
        for (final word in text.split(RegExp(r'\s+'))) {
          widest = math.max(widest, _width(context, word, resolved, scaler));
        }
        final size = resolved.fontSize ?? 14;
        final factor = widest > box.maxWidth ? box.maxWidth / widest * 0.98 : 1.0;
        return Text(text, textAlign: textAlign, style: resolved.copyWith(fontSize: size * factor));
      },
    );
  }
}

double _width(BuildContext context, String text, TextStyle style, TextScaler scaler) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: Directionality.of(context),
    textScaler: scaler,
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

/// The one window design of the app: rounded card, icon in a red circle,
/// title, text, big buttons. Use it (or [showAppConfirm]) instead of
/// `AlertDialog`.
class AppDialog extends StatelessWidget {
  const AppDialog({
    super.key,
    this.icon,
    required this.title,
    this.message,
    this.content,
    this.primaryLabel,
    this.onPrimary,
    this.secondaryLabel,
    this.onSecondary,
  });

  final IconData? icon;
  final String title;
  final String? message;

  /// Own content (text field, list …) below the message; scrolls if too tall.
  final Widget? content;

  /// Without [onPrimary] the button is shown disabled.
  final String? primaryLabel;
  final VoidCallback? onPrimary;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return Dialog(
      backgroundColor: DesignTokens.getCardBackground(brightness),
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(DesignTokens.radiusLargeCards),
        side: BorderSide(
          color: brightness == Brightness.dark ? Colors.white.withValues(alpha: 0.12) : Colors.transparent,
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (icon != null) ...[
                        Center(
                          child: Container(
                            width: 56,
                            height: 56,
                            decoration: const BoxDecoration(
                              color: DesignTokens.primaryRed,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(icon, color: Colors.white, size: 28),
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      WholeWordText(
                        title,
                        textAlign: TextAlign.center,
                        style: AppFonts.uiStyle(
                          fontSize: 20,
                          height: 1.25,
                          fontWeight: FontWeight.w700,
                          color: DesignTokens.getTextPrimary(brightness),
                        ),
                      ),
                      if (message != null) ...[
                        const SizedBox(height: 8),
                        WholeWordText(
                          message!,
                          textAlign: TextAlign.center,
                          style: AppFonts.uiStyle(
                            fontSize: 15,
                            height: 1.45,
                            color: DesignTokens.getTextSecondary(brightness),
                          ),
                        ),
                      ],
                      if (content != null) ...[const SizedBox(height: 16), content!],
                    ],
                  ),
                ),
              ),
              if (primaryLabel != null || secondaryLabel != null) ...[
                const SizedBox(height: 20),
                _Buttons(
                  primaryLabel: primaryLabel,
                  onPrimary: onPrimary,
                  secondaryLabel: secondaryLabel,
                  onSecondary: onSecondary,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Side by side while both labels fit on one line, otherwise stacked.
class _Buttons extends StatelessWidget {
  const _Buttons({this.primaryLabel, this.onPrimary, this.secondaryLabel, this.onSecondary});

  final String? primaryLabel;
  final VoidCallback? onPrimary;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  static const _gap = 10.0;
  static const _padding = 12.0;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final style = AppFonts.uiStyle(fontSize: 16, fontWeight: FontWeight.w600);
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(DesignTokens.radiusButtons));
    const padding = EdgeInsets.symmetric(horizontal: _padding, vertical: 10);

    // One line always; a label too long even for a full-width button shrinks.
    Widget label(String text) =>
        FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1, softWrap: false));

    final primary = primaryLabel == null
        ? null
        : FilledButton(
            onPressed: onPrimary,
            style: FilledButton.styleFrom(
              backgroundColor: DesignTokens.primaryRed,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(50),
              padding: padding,
              shape: shape,
              textStyle: style,
            ),
            child: label(primaryLabel!),
          );
    final secondary = secondaryLabel == null
        ? null
        : TextButton(
            onPressed: onSecondary,
            style: TextButton.styleFrom(
              foregroundColor: DesignTokens.getTextPrimary(brightness),
              backgroundColor: DesignTokens.getChipBackground(brightness),
              minimumSize: const Size.fromHeight(50),
              padding: padding,
              shape: shape,
              textStyle: style,
            ),
            child: label(secondaryLabel!),
          );
    if (primary == null || secondary == null) return primary ?? secondary!;

    return LayoutBuilder(
      builder: (context, box) {
        final scaler = MediaQuery.textScalerOf(context);
        final room = (box.maxWidth - _gap) / 2 - 2 * _padding - 1;
        final fits = _width(context, primaryLabel!, style, scaler) <= room &&
            _width(context, secondaryLabel!, style, scaler) <= room;
        if (fits) {
          return Row(children: [
            Expanded(child: secondary),
            const SizedBox(width: _gap),
            Expanded(child: primary),
          ]);
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [primary, const SizedBox(height: _gap), secondary],
        );
      },
    );
  }
}

/// Yes/no question. true = confirmed.
Future<bool> showAppConfirm(
  BuildContext context, {
  IconData? icon,
  required String title,
  String? message,
  required String confirmLabel,
  required String cancelLabel,
  bool barrierDismissible = true,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    barrierDismissible: barrierDismissible,
    builder: (context) => AppDialog(
      icon: icon,
      title: title,
      message: message,
      primaryLabel: confirmLabel,
      onPrimary: () => Navigator.pop(context, true),
      secondaryLabel: cancelLabel,
      onSecondary: () => Navigator.pop(context, false),
    ),
  );
  return ok == true;
}

/// One entry of a choice list inside an [AppDialog].
class AppDialogOption extends StatelessWidget {
  const AppDialogOption({super.key, required this.title, this.subtitle, required this.selected, required this.onTap});

  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    const accent = DesignTokens.primaryRed;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? accent.withValues(alpha: 0.12) : Colors.transparent,
        borderRadius: BorderRadius.circular(DesignTokens.radiusSmall),
        child: InkWell(
          borderRadius: BorderRadius.circular(DesignTokens.radiusSmall),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Row(children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      title,
                      style: AppFonts.uiStyle(
                        fontSize: 16,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                        color: DesignTokens.getTextPrimary(brightness),
                      ),
                    ),
                    if (subtitle != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          subtitle!,
                          style: AppFonts.uiStyle(
                            fontSize: 12,
                            height: 1.35,
                            color: DesignTokens.getTextSecondary(brightness),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Icon(
                selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                size: 22,
                color: selected ? accent : DesignTokens.getTextSecondary(brightness).withValues(alpha: 0.5),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
