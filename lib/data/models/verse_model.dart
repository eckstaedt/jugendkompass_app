class VerseModel {
  final String id;
  final String verse;
  final String reference;
  final DateTime date;
  final String? contentId;
  final String? imageUrl;
  /// Plain nature photo (no text) – used for the wallpaper.
  final String? backgroundImageUrl;
  /// Same image design with the translated verse, per language (en, ru, pl …).
  /// [imageUrl] is the German one.
  final Map<String, String> imageUrls;

  VerseModel({
    required this.id,
    required this.verse,
    required this.reference,
    required this.date,
    this.contentId,
    this.imageUrl,
    this.backgroundImageUrl,
    this.imageUrls = const {},
  });

  /// Share image for [languageCode]: German → [imageUrl], other languages
  /// their translated image. Null when none exists yet (never the German
  /// image for another language – it has the German verse baked in).
  String? imageUrlFor(String languageCode) {
    final url = languageCode == 'de' ? imageUrl : imageUrls[languageCode];
    return (url != null && url.isNotEmpty) ? url : null;
  }

  factory VerseModel.fromJson(Map<String, dynamic> json) {
    return VerseModel(
      id: json['id'].toString(),
      verse: json['verse'] as String? ?? '',
      reference: json['reference'] as String? ?? '',
      date: json['date'] != null
          ? DateTime.parse(json['date'] as String)
          : DateTime.now(),
      contentId: json['content_id']?.toString(),
      imageUrl: json['image_url'] as String?,
      backgroundImageUrl: json['background_image_url'] as String?,
      imageUrls: _stringMap(json['image_urls']),
    );
  }

  static Map<String, String> _stringMap(dynamic value) {
    if (value is! Map) return const {};
    return {
      for (final e in value.entries)
        if (e.value is String && (e.value as String).isNotEmpty)
          e.key.toString(): e.value as String,
    };
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'verse': verse,
      'reference': reference,
      'date': date.toIso8601String(),
      'content_id': contentId,
      'image_url': imageUrl,
      'background_image_url': backgroundImageUrl,
      'image_urls': imageUrls,
    };
  }

  VerseModel copyWith({
    String? id,
    String? verse,
    String? reference,
    DateTime? date,
    String? contentId,
    String? imageUrl,
  }) {
    return VerseModel(
      id: id ?? this.id,
      verse: verse ?? this.verse,
      reference: reference ?? this.reference,
      date: date ?? this.date,
      contentId: contentId ?? this.contentId,
      imageUrl: imageUrl ?? this.imageUrl,
      backgroundImageUrl: backgroundImageUrl,
      imageUrls: imageUrls,
    );
  }
}
