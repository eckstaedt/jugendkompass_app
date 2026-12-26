import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/data/models/feedback_thread.dart';
import 'package:jugendkompass_app/data/repositories/feedback_repository.dart';

final feedbackRepositoryProvider = Provider<FeedbackRepository>((ref) => FeedbackRepository());

/// The feedbacks of this device with the replies of the team.
final feedbackThreadsProvider = FutureProvider<List<FeedbackThread>>((ref) {
  // Replies written while the app was in the background.
  final lifecycle = AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(lifecycle.dispose);
  return ref.watch(feedbackRepositoryProvider).loadThreads();
});

/// A reply of the team is waiting (red dot in the navbar and settings).
/// Devices that never wrote feedback do not ask the server.
final feedbackReplyWaitingProvider = Provider<bool>((ref) {
  if (!ref.watch(feedbackRepositoryProvider).hasKey) return false;
  final threads = ref.watch(feedbackThreadsProvider).valueOrNull;
  return threads?.any((t) => t.hasUnseenReply) ?? false;
});
