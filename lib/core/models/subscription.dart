import '../parsers/share_link.dart';

class Subscription {
  const Subscription({
    required this.id,
    required this.name,
    required this.url,
    this.updatedAt,
    this.usage,
    this.lastError,
  });

  final String id;
  final String name;
  final String url;
  final DateTime? updatedAt;
  final SubUsage? usage;
  final String? lastError;

  Subscription copyWith({
    String? name,
    String? url,
    DateTime? updatedAt,
    SubUsage? usage,
    String? lastError,
    bool clearError = false,
  }) =>
      Subscription(
        id: id,
        name: name ?? this.name,
        url: url ?? this.url,
        updatedAt: updatedAt ?? this.updatedAt,
        usage: usage ?? this.usage,
        lastError: clearError ? null : (lastError ?? this.lastError),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'url': url,
        'updatedAt': updatedAt?.toIso8601String(),
        'usage': usage?.toJson(),
        'lastError': lastError,
      };

  factory Subscription.fromJson(Map<String, dynamic> j) => Subscription(
        id: j['id'] as String,
        name: j['name'] as String? ?? 'Abonelik',
        url: j['url'] as String? ?? '',
        updatedAt: DateTime.tryParse(j['updatedAt'] as String? ?? ''),
        usage: j['usage'] == null ? null : SubUsage.fromJson(Map<String, dynamic>.from(j['usage'] as Map)),
        lastError: j['lastError'] as String?,
      );
}
