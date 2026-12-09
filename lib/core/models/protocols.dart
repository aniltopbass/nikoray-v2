import 'package:flutter/material.dart';

/// Every tunnel type NikoRay knows about. [ready] means the bundled engine
/// (Xray-core) can run it today; the rest are listed so the roadmap is visible
/// but cannot be selected for a connection yet.
class ProtocolInfo {
  const ProtocolInfo({
    required this.id,
    required this.label,
    required this.short,
    required this.description,
    required this.color,
    required this.ready,
    this.hasTransport = true,
    this.scheme,
    this.defaultPort = 443,
  });

  final String id;
  final String label;
  final String short;
  final String description;
  final Color color;
  final bool ready;
  final bool hasTransport;
  final String? scheme;
  final int defaultPort;

  static const vmess = ProtocolInfo(
      id: 'vmess', label: 'VMess', short: 'VMESS', scheme: 'vmess',
      description: 'V2Ray klasik protokolü', color: Color(0xFF60A5FA), ready: true);
  static const vless = ProtocolInfo(
      id: 'vless', label: 'VLESS', short: 'VLESS', scheme: 'vless',
      description: 'TLS / REALITY / Vision', color: Color(0xFFC084FC), ready: true);
  static const trojan = ProtocolInfo(
      id: 'trojan', label: 'Trojan', short: 'TROJAN', scheme: 'trojan',
      description: 'HTTPS görünümlü tünel', color: Color(0xFFF87171), ready: true);
  static const shadowsocks = ProtocolInfo(
      id: 'shadowsocks', label: 'Shadowsocks', short: 'SS', scheme: 'ss',
      description: 'AEAD / 2022 şifreleme', color: Color(0xFF34D399), ready: true,
      hasTransport: false, defaultPort: 8388);
  static const socks = ProtocolInfo(
      id: 'socks', label: 'SOCKS5', short: 'SOCKS', scheme: 'socks',
      description: 'Vekil sunucu (kullanıcı/parola)', color: Color(0xFF94A3B8), ready: true,
      hasTransport: false, defaultPort: 1080);
  static const http = ProtocolInfo(
      id: 'http', label: 'HTTP Proxy', short: 'HTTP', scheme: 'http',
      description: 'HTTP / HTTPS vekil', color: Color(0xFF94A3B8), ready: true,
      hasTransport: false, defaultPort: 8080);
  static const wireguard = ProtocolInfo(
      id: 'wireguard', label: 'WireGuard', short: 'WG', scheme: 'wireguard',
      description: 'Xray WireGuard çıkışı', color: Color(0xFFFB923C), ready: true,
      hasTransport: false, defaultPort: 51820);

  // Need a second engine (SSH / DNSTT / Hysteria / sing-box) — roadmap.
  static const ssh = ProtocolInfo(
      id: 'ssh', label: 'SSH', short: 'SSH', description: 'SSH + Payload / SSL / WebSocket',
      color: Color(0xFFFACC15), ready: false, hasTransport: false, defaultPort: 22);
  static const slowdns = ProtocolInfo(
      id: 'slowdns', label: 'SlowDNS (DNSTT)', short: 'DNS', description: 'DNS tüneli',
      color: Color(0xFF2DD4BF), ready: false, hasTransport: false, defaultPort: 53);
  static const udpCustom = ProtocolInfo(
      id: 'udp-custom', label: 'UDP Custom', short: 'UDP', description: 'UDP tabanlı SSH',
      color: Color(0xFFA3E635), ready: false, hasTransport: false, defaultPort: 36712);
  static const hysteria2 = ProtocolInfo(
      id: 'hysteria2', label: 'Hysteria2', short: 'HY2', scheme: 'hysteria2',
      description: 'QUIC tabanlı hızlı tünel', color: Color(0xFFF472B6), ready: false,
      hasTransport: false);
  static const tuic = ProtocolInfo(
      id: 'tuic', label: 'TUIC v5', short: 'TUIC', scheme: 'tuic', description: 'QUIC tabanlı',
      color: Color(0xFFE879F9), ready: false, hasTransport: false);
  static const psiphon = ProtocolInfo(
      id: 'psiphon', label: 'Psiphon', short: 'PSI', description: 'Psiphon ağı',
      color: Color(0xFF38BDF8), ready: false, hasTransport: false);
  static const openvpn = ProtocolInfo(
      id: 'openvpn', label: 'OpenVPN', short: 'OVPN', description: '.ovpn dosyaları',
      color: Color(0xFFFDBA74), ready: false, hasTransport: false, defaultPort: 1194);

  static const all = [
    vless, vmess, trojan, shadowsocks, wireguard, socks, http,
    ssh, slowdns, udpCustom, hysteria2, tuic, psiphon, openvpn,
  ];

  static const _aliases = {'ss': 'shadowsocks', 'hy2': 'hysteria2', 'https': 'http', 'socks5': 'socks'};

  static ProtocolInfo of(String id) {
    final key = _aliases[id] ?? id;
    return all.firstWhere((p) => p.id == key,
        orElse: () => ProtocolInfo(
            id: id, label: id.toUpperCase(), short: id.toUpperCase(),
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

const kVmessCiphers = ['auto', 'aes-128-gcm', 'chacha20-poly1305', 'none', 'zero'];
