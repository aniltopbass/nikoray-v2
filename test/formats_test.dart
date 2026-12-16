import 'package:flutter_test/flutter_test.dart';
import 'package:nikoray/core/models/vpn_config.dart';
import 'package:nikoray/core/parsers/config_formats.dart';
import 'package:nikoray/core/parsers/share_link.dart';
import 'package:nikoray/core/services/locked_profiles.dart';

void main() {
  test('SSH seller line host:port@user:pass', () {
    final c = ShareLink.parse('sg1.example.com:443@john:s3cret')!;
    expect(c.protocol, 'ssh');
    expect(c.host, 'sg1.example.com');
    expect(c.port, 443);
    expect(c.settings['user'], 'john');
    expect(c.settings['password'], 's3cret');
  });

  test('UDP Custom line ip:1-65535@user:pass', () {
    final c = ShareLink.parse('203.0.113.9:1-65535@u:p')!;
    expect(c.protocol, 'udp-custom');
    expect(c.port, 36712);
    expect(c.settings['authStr'], 'u:p');
  });

  test('ssh:// and slowdns:// round trip', () {
    final ssh = VpnConfig(
      id: '1', name: 'WS', host: 'ws.example.com', port: 80, protocol: 'ssh', createdAt: DateTime(2026),
      settings: {
        'user': 'u', 'password': 'p@ss', 'sshMode': 'ws',
        'payload': 'GET / HTTP/1.1[crlf]Host: bug.com[crlf]Upgrade: websocket[crlf][crlf]',
        'udpgw': '127.0.0.1:7300', 'allowInsecure': true,
      },
    );
    final a = ShareLink.parse(ShareLink.toLink(ssh)!)!;
    expect(a.protocol, 'ssh');
    expect(a.settings['sshMode'], 'ws');
    expect(a.settings['password'], 'p@ss');
    expect(a.settings['payload'], ssh.settings['payload']);

    final dns = VpnConfig(
      id: '2', name: 'DNS', host: 'ssh.example.com', port: 22, protocol: 'slowdns', createdAt: DateTime(2026),
      settings: {'user': 'u', 'password': 'p', 'nsDomain': 't.example.com', 'pubKey': 'ab' * 32,
        'dnsResolver': '8.8.8.8:53', 'dnsTransport': 'udp'},
    );
    final b = ShareLink.parse(ShareLink.toLink(dns)!)!;
    expect(b.protocol, 'slowdns');
    expect(b.settings['nsDomain'], 't.example.com');
    expect(b.settings['pubKey'], 'ab' * 32);
  });

  test('hysteria v1 link becomes UDP Custom', () {
    final c = ShareLink.parse('hysteria://1.2.3.4:36712?auth=u:p&insecure=1&upmbps=30&downmbps=80#H')!;
    expect(c.protocol, 'udp-custom');
    expect(c.settings['authStr'], 'u:p');
    expect(c.settings['downMbps'], 80);
  });

  test('Clash YAML subscription', () {
    const yaml = '''
port: 7890
proxies:
  - name: "vless-ws"
    type: vless
    server: a.example.com
    port: 443
    uuid: 11111111-2222-3333-4444-555555555555
    tls: true
    servername: a.example.com
    network: ws
    ws-opts:
      path: /ws
      headers:
        Host: cdn.example.com
  - {name: hy2, type: hysteria2, server: b.example.com, port: 8443, password: pw, sni: b.example.com}
  - {name: ss1, type: ss, server: 1.2.3.4, port: 8388, cipher: aes-128-gcm, password: x}
proxy-groups: []
''';
    final r = ShareLink.parseMany(yaml);
    expect(r.configs.map((c) => c.protocol), ['vless', 'hysteria2', 'shadowsocks']);
    expect(r.configs.first.settings['reqHost'], 'cdn.example.com');
    expect(r.configs.first.security, 'tls');
  });

  test('sing-box JSON subscription', () {
    const json = '{"outbounds":[{"type":"selector","tag":"sel"},'
        '{"type":"trojan","tag":"tr","server":"t.example.com","server_port":443,"password":"pw",'
        '"tls":{"enabled":true,"server_name":"t.example.com"},"transport":{"type":"grpc","service_name":"svc"}},'
        '{"type":"tuic","tag":"tu","server":"u.example.com","server_port":443,"uuid":"x","password":"y",'
        '"tls":{"enabled":true,"alpn":["h3"]}}]}';
    final r = ShareLink.parseMany(json);
    expect(r.configs.length, 2);
    expect(r.configs[0].network, 'grpc');
    expect(r.configs[0].settings['serviceName'], 'svc');
    expect(r.configs[1].protocol, 'tuic');
    expect(r.configs[1].settings['alpn'], 'h3');
  });

  test('locked .nkr file round trip with expiry', () async {
    final c = ShareLink.parse('trojan://pw@h.example:443#Locked')!;
    final file = await LockedProfiles.create([c], expire: DateTime.now().add(const Duration(days: 3)), note: 'n');
    expect(LockedProfiles.isLockedFile(file), isTrue);
    expect(file.contains('h.example'), isFalse);
    final out = await LockedProfiles.open(file);
    expect(out.single.host, 'h.example');
    expect(LockedProfiles.isLocked(out.single), isTrue);
    expect(LockedProfiles.expiry(out.single), isNotNull);
    expect(ShareLink.parse('x'), isNull);
  });

  test('expired locked file is rejected', () async {
    final c = ShareLink.parse('trojan://pw@h.example:443#Old')!;
    final file = await LockedProfiles.create([c], expire: DateTime.now().subtract(const Duration(minutes: 1)));
    expect(() => LockedProfiles.open(file), throwsA(isA<FormatException>()));
  });

  test('NikoRay profile file round trip drops locked and internal keys', () {
    final a = VpnConfig(
      id: 'a',
      name: 'SSH TR',
      host: '203.0.113.7',
      port: 80,
      protocol: 'ssh',
      settings: const {'user': 'u', 'password': 'p', 'sshMode': 'payload', 'chainVia': 'x', '_note': 'n'},
      createdAt: DateTime(2026),
    );
    final locked = a.copyWith(id: 'b', settings: {...a.settings, '_locked': true});
    final text = ConfigFormats.encodeProfiles([a, locked]);
    final back = ConfigFormats.tryParse(text)!;
    expect(back, hasLength(1));
    expect(back.first.name, 'SSH TR');
    expect(back.first.protocol, 'ssh');
    expect(back.first.port, 80);
    expect(back.first.settings['sshMode'], 'payload');
    expect(back.first.settings.containsKey('_note'), isFalse);
    expect(back.first.settings.containsKey('chainVia'), isFalse);
    expect(back.first.id, isNot('a'));
  });
}
