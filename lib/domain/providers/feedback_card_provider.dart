import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Feedback-Karte oben in den Einstellungen: alle 4 Wochen sichtbar.
///
/// Wegklicken (X) oder Feedback senden blendet sie für [interval] aus. Solange sie
/// sichtbar ist, zeigt die Navbar am Menü-Symbol einen roten Punkt.
class FeedbackCardNotifier extends StateNotifier<bool> with WidgetsBindingObserver {
  FeedbackCardNotifier({DateTime Function()? clock})
      : _clock = clock ?? DateTime.now,
        super(false) {
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  static const prefsKey = 'feedback_card_snoozed_at';
  static const interval = Duration(days: 28);

  final DateTime Function() _clock;

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final ms = prefs.getInt(prefsKey);
    final due = ms == null ||
        _clock().difference(DateTime.fromMillisecondsSinceEpoch(ms)) >= interval;
    if (mounted) state = due;
  }

  /// Nach dem App-Start/Fortsetzen erneut prüfen (z. B. nach 4 Wochen im Hintergrund).
  Future<void> refresh() => _load();

  /// Karte für 4 Wochen ausblenden (X gedrückt oder Feedback gesendet).
  Future<void> snooze() async {
    state = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(prefsKey, _clock().millisecondsSinceEpoch);
  }
}

final feedbackCardProvider = StateNotifierProvider<FeedbackCardNotifier, bool>(
  (ref) => FeedbackCardNotifier(),
);
