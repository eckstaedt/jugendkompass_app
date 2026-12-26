/// One message in the chat below a feedback.
class FeedbackMessage {
  const FeedbackMessage({
    required this.id,
    required this.fromTeam,
    required this.text,
    required this.createdAt,
    this.seen = true,
  });

  final String id;
  final bool fromTeam;
  final String text;
  final DateTime createdAt;

  /// Team messages: already opened by the user.
  final bool seen;

  factory FeedbackMessage.fromJson(Map<String, dynamic> json) => FeedbackMessage(
        id: json['id'] as String,
        fromTeam: json['sender'] == 'team',
        text: json['message'] as String? ?? '',
        createdAt: DateTime.parse(json['created_at'] as String),
        seen: json['seen'] as bool? ?? true,
      );
}

/// A feedback this device has sent, with everything written about it since.
class FeedbackThread {
  const FeedbackThread({
    required this.id,
    required this.createdAt,
    this.rating,
    this.text,
    this.messages = const [],
  });

  final String id;
  final DateTime createdAt;
  final int? rating;
  final String? text;
  final List<FeedbackMessage> messages;

  bool get hasReply => messages.any((m) => m.fromTeam);
  bool get hasUnseenReply => messages.any((m) => m.fromTeam && !m.seen);

  factory FeedbackThread.fromJson(Map<String, dynamic> json) => FeedbackThread(
        id: json['id'] as String,
        createdAt: DateTime.parse(json['created_at'] as String),
        rating: json['rating'] as int?,
        text: json['message'] as String?,
        messages: [
          for (final m in json['messages'] as List? ?? const [])
            FeedbackMessage.fromJson(Map<String, dynamic>.from(m as Map)),
        ],
      );
}
