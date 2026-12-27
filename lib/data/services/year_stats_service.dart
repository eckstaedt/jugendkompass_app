import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener, AppLifecycleState, WidgetsBinding;
import 'package:just_audio/just_audio.dart' show ProcessingState;
import 'package:jugendkompass_app/data/services/audio_service.dart';
import 'package:jugendkompass_app/data/services/user_preferences_service.dart';

/// What is counted per day. The short name is stored, so never change it.
enum YearStat {
  opens('o'),
  appSeconds('t'),
  audioSeconds('a'),
  videoSeconds('v'),
  contents('c'),
  bibleChapters('b'),
  shares('s');

  const YearStat(this.key);
  final String key;
}

/// Counts the use of the app for the yearly recaps from 2027 on (the first one
/// only had the read history). **Everything stays on the device**: nothing in
/// here is ever sent, on purpose. What somebody reads in a Christian app says
/// a lot about their faith, and many users are young.
///
/// One JSON per year in SharedPreferences (`year_stats_2027`):
/// `days`: "0131" → {stat: number}, `topics`: category → opened contents,
/// `audios`: id → {title, seconds}. "Daten löschen" removes it.
class YearStatsService {
  YearStatsService({DateTime Function()? clock}) : _now = clock ?? DateTime.now;

  static final YearStatsService instance = YearStatsService();

  static String storageKey(int year) => 'year_stats_$year';

  final DateTime Function() _now;
  final _app = Stopwatch();
  final _audio = Stopwatch();
  final _video = Stopwatch();
  String? _audioId, _audioTitle;

  int? _year;
  Map<String, dynamic> _data = {};
  Timer? _timer;
  // Kept so that it is not garbage collected.
  // ignore: unused_field
  AppLifecycleListener? _lifecycle;
  bool _started = false;

  /// Starts counting. Called once, after the preferences are loaded.
  void start() {
    if (_started) return;
    _started = true;
    // Not when only the car started the app, without a window.
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) _resumed();
    _lifecycle = AppLifecycleListener(onResume: _resumed, onPause: _paused);
    AudioService.instance.playerStateStream.listen((s) {
      final audio = AudioService.instance.currentAudio;
      audioPlaying(s.playing && s.processingState == ProcessingState.ready && audio != null, id: audio?.id, title: audio?.title ?? audio?.post?.title);
    }, onError: (Object _) {});
  }

  void _resumed() {
    if (_app.isRunning) return;
    _app.start();
    add(YearStat.opens);
    _tick();
  }

  void _paused() {
    _app.stop();
    flush();
    _tick();
  }

  /// Saves once a minute while something is being measured: the app can be
  /// ended by the system at any time.
  void _tick() {
    final measuring = _app.isRunning || _audio.isRunning || _video.isRunning;
    if (!measuring) {
      _timer?.cancel();
      _timer = null;
    } else {
      _timer ??= Timer.periodic(const Duration(minutes: 1), (_) => flush());
    }
  }

  void audioPlaying(bool playing, {String? id, String? title}) {
    if (id != _audioId) _collect(); // belongs to the audio before
    _audioId = id;
    _audioTitle = title;
    playing ? _audio.start() : _audio.stop();
    if (_started) _tick();
  }

  void videoPlaying(bool playing) {
    playing ? _video.start() : _video.stop();
    if (_started) _tick();
  }

  /// Names of the categories of an opened article.
  void topics(Iterable<String> names) {
    _load(_now().year);
    for (final t in names) {
      if (t.trim().isNotEmpty) _count(_section('topics'), t.trim(), 1);
    }
    _save();
  }

  void add(YearStat stat, [int n = 1]) {
    if (n <= 0) return;
    final now = _now();
    _load(now.year);
    final day = '${now.month}'.padLeft(2, '0') + '${now.day}'.padLeft(2, '0');
    final days = _section('days');
    _count((days[day] ??= <String, dynamic>{}) as Map<String, dynamic>, stat.key, n);
    _save();
  }

  /// Moves the measured time into the counters.
  void flush() => _collect();

  void _collect() {
    int take(Stopwatch w) {
      final s = w.elapsed.inSeconds;
      if (s > 0) w.reset(); // goes on running if it was running
      return s;
    }

    add(YearStat.appSeconds, take(_app));
    add(YearStat.videoSeconds, take(_video));
    final heard = take(_audio);
    if (heard == 0) return;
    add(YearStat.audioSeconds, heard);
    final id = _audioId;
    if (id == null) return;
    final audio = (_section('audios')[id] ??= <String, dynamic>{}) as Map<String, dynamic>;
    if (_audioTitle != null) audio['title'] = _audioTitle;
    _count(audio, 'seconds', heard);
    _save();
  }

  /// Sum of a [stat] over [year].
  int total(YearStat stat, int year) {
    _load(year);
    return _section('days').values.fold(0, (sum, d) => sum + (((d as Map)[stat.key] as num?)?.toInt() ?? 0));
  }

  Map<String, dynamic> dataOf(int year) {
    _load(year);
    return _data;
  }

  /// "Daten löschen": forgets what is in memory (the preferences are cleared
  /// separately, before this).
  void forget() {
    _year = null;
    _data = {};
    for (final w in [_app, _audio, _video]) {
      w.reset();
    }
  }

  Map<String, dynamic> _section(String name) {
    if (_year == null) _load(_now().year);
    return (_data[name] ??= <String, dynamic>{}) as Map<String, dynamic>;
  }

  static void _count(Map<String, dynamic> map, String key, int n) =>
      map[key] = ((map[key] as num?)?.toInt() ?? 0) + n;

  void _load(int year) {
    if (_year == year) return;
    _year = year;
    _data = {};
    try {
      final raw = UserPreferencesService.instance.getString(storageKey(year));
      if (raw != null) _data = jsonDecode(raw) as Map<String, dynamic>;
    } catch (e) {
      debugPrint('[YearStats] load: $e');
    }
  }

  void _save() {
    final year = _year;
    if (year == null) return;
    try {
      unawaited(UserPreferencesService.instance
          .setString(storageKey(year), jsonEncode(_data))
          .catchError((Object e) => debugPrint('[YearStats] save: $e')));
    } catch (e) {
      // Counting must never disturb the app.
      debugPrint('[YearStats] save: $e');
    }
  }
}
