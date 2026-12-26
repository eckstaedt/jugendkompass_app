import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Loads [provider] once. A provider that failed before (no internet) keeps its
/// error until the app restarts, so it is asked again here.
Future<T> readFresh<T>(WidgetRef ref, FutureProvider<T> provider) {
  if (ref.read(provider).hasError) ref.invalidate(provider);
  return ref.read(provider.future);
}
