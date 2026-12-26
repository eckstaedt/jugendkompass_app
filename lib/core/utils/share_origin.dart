import 'package:flutter/widgets.dart';

/// iPads open the share sheet as a bubble and need a place for it, otherwise
/// sharing fails there. Uses the middle of the screen.
Rect shareOrigin() {
  final view = WidgetsBinding.instance.platformDispatcher.views.first;
  final size = view.physicalSize / view.devicePixelRatio;
  return Rect.fromCenter(center: size.center(Offset.zero), width: 2, height: 2);
}
