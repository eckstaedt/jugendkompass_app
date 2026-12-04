import 'package:flutter/material.dart';
import 'package:jugendkompass_app/presentation/widgets/toast/app_toast.dart';

/// Einheitliche Meldungen in der ganzen App.
///
/// Alle Meldungen erscheinen als gläserne Pille unten über der Navbar
/// (bzw. über dem Mini-Player), siehe [AppToast]. Normale Meldungen sind grün,
/// Fehler rot.
class SnackBarUtils {
  SnackBarUtils._();

  /// Zeigt eine Meldung. [backgroundColor] in Rot (oder [isError]) macht daraus
  /// eine Fehlermeldung; [topPosition] wird nicht mehr verwendet (immer unten).
  static void show(
    BuildContext context,
    String message, {
    Color? backgroundColor,
    Duration duration = const Duration(seconds: 3),
    SnackBarAction? action,
    bool topPosition = true,
    bool isError = false,
  }) {
    AppToast.show(
      message,
      kind: isError || _isRed(backgroundColor) ? AppToastKind.error : AppToastKind.success,
      duration: action != null && duration < const Duration(seconds: 4)
          ? const Duration(seconds: 4)
          : duration,
      actionLabel: action?.label,
      onAction: action?.onPressed,
    );
  }

  /// Fehlermeldung (rote Pille)
  static void showError(BuildContext context, String message) {
    show(context, message, isError: true);
  }

  /// Erfolgsmeldung (grüne Pille)
  static void showSuccess(BuildContext context, String message) {
    show(context, message);
  }

  /// Wie [showSuccess] (früher: unten statt oben – jetzt sind alle unten).
  static void showSuccessBottom(BuildContext context, String message) {
    show(context, message);
  }

  static bool _isRed(Color? color) {
    if (color == null) return false;
    final hsl = HSLColor.fromColor(color);
    return (hsl.hue < 20 || hsl.hue > 340) && hsl.saturation > 0.4;
  }
}
