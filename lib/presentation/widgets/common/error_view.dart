import 'package:flutter/material.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/presentation/widgets/common/offline_audios_button.dart';

class ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback? onRetry;

  const ErrorView({
    super.key,
    required this.message,
    this.onRetry,
  });

  /// Network problems show a plain "no connection" state.
  static bool isOffline(String m) {
    final t = m.toLowerCase();
    return t.contains('socketexception') || t.contains('failed host lookup') ||
        t.contains('clientexception') || t.contains('network is unreachable') ||
        t.contains('connection refused') || t.contains('connection closed') ||
        t.contains('timed out') || t.contains('timeoutexception') ||
        t.contains('connection reset') || t.contains('connection abort') ||
        t.contains('handshakeexception') || t.contains('xmlhttprequest error');
  }

  /// Text for people instead of the exception.
  static String friendly(Object error) =>
      AppTranslations.t(isOffline('$error') ? 'no_connection' : 'error_loading');

  /// Exceptions end up in [message] in many places: never show them.
  static bool _isTechnical(String m) =>
      RegExp(r'exception|error:|errno|null check|type .* is not', caseSensitive: false).hasMatch(m);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    if (isOffline(message)) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.wifi_off_rounded, size: 52, color: colorScheme.onSurfaceVariant),
              const SizedBox(height: 14),
              Text(AppTranslations.t('no_connection'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 20),
              const OfflineAudiosButton(),
              if (onRetry != null) ...[
                TextButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh),
                  label: Text(AppTranslations.t('try_again')),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline,
              size: 64,
              color: colorScheme.error,
            ),
            const SizedBox(height: 16),
            Text(
              AppTranslations.t('error'),
              style: theme.textTheme.headlineSmall?.copyWith(
                color: colorScheme.error,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _isTechnical(message) ? AppTranslations.t('error_loading') : message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: Text(AppTranslations.t('try_again')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
