import 'protocols.dart';

enum ConnectionStatus { disconnected, connecting, connected, disconnecting, error }

/// Group id for profiles that were added by hand (not from a subscription).
const kLocalGroup = 'local';

class VpnConfig {
  final String id;
  final String name;
  final String host;
  final int port;
  final String protocol;
  final Map<String, dynamic> settings;
  final String group;
  final bool isFavorite;
  final DateTime createdAt;

  /// Last TCP latency in ms. `null` = never tested, `-1` = unreachable.
  final int? lastPing;

  const VpnConfig({
    required this.id,
    required this.name,
    required this.host,
    required this.port,
    required this.protocol,
    required this.settings,
    this.group = kLocalGroup,
    this.isFavorite = false,
    required this.createdAt,
    this.lastPing,
  });

  ProtocolInfo get info => ProtocolInfo.of(protocol);

  /// `host:port`, or empty when the profile has no known address (custom JSON).
  String get address => host.isEmpty ? '' : '$host:$port';

  /// False for UDP servers and unknown addresses, which a TCP ping cannot test.
  bool get pingable =>
      info.pingable && host.isNotEmpty && settings['naiveProto'] != 'quic' && settings['mieruTransport'] != 'UDP';

  String get network => (settings['network'] ?? 'tcp').toString();

  /// none | tls | reality — normalised across old and new key names.
  String get security {
    final t = (settings['tls'] ?? '').toString();
    if (t.isNotEmpty) return t;
    if (protocol == 'vless') {
      final s = (settings['security'] ?? '').toString();
      if (s == 'tls' || s == 'reality') return s;
    }
    if (protocol == 'trojan') return 'tls';
    return 'none';
  }

  /// "ws · tls" style summary for list rows.
  String get transportSummary {
    final parts = <String>[];
    if (info.hasTransport) parts.add(network);
    if (security != 'none') parts.add(security);
    if (protocol == 'shadowsocks' || protocol == 'shadowtls') parts.add((settings['method'] ?? '').toString());
    return parts.where((p) => p.isNotEmpty).join(' · ');
  }

  VpnConfig copyWith({
    String? id,
    String? name,
    String? host,
    int? port,
    String? protocol,
    Map<String, dynamic>? settings,
    String? group,
    bool? isFavorite,
    DateTime? createdAt,
    int? lastPing,
    bool clearPing = false,
  }) =>
      VpnConfig(
        id: id ?? this.id,
        name: name ?? this.name,
        host: host ?? this.host,
        port: port ?? this.port,
        protocol: protocol ?? this.protocol,
        settings: settings ?? this.settings,
        group: group ?? this.group,
        isFavorite: isFavorite ?? this.isFavorite,
        createdAt: createdAt ?? this.createdAt,
        lastPing: clearPing ? null : (lastPing ?? this.lastPing),
      );

  /// Identity used to de-duplicate imports (same server + same credentials).
  // Hysteria servers saved by older versions are stored as udp-custom.
  String get fingerprint =>
      '${protocol == 'udp-custom' ? 'hysteria' : protocol}|$host|$port|${settings['uuid'] ?? settings['password'] ?? settings['secretKey'] ?? settings['authStr'] ?? settings['json'] ?? ''}';

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'host': host,
        'port': port,
        'protocol': protocol,
        'settings': settings,
        'group': group,
        'isFavorite': isFavorite,
        'createdAt': createdAt.toIso8601String(),
        'lastPing': lastPing,
      };

  factory VpnConfig.fromJson(Map<String, dynamic> j) => VpnConfig(
        id: j['id'] as String,
        name: j['name'] as String,
        host: j['host'] as String,
        port: (j['port'] as num).toInt(),
        protocol: j['protocol'] as String,
        settings: Map<String, dynamic>.from(j['settings'] as Map),
        group: j['group'] as String? ?? kLocalGroup,
        isFavorite: j['isFavorite'] as bool? ?? false,
        createdAt: DateTime.tryParse(j['createdAt'] as String? ?? '') ?? DateTime.now(),
        lastPing: (j['lastPing'] as num?)?.toInt(),
      );
}
