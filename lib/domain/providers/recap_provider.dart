import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/data/models/recap_data.dart';
import 'package:jugendkompass_app/domain/providers/collection_provider.dart';
import 'package:jugendkompass_app/domain/providers/current_day_provider.dart';
import 'package:jugendkompass_app/domain/providers/favorite_verses_provider.dart';
import 'package:jugendkompass_app/domain/providers/read_history_provider.dart';

final recapProvider = Provider<RecapData>((ref) => RecapData.from(
      history: ref.watch(readHistoryProvider),
      favoriteVerses: ref.watch(favoriteVersesProvider),
      collection: ref.watch(collectionProvider),
    ));

/// Card on the home screen: until 31 January 2027, and only with something to show.
final recapCardVisibleProvider = Provider<bool>(
    (ref) => RecapData.visibleOn(ref.watch(currentDayProvider)) && ref.watch(recapProvider).total > 0);
