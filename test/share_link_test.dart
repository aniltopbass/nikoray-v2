import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nikoray/core/parsers/share_link.dart';

void main() {
  group('ShareLink.parse', () {
    test('vmess ws+tls', () {
      final j = {
        'v': '2', 'ps': 'Test VMess', 'add': 'example.com', 'port': '443', 'id': 'a764b2af-460a-473a-b60f-b2cc2e51d7d2',
        'aid': '0', 'scy': 'auto', 'net': 'ws', 'type': 'none', 'host': 'cdn.example.com', 'path': '/ws',
        'tls': 'tls', 'sni': 'sni.example.com', 'fp': 'chrome',
      };
      final c = ShareLink.parse('vmess://${base64.encode(utf8.encode(jsonEncode(j)))}')!;
      expect(c.protocol, 'vmess');
      expect(c.name, 'Test VMess');
      expect(c.host, 'example.com');
      expect(c.port, 443);
      expect(c.network, 'ws');
      expect(c.security, 'tls');
      expect(c.settings['path'], '/ws');
      expect(c.settings['reqHost'], 'cdn.example.com');
      expect(c.settings['sni'], 'sni.example.com');
    });

    test('vless reality vision', () {
      final c = ShareLink.parse(
          'vless://11111111-2222-3333-4444-555555555555@1.2.3.4:443?type=tcp&security=reality'
          '&sni=www.microsoft.com&fp=chrome&pbk=PUBKEY&sid=6ba8&flow=xtls-rprx-vision#TR%20%C4%B0stanbul')!;
      expect(c.protocol, 'vless');
      expect(c.name, 'TR İstanbul');
      expect(c.security, 'reality');
      expect(c.settings['publicKey'], 'PUBKEY');
      expect(c.settings['shortId'], '6ba8');
      expect(c.settings['flow'], 'xtls-rprx-vision');
    });

    test('trojan grpc defaults to tls', () {
      final c = ShareLink.parse('trojan://p%40ss@host.example:8443?type=grpc&serviceName=svc#T')!;
      expect(c.settings['password'], 'p@ss');
      expect(c.security, 'tls');
      expect(c.network, 'grpc');
      expect(c.settings['serviceName'], 'svc');
    });

    test('shadowsocks SIP002, plain userinfo and legacy', () {
      final userinfo = base64Url.encode(utf8.encode('aes-256-gcm:secret')).replaceAll('=', '');
      final a = ShareLink.parse('ss://$userinfo@1.2.3.4:8388#SS')!;
      expect(a.settings['method'], 'aes-256-gcm');
      expect(a.settings['password'], 'secret');
      expect(a.port, 8388);

      final b = ShareLink.parse('ss://2022-blake3-aes-128-gcm:a%2Bb%3D@5.6.7.8:443#B')!;
      expect(b.settings['method'], '2022-blake3-aes-128-gcm');
      expect(b.settings['password'], 'a+b=');

      final legacy = base64.encode(utf8.encode('chacha20-ietf-poly1305:pw@9.9.9.9:1234'));
      final c = ShareLink.parse('ss://$legacy#Old')!;
      expect(c.host, '9.9.9.9');
      expect(c.port, 1234);
      expect(c.settings['password'], 'pw');
    });

    test('socks with base64 auth', () {
      final auth = base64Url.encode(utf8.encode('user:pass')).replaceAll('=', '');
      final c = ShareLink.parse('socks://$auth@10.0.0.1:1080#S')!;
      expect(c.settings['user'], 'user');
      expect(c.settings['password'], 'pass');
    });

    test('wireguard', () {
      final c = ShareLink.parse(
          'wireguard://PRIV%3D@162.159.192.1:2408?publickey=PUB%3D&address=172.16.0.2/32&reserved=1,2,3&mtu=1280#WG')!;
      expect(c.protocol, 'wireguard');
      expect(c.settings['secretKey'], 'PRIV=');
      expect(c.settings['publicKey'], 'PUB=');
      expect(c.settings['reserved'], '1,2,3');
      expect(c.settings['mtu'], 1280);
    });

    test('garbage returns null', () {
      expect(ShareLink.parse('vmess://not-base64!!'), isNull);
      expect(ShareLink.parse('hello'), isNull);
    });
  });

  test('round trip: parse(toLink(c)) keeps the important fields', () {
    final links = [
      'vless://11111111-2222-3333-4444-555555555555@1.2.3.4:443?type=ws&security=tls&path=%2Fws&host=cdn.x&sni=cdn.x&fp=chrome#A',
      'trojan://pw@h.example:443?type=tcp&security=tls&sni=h.example#B',
      'ss://${base64Url.encode(utf8.encode('aes-128-gcm:pw')).replaceAll('=', '')}@1.1.1.1:8388#C',
    ];
    for (final l in links) {
      final a = ShareLink.parse(l)!;
      final b = ShareLink.parse(ShareLink.toLink(a)!)!;
      expect(b.protocol, a.protocol);
      expect(b.host, a.host);
      expect(b.port, a.port);
      expect(b.name, a.name);
      expect(b.network, a.network);
      expect(b.security, a.security);
      expect(b.fingerprint, a.fingerprint);
    }
  });

  test('ssh link keeps payload and response replacer rules', () {
    final link = 'ssh://u:p@203.0.113.5:80?mode=payload'
        '&payload=${Uri.encodeQueryComponent('CONNECT [host_port] [protocol][crlf][crlf]')}'
        '&resp=${Uri.encodeQueryComponent('HTTP/1.1 400 Bad Request => HTTP/1.1 200 OK')}&strict=1#S';
    final a = ShareLink.parse(link)!;
    expect(a.settings['responseRules'], 'HTTP/1.1 400 Bad Request => HTTP/1.1 200 OK');
    expect(a.settings['strictResponse'], true);
    final b = ShareLink.parse(ShareLink.toLink(a)!)!;
    expect(b.settings['payload'], a.settings['payload']);
    expect(b.settings['responseRules'], a.settings['responseRules']);
    expect(b.settings['strictResponse'], true);
  });

  test('parseMany decodes a base64 subscription body', () {
    final body = base64.encode(utf8.encode([
      'trojan://pw@a.example:443#1',
      'vless://11111111-2222-3333-4444-555555555555@b.example:443?security=tls#2',
      'unknown://x',
    ].join('\n')));
    final r = ShareLink.parseMany(body, group: 'sub1');
    expect(r.configs.length, 2);
    expect(r.configs.every((c) => c.group == 'sub1'), isTrue);
  });

  test('SubUsage header', () {
    final u = SubUsage.parse('upload=100; download=900; total=2000; expire=1893456000')!;
    expect(u.used, 1000);
    expect(u.ratio, .5);
    expect(u.expire!.year, 2030);
    expect(SubUsage.parse(null), isNull);
  });
}
