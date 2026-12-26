import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Today's date (midnight). Changes when a new day begins while the app is
/// open, or when the app comes back from the background on another day, so
/// everything "of the day" (verse, impulses, Bible plan) reloads.
class CurrentDayNotifier extends StateNotifier<DateTime> with WidgetsBindingObserver {
  CurrentDayNotifier({DateTime Function()? clock})
      : _clock = clock ?? DateTime.now,
        super(_dayOf((clock ?? DateTime.now)())) {
    WidgetsBinding.instance.addObserver(this);
    _schedule();
  }

  final DateTime Function() _clock;
  Timer? _timer;

  static DateTime _dayOf(DateTime t) => DateTime(t.year, t.month, t.day);

  /// Checks the date again.
  void refresh() {
    final day = _dayOf(_clock());
    if (day != state) state = day;
    _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    final now = _clock();
    final next = DateTime(now.year, now.month, now.day + 1);
    _timer = Timer(next.difference(now) + const Duration(seconds: 1), refresh);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refresh();
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

final currentDayProvider =
    StateNotifierProvider<CurrentDayNotifier, DateTime>((ref) => CurrentDayNotifier());
