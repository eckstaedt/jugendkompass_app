import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Selected category of the podcast page (category id, null = all).
final selectedPodcastCategoryProvider = StateProvider<String?>((ref) => null);

/// Provider for podcast search query
final podcastSearchQueryProvider = StateProvider<String>((ref) => '');
