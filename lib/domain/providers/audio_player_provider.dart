import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:jugendkompass_app/domain/providers/current_day_provider.dart';
import 'package:jugendkompass_app/data/models/audio_model.dart';
import 'package:jugendkompass_app/data/models/read_history_item_model.dart';
import 'package:jugendkompass_app/data/repositories/audio_repository.dart';
import 'package:jugendkompass_app/data/services/audio_service.dart';
import 'package:jugendkompass_app/data/services/media_notification_service.dart';
import 'package:jugendkompass_app/core/services/car_library.dart';
import 'package:jugendkompass_app/domain/providers/read_history_provider.dart';
import 'package:jugendkompass_app/data/services/web_media_session_handler.dart';
import 'package:jugendkompass_app/domain/providers/supabase_provider.dart';
import 'package:jugendkompass_app/domain/providers/language_provider.dart';
import 'package:jugendkompass_app/presentation/navigation/mini_player_overlay.dart' show currentAudioNotifier;

final audioRepositoryProvider = Provider<AudioRepository>((ref) {
  final supabase = ref.watch(supabaseProvider);
  return AudioRepository(supabase);
});

final audioServiceProvider = Provider<AudioService>((ref) {
  final service = AudioService.instance;
  // Keep Riverpod in sync when the service auto-advances to the next track.
  service.onTrackChanged = (newIndex, newAudio) {
    ref.read(currentQueueIndexProvider.notifier).state = newIndex;
    ref.read(currentAudioProvider.notifier).state = newAudio;
    // Mark auto-advanced audio as listened
    if (newAudio != null) {
      _markAsListened(ref.read(readHistoryProvider.notifier), newAudio);
    }
  };
  // Reset state when playback completes (no next track)
  service.onPlaybackComplete = () {
    // Stop playback and clear audio state
    service.stop();
    service.clearQueue();
    ref.read(currentAudioProvider.notifier).state = null;
    ref.read(audioQueueProvider.notifier).state = [];
    ref.read(currentQueueIndexProvider.notifier).state = 0;
    currentAudioNotifier.value = null;
  };
  return service;
});

/// Marks [audio] as listened (call it wherever the user starts one).
void markAudioAsListened(WidgetRef ref, AudioModel audio) =>
    _markAsListened(ref.read(readHistoryProvider.notifier), audio);

void _markAsListened(ReadHistoryNotifier history, AudioModel audio) {
  // Videos played as sound in the car are stored under their URL, like in the app.
  final isVideo = CarLibrary.videoById(audio.id) != null;
  history.markAsRead(
    isVideo ? audio.audioUrl : audio.id,
    isVideo ? ReadContentType.video : ReadContentType.audio,
    title: audio.title ?? audio.post?.title,
    imageUrl: audio.imageUrl,
  );
}

/// Shows the state of the audio service (queue, position, current audio).
void _syncAudioState(WidgetRef ref, AudioService service) {
  ref.read(audioQueueProvider.notifier).state = List<AudioModel>.from(service.queue);
  ref.read(currentQueueIndexProvider.notifier).state = service.currentQueueIndex;
  ref.read(currentAudioProvider.notifier).state = service.currentAudio;
  currentAudioNotifier.value = service.currentAudio;
}

/// Adds [audio] to the queue; starts it when nothing is playing. The future
/// ends only after playback in that case, so do not wait for it before
/// showing a message.
Future<void> enqueueAudio(WidgetRef ref, AudioModel audio) {
  final service = ref.read(audioServiceProvider);
  final added = service.addToQueue(audio);
  _syncAudioState(ref, service);
  return added;
}

/// Removes one entry of the queue.
void removeQueuedAudio(WidgetRef ref, int index) {
  final service = ref.read(audioServiceProvider)..removeFromQueue(index);
  _syncAudioState(ref, service);
}

/// Empties the queue, the current audio goes on.
Future<void> clearUpcomingAudios(WidgetRef ref) {
  final service = ref.read(audioServiceProvider);
  final done = service.clearUpcoming();
  _syncAudioState(ref, service);
  return done;
}

/// Stops playback and closes the mini player.
Future<void> closeAudio(WidgetRef ref) async {
  final service = ref.read(audioServiceProvider);
  final stopped = service.stop();
  service.clearQueue();
  _syncAudioState(ref, service);
  await stopped;
}

final mediaNotificationServiceProvider = Provider<MediaNotificationService>((ref) {
  return MediaNotificationService();
});

final webMediaSessionHandlerProvider = Provider<WebMediaSessionHandler>((ref) {
  return WebMediaSessionHandler();
});

final audioListProvider = FutureProvider<List<AudioModel>>((ref) async {
  ref.watch(currentDayProvider); // new day, new content
  final repository = ref.watch(audioRepositoryProvider);
  final language = ref.watch(languageProvider).locale.languageCode;
  return await repository.getAudioListLocalized(language);
});

/// Article texts of the audios (audio id → body), loaded only when searching.
final audioBodiesProvider = FutureProvider<Map<String, String>>((ref) async {
  final repository = ref.watch(audioRepositoryProvider);
  final language = ref.watch(languageProvider).locale.languageCode;
  return repository.getAudioBodies(language);
});

final currentAudioProvider = StateProvider<AudioModel?>((ref) => null);

final isPlayingProvider = Provider<bool>((ref) {
  final playerState = ref.watch(audioPlayerStateProvider);
  return playerState.when(
    data: (state) => state.playing,
    loading: () => false,
    error: (_, _) => false,
  );
});

final audioPositionProvider = StreamProvider<Duration>((ref) {
  final service = ref.watch(audioServiceProvider);
  return service.positionStream;
});

final audioDurationProvider = StreamProvider<Duration?>((ref) {
  final service = ref.watch(audioServiceProvider);
  return service.durationStream;
});

final audioPlayerStateProvider = StreamProvider<PlayerState>((ref) {
  final service = ref.watch(audioServiceProvider);
  return service.playerStateStream;
});

// Queue management providers
final audioQueueProvider = StateProvider<List<AudioModel>>((ref) => []);

final currentQueueIndexProvider = StateProvider<int>((ref) => 0);

/// The extra bottom offset (in logical pixels) that the persistent mini player
/// bar should sit above.  Set to the navbar height on [BottomNavScreen] and
/// reset to 0 on pushed routes.
final miniPlayerBottomOffsetProvider = StateProvider<double>((ref) => 0);

/// Whether the main app navbar should be shown.
/// Defaults to false; set to true by BottomNavScreen when active.
final navBarVisibleProvider = StateProvider<bool>((ref) => false);

final nextAudioProvider = Provider<AudioModel?>((ref) {
  final queue = ref.watch(audioQueueProvider);
  final index = ref.watch(currentQueueIndexProvider);
  if (index < queue.length - 1) {
    return queue[index + 1];
  }
  return null;
});

final previousAudioProvider = Provider<AudioModel?>((ref) {
  final queue = ref.watch(audioQueueProvider);
  final index = ref.watch(currentQueueIndexProvider);
  if (index > 0) {
    return queue[index - 1];
  }
  return null;
});

final hasNextAudioProvider = Provider<bool>((ref) {
  final queue = ref.watch(audioQueueProvider);
  final index = ref.watch(currentQueueIndexProvider);
  return index < queue.length - 1;
});

final hasPreviousAudioProvider = Provider<bool>((ref) {
  final index = ref.watch(currentQueueIndexProvider);
  return index > 0;
});

// Recommended audios provider
final recommendedAudiosProvider = FutureProvider<List<AudioModel>>((ref) async {
  final audioRepository = ref.watch(audioRepositoryProvider);
  final currentQueue = ref.watch(audioQueueProvider);
  final language = ref.watch(languageProvider).locale.languageCode;

  try {
    // Get IDs of all audios currently in the queue
    final queueAudioIds = currentQueue.map((audio) => audio.id).toSet();

    // Get all available audios (fetch more than 10 to ensure we have enough after filtering)
    final allAudios = await audioRepository.getAudioListLocalized(language, limit: 50);

    // Filter out audios that are already in the queue
    final recommendedAudios = allAudios
        .where((audio) => !queueAudioIds.contains(audio.id))
        .toList();

    // Ensure we have at least 10, or return all available if less than 10
    return recommendedAudios;
  } catch (e) {
    // Return empty list on error
    return [];
  }
});

// Media notification update provider
final mediaNotificationProvider = StreamProvider<void>((ref) async* {
  final currentAudio = ref.watch(currentAudioProvider);
  final isPlaying = ref.watch(isPlayingProvider);
  final position = ref.watch(audioPositionProvider);
  final duration = ref.watch(audioDurationProvider);
  final mediaService = ref.watch(mediaNotificationServiceProvider);
  final webHandler = ref.watch(webMediaSessionHandlerProvider);

  // Update notification whenever audio, playing state, position, or duration changes
  position.whenData((pos) {
    duration.whenData((dur) {
      if (currentAudio != null && dur != null) {
        // Update native notification
        mediaService.showPlaybackNotification(
          audio: currentAudio,
          isPlaying: isPlaying,
          position: pos,
          duration: dur,
        );
        // Update web media session
        webHandler.updateMediaSession(
          audio: currentAudio,
          isPlaying: isPlaying,
          position: pos,
          duration: dur,
        );
      } else if (currentAudio == null) {
        mediaService.hidePlaybackNotification();
        webHandler.clear();
      }
    });
  });

  yield* Stream.empty();
});

