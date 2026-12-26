import 'package:jugendkompass_app/presentation/widgets/common/error_view.dart';
import 'package:jugendkompass_app/presentation/widgets/common/skeleton_loading.dart';
import 'package:flutter/material.dart';
import 'dart:ui';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/data/models/poll_model.dart';
import 'package:jugendkompass_app/domain/providers/poll_provider.dart';
import 'package:jugendkompass_app/domain/providers/read_history_provider.dart';
import 'package:jugendkompass_app/data/models/read_history_item_model.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';
import 'package:jugendkompass_app/core/services/content_share_service.dart';
import 'package:jugendkompass_app/core/utils/snackbar_utils.dart';

class PollDetailScreen extends ConsumerStatefulWidget {
  final PollModel poll;

  const PollDetailScreen({
    super.key,
    required this.poll,
  });

  @override
  ConsumerState<PollDetailScreen> createState() => _PollDetailScreenState();
}

class _PollDetailScreenState extends ConsumerState<PollDetailScreen> {
  String? _selectedOptionId;

  @override
  void initState() {
    super.initState();
    // Mark poll as read when opened
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(readHistoryProvider.notifier).markAsRead(
        widget.poll.id,
        ReadContentType.poll,
        title: widget.poll.question,
      );
    });
  }

  Future<void> _submitVote() async {
    if (_selectedOptionId == null) return;

    try {
      await ref.read(pollVoteNotifierProvider.notifier).submitVote(
        widget.poll.id,
        _selectedOptionId!,
      );

      if (mounted) {
        SnackBarUtils.showSuccess(context, context.tr('voted'));
      }
    } catch (e) {
      if (mounted) {
        SnackBarUtils.showError(
          context,
          e.toString().contains('bereits') || e.toString().contains('already')
              ? context.tr('already_voted')
              : context.tr('poll_vote_error'),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    // Watch the poll to get updated data
    final pollAsync = ref.watch(pollByIdProvider(widget.poll.id));

    // Check if user has voted
    final userVoteAsync = ref.watch(userVoteProvider(widget.poll.id));
    final hasVoted = userVoteAsync.value != null;
    final votedOptionId = userVoteAsync.value?.optionId;

    // Watch vote submission state
    final voteState = ref.watch(pollVoteNotifierProvider);
    final isSubmitting = voteState.isLoading;

    final currentPoll = pollAsync.value ?? widget.poll;

    return Scaffold(
      backgroundColor: DesignTokens.getAppBackground(brightness),
      appBar: AppBar(
        title: Text(context.tr('poll_badge')),
        backgroundColor: DesignTokens.getCardBackground(brightness),
        elevation: 0,
        actions: [
          IconButton(
            tooltip: context.tr('share'),
            icon: const Icon(Icons.share_outlined),
            onPressed: () {
              ContentShareService.shareContent(
                contentType: 'poll',
                contentId: currentPoll.contentId ?? currentPoll.id,
                title: currentPoll.question,
                intro: context.tr('share_intro_poll'),
              );
            },
          ),
        ],
      ),
      body: pollAsync.when(
        data: (poll) {
          if (poll == null) {
            return Center(
              child: Text(
                context.tr('poll_error'),
                style: TextStyle(
                  color: DesignTokens.getTextSecondary(brightness),
                ),
              ),
            );
          }

          // Voted or over: results instead of voting.
          final showResults = hasVoted || poll.hasExpired;

          return SingleChildScrollView(
            padding: EdgeInsets.only(
              left: 16,
              right: 16,
              top: 16,
              bottom: DesignTokens.overlayPaddingBase + 16,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Poll question card
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: DesignTokens.getCardBackground(brightness),
                    borderRadius: BorderRadius.circular(DesignTokens.radiusLargeCards),
                    border: DesignTokens.cardBorder(brightness),
                    boxShadow: [DesignTokens.shadowLargeCard],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        poll.question,
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          color: DesignTokens.getTextPrimary(brightness),
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Icon(
                            Icons.how_to_vote_rounded,
                            size: 18,
                            color: DesignTokens.getTextSecondary(brightness),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${poll.totalVotes} ${context.tr('votes')}',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: DesignTokens.getTextSecondary(brightness),
                            ),
                          ),
                          if (poll.hasExpired && !hasVoted) ...[
                            const SizedBox(width: 12),
                            Flexible(
                              child: Text(
                                context.tr('poll_expired'),
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: DesignTokens.getTextSecondary(brightness),
                                ),
                              ),
                            ),
                          ],
                          if (hasVoted) ...[
                            const SizedBox(width: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: DesignTokens.getSuccessColor(brightness).withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: DesignTokens.getSuccessColor(brightness).withValues(alpha: 0.4),
                                  width: 1,
                                ),
                              ),
                              child: Text(
                                context.tr('voted'),
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: DesignTokens.getSuccessColor(brightness),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                // Options list
                ...poll.options.map((option) {
                  final isSelected = _selectedOptionId == option.id;
                  final isVoted = votedOptionId == option.id;
                  final percentage = showResults ? option.getPercentage(poll.totalVotes) : 0.0;

                  return GestureDetector(
                    onTap: showResults
                        ? null
                        : () {
                            setState(() {
                              _selectedOptionId = option.id;
                            });
                          },
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(
                            sigmaX: DesignTokens.glassBlurSigma,
                            sigmaY: DesignTokens.glassBlurSigma,
                          ),
                          child: Stack(
                            children: [
                              // Background progress bar (only show if voted)
                              if (showResults)
                                Positioned.fill(
                                  child: AnimatedFractionallySizedBox(
                                    duration: const Duration(milliseconds: 800),
                                    curve: Curves.easeOutCubic,
                                    alignment: AlignmentDirectional.centerStart,
                                    widthFactor: (percentage / 100).clamp(0.0, 1.0),
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: [
                                            DesignTokens.getPollBadgeColor(brightness).withValues(alpha: 0.3),
                                            DesignTokens.getPollBadgeColor(brightness).withValues(alpha: 0.1),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),

                              // Option content
                              Container(
                                padding: const EdgeInsets.all(20),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? DesignTokens.getPollBadgeColor(brightness).withValues(alpha: 0.15)
                                      : DesignTokens.getGlassBackground(brightness, 0.12),
                                  borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
                                  border: Border.all(
                                    color: isSelected || isVoted
                                        ? DesignTokens.getPollBadgeColor(brightness)
                                        : (brightness == Brightness.dark
                                            ? Colors.white.withValues(alpha: 0.15)
                                            : Colors.black.withValues(alpha: 0.10)),
                                    width: isSelected || isVoted ? 2 : 1.5,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    // Radio/Check indicator
                                    if (!showResults)
                                      Container(
                                        width: 24,
                                        height: 24,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: isSelected
                                                ? DesignTokens.getPollBadgeColor(brightness)
                                                : DesignTokens.getTextSecondary(brightness),
                                            width: 2,
                                          ),
                                          color: isSelected
                                              ? DesignTokens.getPollBadgeColor(brightness)
                                              : Colors.transparent,
                                        ),
                                        child: isSelected
                                            ? Icon(
                                                Icons.check,
                                                size: 16,
                                                color: Colors.white,
                                              )
                                            : null,
                                      )
                                    else
                                      Icon(
                                        isVoted ? Icons.check_circle : Icons.circle_outlined,
                                        size: 24,
                                        color: isVoted
                                            ? DesignTokens.getSuccessColor(brightness)
                                            : DesignTokens.getTextSecondary(brightness),
                                      ),

                                    const SizedBox(width: 16),

                                    // Option text
                                    Expanded(
                                      child: Text(
                                        option.optionText,
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600,
                                          color: DesignTokens.getTextPrimary(brightness),
                                        ),
                                      ),
                                    ),

                                    // Percentage and votes (only show if voted)
                                    if (showResults) ...[
                                      const SizedBox(width: 16),
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.end,
                                        children: [
                                          Text(
                                            '${percentage.toStringAsFixed(0)}%',
                                            style: TextStyle(
                                              fontSize: 18,
                                              fontWeight: FontWeight.w800,
                                              color: DesignTokens.getTextPrimary(brightness),
                                            ),
                                          ),
                                          Text(
                                            '${option.votes} ${context.tr('votes')}',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w500,
                                              color: DesignTokens.getTextSecondary(brightness),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),

                // Vote button (only show if not voted yet)
                if (!showResults) ...[
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: DesignTokens.buttonHeight,
                    child: ElevatedButton(
                      onPressed: _selectedOptionId == null || isSubmitting ? null : _submitVote,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: DesignTokens.primaryRed,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: DesignTokens.getTextSecondary(brightness),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(DesignTokens.radiusButtons),
                        ),
                        elevation: 0,
                      ),
                      child: isSubmitting
                          ? const SizedBox(
                              height: 24,
                              width: 24,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              context.tr('vote'),
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
        loading: () => const ContentListSkeleton(),
        error: (error, stack) => ErrorView(
          message: '$error',
          onRetry: () => ref.invalidate(pollByIdProvider(widget.poll.id)),
        ),
      ),
    );
  }
}
