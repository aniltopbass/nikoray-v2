import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nikoray/core/models/protocols.dart';
import 'package:nikoray/core/models/vpn_config.dart';
import 'package:nikoray/core/parsers/config_formats.dart';
import 'package:nikoray/core/parsers/custom_json.dart';
import 'package:nikoray/core/parsers/share_link.dart';

void main() {
  /// Parses [link], writes it back and parses it again: nothing may be lost.
  VpnConfig roundTrip(String link) {
    final a = ShareLink.parse(link)!;
    final b = ShareLink.parse(ShareLink.toLink(a)!)!;
    expect(b.protocol, a.protocol);
    expect('${b.name}|${b.host}|${b.port}', '${a.name}|${a.host}|${a.port}');
    expect(b.settings, a.settings);
    return a;
  }

  test('protocol ids and codes are unique', () {
    const all = ProtocolInfo.all;
    expect(all.map((p) => p.id).toSet().length, all.length);
    expect(all.map((p) => p.code).toSet().length, all.length);
  });

  group('share links', () {
    test('AnyTLS', () {
      final c = roundTrip('anytls://p%40ss@a.example.com:8443?sni=s.example.com&insecure=1&fp=chrome#Any');
      expect(c.settings['password'], 'p@ss');
      expect(c.settings['allowInsecure'], true);
      expect(c.port, 8443);
    });

    test('ShadowTLS as a Shadowsocks plugin', () {
      final user = base64Url.encode(utf8.encode('aes-128-gcm:sspw'));
      final plugin = Uri.encodeQueryComponent('shadow-tls;host=www.example.com;password=tlspw;version=3');
      final c = roundTrip('ss://$user@203.0.113.4:443?plugin=$plugin#ST');
      expect(c.protocol, 'shadowtls');
      expect(c.settings['tlsPassword'], 'tlspw');
      expect(c.settings['sni'], 'www.example.com');
    });

    test('plain Shadowsocks links are still Shadowsocks', () {
      final user = base64Url.encode(utf8.encode('aes-128-gcm:sspw'));
      expect(ShareLink.parse('ss://$user@203.0.113.4:443#S')!.protocol, 'shadowsocks');
    });

    test('NaiveProxy over HTTPS and QUIC', () {
      expect(roundTrip('naive+https://u:p%3Aw@n.example.com:443#N').settings['password'], 'p:w');
      final q = roundTrip('naive+quic://u:p@n.example.com:443#Q');
      expect(q.settings['naiveProto'], 'quic');
      expect(q.pingable, isFalse);
    });

    test('Trojan-Go with WebSocket and the Shadowsocks layer', () {
      final enc = Uri.encodeQueryComponent('ss;aes-256-gcm;a;b');
      final c = roundTrip('trojan-go://pw@t.example.com:443?sni=t.example.com&type=ws&host=h.example.com&path=%2Fws&encryption=$enc#T');
      expect(c.settings['network'], 'ws');
      expect(c.settings['ssMethod'], 'aes-256-gcm');
      expect(c.settings['ssPassword'], 'a;b');
      expect(roundTrip('trojan-go://pw@t.example.com:443?type=original#T').settings['network'], 'tcp');
    });

    test('Mieru single port and port range', () {
      final a = roundTrip('mierus://u:p@203.0.113.9?port=2999&protocol=TCP&multiplexing=MULTIPLEXING_HIGH&profile=default#M');
      expect(a.port, 2999);
      expect(a.settings['multiplexing'], 'MULTIPLEXING_HIGH');
      final b = roundTrip('mierus://u:p@203.0.113.9?port=2090-2099&protocol=UDP&profile=default#M');
      expect(b.settings['ports'], '2090-2099');
      expect(b.port, 2090);
      expect(b.pingable, isFalse);
    });

    test('Hysteria v1 keeps its own type unless it uses the UDP Custom port', () {
      final c = roundTrip('hysteria://203.0.113.5:443?auth=pw&peer=h.example.com&upmbps=20&downmbps=90&alpn=h3#H');
      expect(c.protocol, 'hysteria');
      expect(c.settings['allowInsecure'], false);
      expect(ShareLink.parse('hysteria://203.0.113.5:36712?auth=u:p#H')!.protocol, 'udp-custom');
    });
  });

  test('Clash proxies of the new types', () {
    const yaml = '''
proxies:
  - {name: at, type: anytls, server: 1.2.3.4, port: 443, password: pw, sni: a.example.com, client-fingerprint: chrome}
  - {name: st, type: ss, server: 1.2.3.4, port: 443, cipher: aes-128-gcm, password: x, plugin: shadow-tls, plugin-opts: {host: www.example.com, password: t, version: 3}}
  - {name: tg, type: trojan, server: 1.2.3.4, port: 443, password: pw, network: ws, ws-opts: {path: /w}, ss-opts: {enabled: true, method: aes-128-gcm, password: sp}}
  - {name: tr, type: trojan, server: 1.2.3.4, port: 443, password: pw}
  - {name: mr, type: mieru, server: 1.2.3.4, port-range: 2090-2099, transport: UDP, username: u, password: p}
  - {name: hy, type: hysteria, server: 1.2.3.4, port: 443, auth-str: a, up: 30 Mbps, down: 100 Mbps}
''';
    final c = ShareLink.parseMany(yaml).configs;
    expect(c.map((x) => x.protocol), ['anytls', 'shadowtls', 'trojan-go', 'trojan', 'mieru', 'hysteria']);
    expect(c[1].settings['tlsPassword'], 't');
    expect(c[2].settings['path'], '/w');
    expect(c[4].port, 2090);
    expect(c[5].settings['upMbps'], 30);
  });

  test('sing-box ShadowTLS pair becomes one profile', () {
    final c = ShareLink.parseMany(jsonEncode({
      'outbounds': [
        {'type': 'shadowsocks', 'tag': 'ss', 'method': 'aes-128-gcm', 'password': 'x', 'detour': 'front'},
        {
          'type': 'shadowtls', 'tag': 'front', 'server': '1.2.3.4', 'server_port': 443, 'version': 3, 'password': 't',
          'tls': {'enabled': true, 'server_name': 'www.example.com'},
        },
        {'type': 'anytls', 'tag': 'at', 'server': 'a.example.com', 'server_port': 443, 'password': 'pw', 'tls': {'enabled': true}},
        {'type': 'naive', 'tag': 'np', 'server': 'n.example.com', 'server_port': 443, 'username': 'u', 'password': 'p', 'tls': {'enabled': true}},
      ],
    })).configs;
    expect(c.map((x) => x.protocol), ['shadowtls', 'anytls', 'naive']);
    expect(c.first.host, '1.2.3.4');
    expect(c.first.settings['tlsVersion'], '3');
  });

  group('custom JSON', () {
    final xray = jsonEncode({
      'remarks': 'Benim',
      'outbounds': [
        {
          'protocol': 'vless',
          'settings': {'vnext': [{'address': 'x.example.com', 'port': 443, 'users': []}]},
        },
      ],
    });

    test('an Xray configuration is imported whole', () {
      final c = ShareLink.parseMany(xray).configs.single;
      expect(c.protocol, 'custom');
      expect(c.name, 'Benim');
      expect(c.address, 'x.example.com:443');
      expect(c.settings['json'], xray);
    });

    test('validation', () {
      expect(CustomJson.validate(xray), isNull);
      expect(CustomJson.validate('{"type":"anytls","server":"a","server_port":1}'), isNull);
      expect(CustomJson.validate('not json'), isNotNull);
      expect(CustomJson.validate('[]'), isNotNull);
      expect(CustomJson.validate('{"outbounds":[]}'), isNotNull);
      expect(CustomJson.validate('{"foo":1}'), isNotNull);
    });

    test('a profile without an address survives a profile file', () {
      final c = CustomJson.toProfile('{"outbounds":[{"protocol":"freedom"}]}', name: 'F');
      expect(c.address, isEmpty);
      final back = ShareLink.parseMany(ConfigFormats.encodeProfiles([c])).configs.single;
      expect(back.protocol, 'custom');
      expect(back.name, 'F');
      expect(back.settings['json'], c.settings['json']);
    });
  });

  final t = DateTime(2026);

  test('ShadowTLS passwords with separators survive a round trip', () {
    final c = VpnConfig(createdAt: t, id: '1', name: 'x', protocol: 'shadowtls', host: 'h.example.com', port: 443, settings: const {
      'method': 'aes-128-gcm', 'password': 'p', 'sni': 'www.example.com', 'tlsPassword': r'a;b=c\d', 'tlsVersion': '3',
    });
    final back = ShareLink.parse(ShareLink.toLink(c)!)!;
    expect(back.settings['tlsPassword'], r'a;b=c\d');
    expect(back.settings['sni'], 'www.example.com');
  });

  test('a Hysteria server saved as udp-custom keeps its identity', () {
    VpnConfig c(String p) => VpnConfig(createdAt: t, id: p, name: 'x', protocol: p, host: 'h', port: 443, settings: const {'authStr': 'a'});
    expect(c('udp-custom').fingerprint, c('hysteria').fingerprint);
  });
}
