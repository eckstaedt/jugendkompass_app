import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/core/config/app_fonts.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/core/utils/localized_format.dart';
import 'package:jugendkompass_app/core/utils/snackbar_utils.dart';
import 'package:jugendkompass_app/data/models/feedback_thread.dart';
import 'package:jugendkompass_app/domain/providers/audio_player_provider.dart';
import 'package:jugendkompass_app/domain/providers/feedback_threads_provider.dart';
import 'package:jugendkompass_app/domain/providers/language_provider.dart';
import 'package:jugendkompass_app/presentation/navigation/mini_player_overlay.dart' show kFeedbackChatRouteName;
import 'package:jugendkompass_app/presentation/widgets/common/error_view.dart';
import 'package:jugendkompass_app/presentation/widgets/common/skeleton_loading.dart';
import 'package:jugendkompass_app/presentation/widgets/feedback/feedback_sheet.dart';

/// Settings → Feedback: write a new one, and everything written before with
/// the replies of the team.
class FeedbackScreen extends ConsumerWidget {
  const FeedbackScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(languageProvider);
    final threads = ref.watch(feedbackThreadsProvider);
    final bottom = ref.watch(currentAudioProvider) != null
        ? DesignTokens.overlayPaddingWithMiniPlayer
        : DesignTokens.overlayPaddingBase;

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('feedback_menu')), centerTitle: true),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(feedbackThreadsProvider);
          await ref.read(feedbackThreadsProvider.future).then((_) {}, onError: (_) {});
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(DesignTokens.paddingHorizontal, 12, DesignTokens.paddingHorizontal, bottom),
          children: [
            FilledButton.icon(
              onPressed: () => showFeedbackSheet(context),
              style: FilledButton.styleFrom(
                backgroundColor: DesignTokens.primaryRed,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(DesignTokens.radiusButtons)),
              ),
              icon: const Icon(Icons.edit_rounded, size: 20),
              label: Text(
                context.tr('feedback_new'),
                style: AppFonts.uiStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 20),
            ...threads.when(
              skipLoadingOnRefresh: true,
              skipLoadingOnReload: true,
              loading: () => const [SizedBox(height: 320, child: ContentListSkeleton())],
              error: (e, _) => [
                ErrorView(message: '$e', onRetry: () => ref.invalidate(feedbackThreadsProvider)),
              ],
              data: (list) => list.isEmpty
                  ? [const _Empty()]
                  : [for (final t in list) _ThreadTile(thread: t)],
            ),
          ],
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final color = DesignTokens.getTextSecondary(Theme.of(context).brightness);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 40),
      child: Column(children: [
        Icon(Icons.forum_outlined, size: 48, color: color),
        const SizedBox(height: 14),
        Text(
          context.tr('feedback_list_empty'),
          textAlign: TextAlign.center,
          style: AppFonts.uiStyle(fontSize: 15, height: 1.45, color: color),
        ),
      ]),
    );
  }
}

class _ThreadTile extends StatelessWidget {
  const _ThreadTile({required this.thread});

  final FeedbackThread thread;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final secondary = DesignTokens.getTextSecondary(brightness);
    final unseen = thread.hasUnseenReply;
    final status = unseen
        ? context.tr('feedback_new_reply')
        : thread.hasReply
            ? context.tr('feedback_replied')
            : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: DesignTokens.getCardBackground(brightness),
        borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
            settings: const RouteSettings(name: kFeedbackChatRouteName),
            builder: (_) => FeedbackChatScreen(threadId: thread.id),
          )),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
            child: Row(children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          LocalizedFormat.relativeDay(thread.createdAt),
                          style: AppFonts.uiStyle(fontSize: 13, color: secondary),
                        ),
                        if (thread.rating != null) _Stars(value: thread.rating!, size: 15),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      thread.text ?? context.tr('feedback_only_rating'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.uiStyle(
                        fontSize: 16,
                        height: 1.35,
                        fontWeight: unseen ? FontWeight.w700 : FontWeight.w500,
                        color: DesignTokens.getTextPrimary(brightness),
                      ),
                    ),
                    if (status != null) ...[
                      const SizedBox(height: 8),
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        if (unseen)
                          Container(
                            width: 9,
                            height: 9,
                            margin: const EdgeInsetsDirectional.only(end: 7),
                            decoration: const BoxDecoration(color: DesignTokens.primaryRed, shape: BoxShape.circle),
                          )
                        else
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 5),
                            child: Icon(Icons.reply_rounded, size: 16, color: secondary),
                          ),
                        Flexible(
                          child: Text(
                            status,
                            style: AppFonts.uiStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: unseen ? DesignTokens.getTextPrimary(brightness) : secondary,
                            ),
                          ),
                        ),
                      ]),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.chevron_right_rounded, color: secondary),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Stars extends StatelessWidget {
  const _Stars({required this.value, required this.size, this.color = const Color(0xFFFFB400)});

  final int value;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
        label: '$value / 5',
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 1; i <= 5; i++)
            Icon(i <= value ? Icons.star_rounded : Icons.star_outline_rounded, size: size, color: color),
        ]),
      );
}

/// One feedback as a chat: the own text, the replies of the team, and a field
/// to write back.
class FeedbackChatScreen extends ConsumerStatefulWidget {
  const FeedbackChatScreen({super.key, required this.threadId});

  final String threadId;

  @override
  ConsumerState<FeedbackChatScreen> createState() => _FeedbackChatScreenState();
}

class _FeedbackChatScreenState extends ConsumerState<FeedbackChatScreen> {
  final _input = TextEditingController();
  bool _sending = false;
  String? _markedSeen;

  @override
  void initState() {
    super.initState();
    _input.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await ref.read(feedbackRepositoryProvider).sendMessage(widget.threadId, text);
      if (!mounted) return;
      _input.clear();
      ref.invalidate(feedbackThreadsProvider);
    } catch (e) {
      debugPrint('[Feedback] message failed: $e');
      if (mounted) SnackBarUtils.showError(context, context.tr('feedback_error'));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// Opened = read: once per newest reply.
  void _markSeen(FeedbackThread thread) {
    if (!thread.hasUnseenReply || _markedSeen == thread.messages.last.id) return;
    _markedSeen = thread.messages.last.id;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      try {
        await ref.read(feedbackRepositoryProvider).markSeen(thread.id);
        if (mounted) ref.invalidate(feedbackThreadsProvider);
      } catch (e) {
        debugPrint('[Feedback] mark seen failed: $e');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final secondary = DesignTokens.getTextSecondary(brightness);
    final threads = ref.watch(feedbackThreadsProvider);
    final thread = threads.valueOrNull
        ?.where((t) => t.id == widget.threadId)
        .firstOrNull;
    if (thread != null) _markSeen(thread);

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('feedback_team')), centerTitle: true),
      body: thread == null && threads.isLoading
          ? const ContentListSkeleton() // opened from a push: list still loading
          : thread == null
          ? ErrorView(
              message: context.tr('error_loading'),
              onRetry: () => ref.invalidate(feedbackThreadsProvider),
            )
          : Column(children: [
              Expanded(
                // Reversed: opens at the newest message and stays there.
                child: ListView(
                  reverse: true,
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                  children: [
                    for (final m in thread.messages.reversed)
                      _Bubble(fromTeam: m.fromTeam, text: m.text, time: m.createdAt),
                    if (!thread.hasReply)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                        child: Text(
                          context.tr('feedback_no_reply'),
                          textAlign: TextAlign.center,
                          style: AppFonts.uiStyle(fontSize: 13, height: 1.4, color: secondary),
                        ),
                      ),
                    _Bubble(
                      fromTeam: false,
                      heading: context.tr('feedback_given'),
                      rating: thread.rating,
                      text: thread.text ?? context.tr('feedback_only_rating'),
                      time: thread.createdAt,
                    ),
                  ],
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 8, 10),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Expanded(
                      child: TextField(
                        controller: _input,
                        enabled: !_sending,
                        minLines: 1,
                        maxLines: 5,
                        maxLength: 4000,
                        textCapitalization: TextCapitalization.sentences,
                        style: AppFonts.uiStyle(fontSize: 16, color: DesignTokens.getTextPrimary(brightness)),
                        decoration: InputDecoration(
                          hintText: context.tr('feedback_write'),
                          hintStyle: AppFonts.uiStyle(fontSize: 16, color: secondary),
                          counterText: '',
                          filled: true,
                          fillColor: DesignTokens.getCardBackground(brightness),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton.filled(
                      tooltip: context.tr('feedback_send'),
                      onPressed: _sending || _input.text.trim().isEmpty ? null : _send,
                      style: IconButton.styleFrom(
                        backgroundColor: DesignTokens.primaryRed,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(48, 48),
                      ),
                      icon: _sending
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                            )
                          : const Icon(Icons.arrow_upward_rounded),
                    ),
                  ]),
                ),
              ),
            ]),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.fromTeam, required this.text, required this.time, this.heading, this.rating});

  final bool fromTeam;
  final String text;
  final DateTime time;
  final String? heading;
  final int? rating;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final secondary = DesignTokens.getTextSecondary(brightness);
    final textColor = fromTeam ? DesignTokens.getTextPrimary(brightness) : Colors.white;
    const round = Radius.circular(20), tip = Radius.circular(6);
    return Align(
      alignment: fromTeam ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.8),
        margin: const EdgeInsets.only(bottom: 14),
        child: Column(
          crossAxisAlignment: fromTeam ? CrossAxisAlignment.start : CrossAxisAlignment.end,
          children: [
            if (fromTeam)
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 6, bottom: 4),
                child: Text(
                  context.tr('feedback_team'),
                  style: AppFonts.uiStyle(fontSize: 12, fontWeight: FontWeight.w600, color: secondary),
                ),
              ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
              decoration: BoxDecoration(
                color: fromTeam ? DesignTokens.getCardBackground(brightness) : DesignTokens.primaryRed,
                borderRadius: BorderRadiusDirectional.only(
                  topStart: round,
                  topEnd: round,
                  bottomStart: fromTeam ? tip : round,
                  bottomEnd: fromTeam ? round : tip,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (heading != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        heading!,
                        style: AppFonts.uiStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: textColor.withValues(alpha: 0.8),
                        ),
                      ),
                    ),
                  if (rating != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: _Stars(value: rating!, size: 18, color: textColor),
                    ),
                  SelectableText(
                    text,
                    style: AppFonts.uiStyle(fontSize: 16, height: 1.4, color: textColor),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 6, right: 6),
              child: Text(
                LocalizedFormat.chatTime(time),
                style: AppFonts.uiStyle(fontSize: 11, color: secondary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
