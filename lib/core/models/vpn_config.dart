enum ProtocolType { ssh, vmess, vless, trojan, shadowsocks, wireguard, http, socks5, hysteria2 }
enum ConnectionStatus { disconnected, connecting, connected, disconnecting, error }

class VpnConfig {
  final String id;
  final String name;
  final String host;
  final int port;
  final String protocol;
  final Map<String, dynamic> settings;
  final bool isFavorite;
  final DateTime createdAt;
  final int? lastPing;

  const VpnConfig({
    required this.id,
    required this.name,
    required this.host,
    required this.port,
    required this.protocol,
    required this.settings,
    this.isFavorite = false,
    required this.createdAt,
    this.lastPing,
  });

  VpnConfig copyWith({
    String? id, String? name, String? host, int? port,
    String? protocol, Map<String, dynamic>? settings,
    bool? isFavorite, DateTime? createdAt, int? lastPing,
  }) => VpnConfig(
    id: id ?? this.id, name: name ?? this.name, host: host ?? this.host,
    port: port ?? this.port, protocol: protocol ?? this.protocol,
    settings: settings ?? this.settings, isFavorite: isFavorite ?? this.isFavorite,
    createdAt: createdAt ?? this.createdAt, lastPing: lastPing ?? this.lastPing,
  );

  Map<String, dynamic> toJson() => {
    'id': id, 'name': name, 'host': host, 'port': port,
    'protocol': protocol, 'settings': settings,
    'isFavorite': isFavorite, 'createdAt': createdAt.toIso8601String(),
    'lastPing': lastPing,
  };

  factory VpnConfig.fromJson(Map<String, dynamic> j) => VpnConfig(
    id: j['id'] as String,
    name: j['name'] as String,
    host: j['host'] as String,
    port: (j['port'] as num).toInt(),
    protocol: j['protocol'] as String,
    settings: Map<String, dynamic>.from(j['settings'] as Map),
    isFavorite: j['isFavorite'] as bool? ?? false,
    createdAt: DateTime.parse(j['createdAt'] as String),
    lastPing: j['lastPing'] as int?,
  );
}
