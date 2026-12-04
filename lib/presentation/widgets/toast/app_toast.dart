import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:jugendkompass_app/core/config/app_fonts.dart';

/// Art der Meldung: normal/erfolgreich (grün) oder Fehler (rot).
enum AppToastKind { success, error }

class AppToastData {
  AppToastData({
    required this.message,
    required this.kind,
    required this.duration,
    this.actionLabel,
    this.onAction,
  }) : id = DateTime.now().microsecondsSinceEpoch;

  final int id;
  final String message;
  final AppToastKind kind;
  final Duration duration;
  final String? actionLabel;
  final VoidCallback? onAction;
}

/// App-weite Meldungen („Gespeichert“ usw.) als gläserne Pille unten über der Navbar.
///
/// Angezeigt von [AppToastHost] (in `app.dart` im globalen Overlay neben Navbar und
/// Mini-Player). Aufgerufen über `SnackBarUtils` – Screens müssen nichts ändern.
class AppToast {
  AppToast._();

  static final current = ValueNotifier<AppToastData?>(null);
  static Timer? _timer;

  static void show(
    String message, {
    AppToastKind kind = AppToastKind.success,
    Duration duration = const Duration(seconds: 3),
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    _timer?.cancel();
    final data = AppToastData(
      message: message,
      kind: kind,
      duration: duration,
      actionLabel: actionLabel,
      onAction: onAction,
    );
    current.value = data;
    _timer = Timer(duration, () {
      if (current.value?.id == data.id) current.value = null;
    });
  }

  static void hide() {
    _timer?.cancel();
    current.value = null;
  }
}

/// Zeigt die aktuelle [AppToast]-Meldung, [bottom] Pixel über dem unteren Rand.
class AppToastHost extends StatelessWidget {
  const AppToastHost({super.key, required this.bottom});

  final double bottom;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppToastData?>(
      valueListenable: AppToast.current,
      builder: (context, data, _) {
        return AnimatedPositioned(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
          left: 20,
          right: 20,
          bottom: bottom,
          child: IgnorePointer(
            ignoring: data == null,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 260),
              switchInCurve: Curves.easeOutBack,
              switchOutCurve: Curves.easeIn,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween(begin: const Offset(0, 0.4), end: Offset.zero).animate(animation),
                  child: ScaleTransition(
                    scale: Tween(begin: 0.92, end: 1.0).animate(animation),
                    child: child,
                  ),
                ),
              ),
              child: data == null
                  ? const SizedBox.shrink(key: ValueKey('none'))
                  : Center(key: ValueKey(data.id), child: _ToastPill(data: data)),
            ),
          ),
        );
      },
    );
  }
}

class _ToastPill extends StatelessWidget {
  const _ToastPill({required this.data});

  final AppToastData data;

  static const _green = Color(0xFF22A45D);
  static const _red = Color(0xFFD93A3A);

  @override
  Widget build(BuildContext context) {
    final isError = data.kind == AppToastKind.error;
    final tint = isError ? _red : _green;

    return Semantics(
      liveRegion: true,
      child: Material(
        type: MaterialType.transparency,
        child: GestureDetector(
          // Wischen oder Tippen schließt die Meldung
          onTap: data.onAction == null ? AppToast.hide : null,
          onVerticalDragEnd: (_) => AppToast.hide(),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 520),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(100),
              boxShadow: [
                BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 18, offset: const Offset(0, 6)),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(100),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                child: Container(
                  padding: EdgeInsets.fromLTRB(14, 11, data.actionLabel != null ? 8 : 20, 11),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(100),
                    // „Liquid glass“: durchscheinende Tönung mit hellem Glanz oben
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color.alphaBlend(Colors.white.withValues(alpha: 0.18), tint.withValues(alpha: 0.80)),
                        tint.withValues(alpha: 0.70),
                      ],
                    ),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.35), width: 1.2),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.25),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          isError ? Icons.priority_high_rounded : Icons.check_rounded,
                          size: 17,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          data.message,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: AppFonts.uiStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                            height: 1.3,
                          ),
                        ),
                      ),
                      if (data.actionLabel != null) ...[
                        const SizedBox(width: 6),
                        TextButton(
                          onPressed: () {
                            AppToast.hide();
                            data.onAction?.call();
                          },
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.white,
                            backgroundColor: Colors.white.withValues(alpha: 0.22),
                            shape: const StadiumBorder(),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            minimumSize: const Size(0, 34),
                          ),
                          child: Text(
                            data.actionLabel!,
                            style: AppFonts.uiStyle(fontSize: 14, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
