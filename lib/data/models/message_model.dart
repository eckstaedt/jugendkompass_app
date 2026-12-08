import 'package:jugendkompass_app/core/utils/html_utils.dart';

class MessageModel {
  final String id;
  final String? title;
  final String message;
  final String? contentId;
  final String? imageUrl;
  /// Optionale MP3 zur Kurznachricht (ab 2.3.10, Spalte messages.audio_url)
  final String? audioUrl;
  final String? createdBy;
  final DateTime createdAt;

  MessageModel({
    required this.id,
    this.title,
    required this.message,
    this.contentId,
    this.imageUrl,
    this.audioUrl,
    this.createdBy,
    required this.createdAt,
  });

  factory MessageModel.fromJson(Map<String, dynamic> json) {
    return MessageModel(
      id: json['id'].toString(),
      title: json['title'] as String?,
      message: json['message'] as String? ?? '',
      contentId: json['content_id']?.toString(),
      imageUrl: json['image_url'] as String?,
      audioUrl: (json['audio_url'] as String?)?.trim().isEmpty ?? true
          ? null
          : (json['audio_url'] as String).trim(),
      createdBy: json['created_by']?.toString(),
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'] as String)
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'message': message,
      'content_id': contentId,
      'image_url': imageUrl,
      'audio_url': audioUrl,
      'created_by': createdBy,
      'created_at': createdAt.toIso8601String(),
    };
  }

  MessageModel copyWith({
    String? id,
    String? title,
    String? message,
    String? contentId,
    String? imageUrl,
    String? audioUrl,
    String? createdBy,
    DateTime? createdAt,
  }) {
    return MessageModel(
      id: id ?? this.id,
      title: title ?? this.title,
      message: message ?? this.message,
      contentId: contentId ?? this.contentId,
      imageUrl: imageUrl ?? this.imageUrl,
      audioUrl: audioUrl ?? this.audioUrl,
      createdBy: createdBy ?? this.createdBy,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  /// Plain text version of the message (HTML stripped)
  String get plainText => HtmlUtils.stripHtml(message);

  // Helper getters for UI compatibility
  String get displayTitle {
    if (title != null && title!.isNotEmpty) return title!;
    final text = plainText;
    return text.length > 80 ? '${text.substring(0, 80)}…' : text;
  }

  String get body => message;

  bool get hasAudio => audioUrl != null;
}
