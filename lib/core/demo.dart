import 'models/subscription.dart';
import 'models/vpn_config.dart';
import 'parsers/share_link.dart';
import 'providers/group_provider.dart';

/// Built with `--dart-define=NK_SHOTS=true` by CI to render screenshots with
/// sample data. Never true in a normal build.
const kShots = bool.fromEnvironment('NK_SHOTS');

/// Sample data shown only in screenshot builds (documentation addresses).
abstract final class Demo {
  static const subId = 'demo-sub';

  static const groups = [ProfileGroup(id: 'demo-tr', name: 'Türkiye'), ProfileGroup(id: 'demo-eu', name: 'Avrupa')];

  static final subscription = Subscription(
    id: subId,
    name: 'Nikador Premium',
    url: 'https://panel.example.com/sub/abc123',
    updatedAt: DateTime.now().subtract(const Duration(minutes: 12)),
    usage: SubUsage(
      upload: 1288490188,
      download: 23622320128,
      total: 107374182400,
      expire: DateTime.now().add(const Duration(days: 23)),
    ),
  );

  static List<VpnConfig> configs() {
    VpnConfig c(String id, String name, String host, int port, String proto,
            Map<String, dynamic> s, String group, int? ping) =>
        VpnConfig(
          id: id,
          name: name,
          host: host,
          port: port,
          protocol: proto,
          settings: s,
          group: group,
          createdAt: DateTime(2026, 12, 1),
          lastPing: ping,
        );
    const ws = {'network': 'ws', 'path': '/ws', 'reqHost': 'cdn.example.com', 'tls': 'tls', 'sni': 'cdn.example.com', 'fp': 'chrome'};
    const reality = {'network': 'tcp', 'tls': 'reality', 'sni': 'www.microsoft.com', 'publicKey': 'demo', 'shortId': '6ba8', 'fp': 'chrome', 'flow': 'xtls-rprx-vision'};
    return [
      c('d1', 'TR · İstanbul', '198.51.100.10', 443, 'vless', {'uuid': 'x', ...reality}, kLocalGroup, 38),
      c('d2', 'DE · Frankfurt', '203.0.113.24', 443, 'vless', {'uuid': 'x', ...ws}, kLocalGroup, 71),
      c('d3', 'NL · Amsterdam', '203.0.113.51', 443, 'vmess', {'uuid': 'x', 'cipher': 'auto', ...ws}, kLocalGroup, 84),
      c('d4', 'FI · Helsinki', '198.51.100.77', 8443, 'trojan', {'password': 'x', 'network': 'grpc', 'serviceName': 'grpc', 'tls': 'tls'}, subId, 132),
      c('d5', 'US · New York', '192.0.2.15', 443, 'vless', {'uuid': 'x', 'network': 'xhttp', 'path': '/x', 'tls': 'tls'}, subId, 412),
      c('d8', 'SSH · WebSocket', 'ws.example.com', 80, 'ssh', {'user': 'u', 'password': 'p', 'sshMode': 'ws', 'payload': 'GET / HTTP/1.1[crlf]Host: bug.example.com[crlf]Upgrade: websocket[crlf][crlf]', 'udpgw': '127.0.0.1:7300'}, kLocalGroup, 64),
      c('d9', 'Hysteria2 · Oyun', '198.51.100.90', 443, 'hysteria2', {'password': 'x', 'sni': 'hy.example.com'}, kLocalGroup, null),
      c('d10', 'Satıcı · Premium', '198.51.100.120', 443, 'vless', {'uuid': 'x', ...ws, '_locked': true, '_expire': DateTime(2027, 1, 15).millisecondsSinceEpoch}, kLocalGroup, 92),
      c('d6', 'Yedek · SS', '192.0.2.80', 8388, 'shadowsocks', {'method': 'chacha20-ietf-poly1305', 'password': 'x'}, kLocalGroup, -1),
      c('d7', 'WireGuard · Ev', '192.0.2.99', 51820, 'wireguard', {'secretKey': 'x', 'publicKey': 'y', 'address': '10.7.0.2/32'}, kLocalGroup, null),
    ];
  }
}
