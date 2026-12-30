import 'package:flutter/material.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/data/models/story_model.dart';

String storyCircleLabel(StoryCircle c) => switch (c) {
      StoryCircle.news => AppTranslations.t('story_circle_news'),
      StoryCircle.poll => AppTranslations.t('story_circle_poll'),
      StoryCircle.event => AppTranslations.t('story_circle_event'),
      StoryCircle.faith => AppTranslations.t('story_circle_faith'),
      StoryCircle.team => AppTranslations.t('story_circle_team'),
    };

IconData storyCircleIcon(StoryCircle c) => switch (c) {
      StoryCircle.news => Icons.campaign_rounded,
      StoryCircle.poll => Icons.how_to_vote_rounded,
      StoryCircle.event => Icons.event_rounded,
      StoryCircle.faith => Icons.menu_book_rounded,
      StoryCircle.team => Icons.groups_rounded,
    };

/// "vor 3 Std."
String storyAge(DateTime postedAt) {
  final age = DateTime.now().difference(postedAt);
  if (age.inMinutes < 1) return AppTranslations.t('story_just_now');
  return age.inMinutes < 60
      ? AppTranslations.t('story_minutes_ago').replaceAll('{count}', '${age.inMinutes}')
      : AppTranslations.t('story_hours_ago').replaceAll('{count}', '${age.inHours}');
}
