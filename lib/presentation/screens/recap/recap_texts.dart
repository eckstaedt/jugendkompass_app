import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/data/models/read_history_item_model.dart';
import 'package:jugendkompass_app/data/models/recap_data.dart';

String get _lang => AppTranslations.currentLanguage.locale.languageCode;

/// Month on its own ("Mai"); [inSentence] = the form after "since" (ru, pl).
String recapMonth(int month, {bool inSentence = false}) {
  final date = DateTime(RecapData.year, month);
  // Only next to a day the month has its inflected form ("1 мая").
  if (inSentence) return DateFormat('d MMMM', _lang).format(date).replaceFirst(RegExp(r'^\d+\s*'), '');
  final name = DateFormat('LLLL', _lang).format(date);
  return name.isEmpty ? name : name[0].toUpperCase() + name.substring(1);
}

String recapMonthLetter(int month) => DateFormat('LLLLL', _lang).format(DateTime(RecapData.year, month));

String recapTypeLabel(ReadContentType t) => switch (t) {
      ReadContentType.post => AppTranslations.t('recap_posts'),
      ReadContentType.impulse => AppTranslations.t('recap_impulses'),
      ReadContentType.video => AppTranslations.t('recap_videos'),
      ReadContentType.audio => AppTranslations.t('recap_audios'),
      ReadContentType.message => AppTranslations.t('recap_messages'),
      ReadContentType.poll => AppTranslations.t('recap_polls'),
    };

IconData recapTypeIcon(ReadContentType t) => switch (t) {
      ReadContentType.post => Icons.article_rounded,
      ReadContentType.impulse => Icons.bolt_rounded,
      ReadContentType.video => Icons.play_circle_rounded,
      ReadContentType.audio => Icons.headphones_rounded,
      ReadContentType.message => Icons.chat_bubble_rounded,
      ReadContentType.poll => Icons.how_to_vote_rounded,
    };

/// Name, sentence, icon.
(String, String, IconData) recapPersona(RecapType t) => switch (t) {
      RecapType.reader => (
          AppTranslations.t('recap_reader'),
          AppTranslations.t('recap_reader_text'),
          Icons.menu_book_rounded
        ),
      RecapType.listener => (
          AppTranslations.t('recap_listener'),
          AppTranslations.t('recap_listener_text'),
          Icons.headphones_rounded
        ),
      RecapType.viewer => (
          AppTranslations.t('recap_viewer'),
          AppTranslations.t('recap_viewer_text'),
          Icons.smart_display_rounded
        ),
      RecapType.explorer => (
          AppTranslations.t('recap_explorer'),
          AppTranslations.t('recap_explorer_text'),
          Icons.explore_rounded
        ),
    };

(String, String, IconData) recapTime(RecapTime t) => switch (t) {
      RecapTime.morning => (
          AppTranslations.t('recap_morning'),
          AppTranslations.t('recap_morning_text'),
          Icons.wb_twilight_rounded
        ),
      RecapTime.day => (
          AppTranslations.t('recap_day'),
          AppTranslations.t('recap_day_text'),
          Icons.wb_sunny_rounded
        ),
      RecapTime.evening => (
          AppTranslations.t('recap_evening'),
          AppTranslations.t('recap_evening_text'),
          Icons.nights_stay_rounded
        ),
      RecapTime.night => (
          AppTranslations.t('recap_night'),
          AppTranslations.t('recap_night_text'),
          Icons.dark_mode_rounded
        ),
    };
