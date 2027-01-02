import 'package:flutter/material.dart';

/// Every tunnel type NikoRay knows about. [ready] means the bundled engine
/// (Xray-core) can run it today; the rest are listed so the roadmap is visible
/// but cannot be selected for a connection yet.
class ProtocolInfo {
  const ProtocolInfo({
    required this.id,
    required this.label,
    required this.short,
    required this.code,
    required this.description,
    required this.color,
    required this.ready,
    this.hasTransport = true,
    this.scheme,
    this.defaultPort = 443,
    this.pingable = true,
    this.engine = 'xray',
  });

  final String id;
  final String label;
  final String short;

  /// Two-character mark shown in the protocol list.
  final String code;
  final String description;
  final Color color;
  final bool ready;
  final bool hasTransport;
  final String? scheme;
  final int defaultPort;

  /// TCP latency test makes sense (false for UDP / DNS based tunnels).
  final bool pingable;

  /// xray · nikotunnel · sing-box · mihomo · naive · custom
  final String engine;

  String get engineLabel => switch (engine) {
        'xray' => 'Xray',
        'nikotunnel' => 'NikoTunnel',
        'custom' => 'Xray / sing-box',
        _ => engine,
      };

  static const vmess = ProtocolInfo(
      id: 'vmess', label: 'VMess', short: 'VMESS', code: 'VM', scheme: 'vmess',
      description: 'V2Ray klasik protokolü', color: Color(0xFF60A5FA), ready: true);
  static const vless = ProtocolInfo(
      id: 'vless', label: 'VLESS', short: 'VLESS', code: 'VL', scheme: 'vless',
      description: 'TLS / REALITY / Vision', color: Color(0xFFC084FC), ready: true);
  static const trojan = ProtocolInfo(
      id: 'trojan', label: 'Trojan', short: 'TROJAN', code: 'TR', scheme: 'trojan',
      description: 'HTTPS görünümlü tünel', color: Color(0xFFF87171), ready: true);
  static const shadowsocks = ProtocolInfo(
      id: 'shadowsocks', label: 'Shadowsocks', short: 'SS', code: 'SS', scheme: 'ss',
      description: 'AEAD / 2022 şifreleme', color: Color(0xFF34D399), ready: true,
      hasTransport: false, defaultPort: 8388);
  static const socks = ProtocolInfo(
      id: 'socks', label: 'SOCKS5', short: 'SOCKS', code: 'SK', scheme: 'socks',
      description: 'Kullanıcı / parola destekli', color: Color(0xFF94A3B8), ready: true,
      hasTransport: false, defaultPort: 1080);
  static const http = ProtocolInfo(
      id: 'http', label: 'HTTP Proxy', short: 'HTTP', code: 'HT', scheme: 'http',
      description: 'HTTP / HTTPS vekil', color: Color(0xFF94A3B8), ready: true,
      hasTransport: false, defaultPort: 8080);
  static const wireguard = ProtocolInfo(
      id: 'wireguard', label: 'WireGuard', short: 'WG', code: 'WG', scheme: 'wireguard',
      description: 'Xray WireGuard çıkışı', color: Color(0xFFFB923C), ready: true,
      hasTransport: false, defaultPort: 51820);

  // Second engines: nikotunnel (Go, SSH family) and sing-box.
  static const ssh = ProtocolInfo(
      id: 'ssh', label: 'SSH', short: 'SSH', code: 'SH', scheme: 'ssh',
      description: 'Doğrudan · Payload · SSL · WebSocket', color: Color(0xFFFACC15), ready: true,
      hasTransport: false, defaultPort: 22, engine: 'nikotunnel');
  static const slowdns = ProtocolInfo(
      id: 'slowdns', label: 'SlowDNS', short: 'DNS', code: 'SD', scheme: 'slowdns', description: 'DNSTT + SSH (UDP / DoH / DoT)',
      color: Color(0xFF2DD4BF), ready: true, hasTransport: false, defaultPort: 22, pingable: false,
      engine: 'nikotunnel');
  static const udpCustom = ProtocolInfo(
      id: 'udp-custom', label: 'UDP Custom', short: 'UDP', code: 'UC', scheme: 'hysteria',
      description: 'Hysteria v1 tabanlı UDP sunucular', color: Color(0xFFA3E635), ready: true,
      hasTransport: false, defaultPort: 36712, pingable: false, engine: 'sing-box');
  static const hysteria = ProtocolInfo(
      id: 'hysteria', label: 'Hysteria', short: 'HY1', code: 'H1', scheme: 'hysteria',
      description: 'Hysteria v1 (QUIC)', color: Color(0xFFFB7185), ready: true,
      hasTransport: false, pingable: false, engine: 'sing-box');
  static const hysteria2 = ProtocolInfo(
      id: 'hysteria2', label: 'Hysteria2', short: 'HY2', code: 'H2', scheme: 'hysteria2',
      description: 'QUIC · port atlama · salamander', color: Color(0xFFF472B6), ready: true,
      hasTransport: false, pingable: false, engine: 'sing-box');
  static const tuic = ProtocolInfo(
      id: 'tuic', label: 'TUIC v5', short: 'TUIC', code: 'TU', scheme: 'tuic', description: 'QUIC tabanlı, BBR',
      color: Color(0xFFE879F9), ready: true, hasTransport: false, pingable: false, engine: 'sing-box');
  static const anytls = ProtocolInfo(
      id: 'anytls', label: 'AnyTLS', short: 'ANYTLS', code: 'AT', scheme: 'anytls',
      description: 'Değişken dolgulu TLS tüneli', color: Color(0xFF818CF8), ready: true,
      hasTransport: false, engine: 'sing-box');
  static const shadowtls = ProtocolInfo(
      id: 'shadowtls', label: 'ShadowTLS', short: 'STLS', code: 'ST', scheme: 'ss',
      description: 'Shadowsocks + ShadowTLS', color: Color(0xFF4ADE80), ready: true,
      hasTransport: false, engine: 'sing-box');
  static const naive = ProtocolInfo(
      id: 'naive', label: 'NaiveProxy', short: 'NAIVE', code: 'NP', scheme: 'naive+https',
      description: 'Chrome ağ yığını (HTTP/2, QUIC)', color: Color(0xFFFCD34D), ready: true,
      hasTransport: false, engine: 'naive');
  static const trojanGo = ProtocolInfo(
      id: 'trojan-go', label: 'Trojan-Go', short: 'TJGO', code: 'TG', scheme: 'trojan-go',
      description: 'Trojan + WebSocket + Shadowsocks', color: Color(0xFFFDA4AF), ready: true,
      hasTransport: false, engine: 'mihomo');
  static const mieru = ProtocolInfo(
      id: 'mieru', label: 'Mieru', short: 'MIERU', code: 'MR', scheme: 'mierus',
      description: 'TLS kullanmayan şifreli tünel', color: Color(0xFF67E8F9), ready: true,
      hasTransport: false, defaultPort: 2999, engine: 'mihomo');
  static const custom = ProtocolInfo(
      id: 'custom', label: 'Özel JSON', short: 'JSON', code: '{ }',
      description: 'Xray veya sing-box yapılandırması', color: Color(0xFFCBD5E1), ready: true,
      hasTransport: false, engine: 'custom');
  static const psiphon = ProtocolInfo(
      id: 'psiphon', label: 'Psiphon', short: 'PSI', code: 'PS', description: 'Psiphon ağ izni gerektirir',
      color: Color(0xFF38BDF8), ready: false, hasTransport: false);
  static const openvpn = ProtocolInfo(
      id: 'openvpn', label: 'OpenVPN', short: 'OVPN', code: 'OV', description: 'OpenVPN C çekirdeği gerektirir',
      color: Color(0xFFFDBA74), ready: false, hasTransport: false, defaultPort: 1194);

  static const all = [
    vmess, vless, trojan, shadowsocks, socks, http, ssh, slowdns, wireguard, hysteria, hysteria2, tuic,
    anytls, shadowtls, naive, trojanGo, mieru, udpCustom, custom, psiphon, openvpn,
  ];

  static const _aliases = {'ss': 'shadowsocks', 'hy2': 'hysteria2', 'https': 'http', 'socks5': 'socks'};

  static ProtocolInfo of(String id) {
    final key = _aliases[id] ?? id;
    return all.firstWhere((p) => p.id == key,
        orElse: () => ProtocolInfo(
            id: id, label: id.toUpperCase(), short: id.toUpperCase(), code: '?',
            description: '', color: const Color(0xFF94A3B8), ready: false));
  }
}

/// Transport options offered by the editor (Xray stream settings).
const kTransports = {
  'tcp': 'TCP',
  'ws': 'WebSocket',
  'grpc': 'gRPC',
  'httpupgrade': 'HTTPUpgrade',
  'xhttp': 'XHTTP',
  'kcp': 'mKCP',
};

const kFingerprints = ['', 'chrome', 'firefox', 'safari', 'ios', 'android', 'edge', 'random', 'randomized'];

const kSsMethods = [
  'aes-128-gcm',
  'aes-256-gcm',
  'chacha20-poly1305',
  'chacha20-ietf-poly1305',
  'xchacha20-poly1305',
  '2022-blake3-aes-128-gcm',
  '2022-blake3-aes-256-gcm',
  '2022-blake3-chacha20-poly1305',
  'none',
];

/// Shadowsocks layer of Trojan-Go; empty means off.
const kTrojanGoSsMethods = ['', 'aes-128-gcm', 'aes-256-gcm', 'chacha20-ietf-poly1305'];

const kVmessCiphers = ['auto', 'aes-128-gcm', 'chacha20-poly1305', 'none', 'zero'];
