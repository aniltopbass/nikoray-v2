import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nikoray/core/models/vpn_config.dart';
import 'package:nikoray/core/parsers/darktunnel.dart';
import 'package:nikoray/core/parsers/share_link.dart';

void main() {
  test('encodes compact JSON omitting defaults with URL-safe padded base64', () {
    final encoded = DarkTunnel.encodeRaw({
      'id': 0,
      'type': 'VLESS',
      'name': 'TR · İstanbul',
      'vlessTunnelConfig': {
        'v2rayConfig': {
          'host': '198.51.100.10',
          'port': 443,
          'uuid': '11111111-2222-3333-4444-555555555555',
          'transportNetwork': 'WEBSOCKET', // default for VLESS -> omitted
          'tls': true, // default -> omitted
          'serverNameIndication': 'cdn.example.com',
          'mux': false, // default -> omitted
          'wsPath': '/ws',
          'wsHeaderHost': 'cdn.example.com',
          'grpcServiceName': '',
        },
      },
    });

    expect(encoded.startsWith('darktunnel://'), isTrue);
    expect(encoded.length % 4, isNot(1));
    final raw = DarkTunnel.decodeRaw(encoded);
    expect(raw.containsKey('id'), isFalse);
    expect(raw['type'], 'VLESS');
    expect(raw['name'], 'TR · İstanbul');
    final v2 = (raw['vlessTunnelConfig'] as Map)['v2rayConfig'] as Map;
    expect(v2.containsKey('transportNetwork'), isFalse);
    expect(v2.containsKey('tls'), isFalse);
    expect(v2.containsKey('mux'), isFalse);
    expect(v2['host'], '198.51.100.10');
    expect(v2['port'], 443);
    expect(v2['wsPath'], '/ws');
  });

  test('decodes SSH direct, payload, ssl, ssl-payload and dnstt inject modes', () {
    String sshLink(String name, Map<String, dynamic> inject) => DarkTunnel.encodeRaw({
          'type': 'SSH',
          'name': name,
          'sshTunnelConfig': {
            'sshConfig': {'host': 'ssh.example.com', 'port': 443, 'username': 'u', 'password': 'p'},
            if (inject.isNotEmpty) 'injectConfig': inject,
          },
        });

    final direct = DarkTunnel.parseOne(sshLink('Direct', {}))!;
    expect(direct.protocol, 'ssh');
    expect(direct.settings['sshMode'], 'direct');

    final proxy = DarkTunnel.parseOne(sshLink('Proxy', {
      'enabled': true,
      'mode': 'PROXY',
      'proxyHost': 'proxy.example.com',
      'proxyPort': 8080,
      'payload': 'GET / HTTP/1.1[crlf][crlf]',
    }))!;
    expect(proxy.settings['sshMode'], 'payload');
    expect(proxy.settings['proxyHost'], 'proxy.example.com');

    final ssl = DarkTunnel.parseOne(sshLink('SSL', {
      'enabled': true,
      'mode': 'DIRECT_SNI',
      'serverNameIndication': 'sni.example.com',
    }))!;
    expect(ssl.settings['sshMode'], 'ssl');
    expect(ssl.settings['sni'], 'sni.example.com');
    expect(ssl.settings['ssl'], isTrue);

    final sslPayload = DarkTunnel.parseOne(sshLink('SSL+P', {
      'enabled': true,
      'mode': 'PROXY_SNI',
      'serverNameIndication': 'bug.example.com',
      'payload': 'CONNECT [host_port] HTTP/1.1[crlf][crlf]',
    }))!;
    expect(sslPayload.settings['sshMode'], 'ssl-payload');
    expect(sslPayload.settings['sni'], 'bug.example.com');

    final dnstt = DarkTunnel.parseOne(sshLink('DNSTT', {
      'enabled': true,
      'mode': 'DNSTT',
      'dnsttUdpDnsHost': '8.8.8.8',
      'dnsttUdpDnsPort': 53,
      'dnsttServerName': 't.example.com',
      'dnsttPublicKey': 'abcd1234',
    }))!;
    expect(dnstt.protocol, 'slowdns');
    expect(dnstt.settings['nsDomain'], 't.example.com');
    expect(dnstt.settings['pubKey'], 'abcd1234');
    expect(dnstt.settings['dnsResolver'], '8.8.8.8:53');
  });

  test('parses SSH_DNSTT, VMESS, VLESS, TROJAN, SHADOWSOCKS and V2RAY_CUSTOM_CONFIG', () {
    final sDnstt = DarkTunnel.encodeRaw({
      'type': 'SSH_DNSTT',
      'name': 'SlowDNS Test',
      'sshDnsttTunnelConfig': {
        'sshConfig': {'host': '198.51.100.5', 'port': 22, 'username': 'u', 'password': 'p'},
        'dnsttConfig': {
          'udpDnsHost': '1.1.1.1',
          'udpDnsPort': 53,
          'serverName': 'ns.example.com',
          'publicKey': 'deadbeef',
        },
      },
    });
    final cDnstt = DarkTunnel.parseOne(sDnstt)!;
    expect(cDnstt.protocol, 'slowdns');
    expect(cDnstt.settings['nsDomain'], 'ns.example.com');

    final sTrojan = DarkTunnel.encodeRaw({
      'type': 'TROJAN',
      'name': 'Trojan gRPC',
      'trojanTunnelConfig': {
        'v2rayConfig': {
          'host': 'tr.example.com',
          'port': 443,
          'uuid': 'secret-pass',
          'transportNetwork': 'GRPC',
          'tls': true,
          'serverNameIndication': 'tr.example.com',
          'grpcServiceName': 'svc',
        },
      },
    });
    final cTrojan = DarkTunnel.parseOne(sTrojan)!;
    expect(cTrojan.protocol, 'trojan');
    expect(cTrojan.settings['password'], 'secret-pass');
    expect(cTrojan.settings['network'], 'grpc');
    expect(cTrojan.settings['serviceName'], 'svc');

    final rawOutbound = jsonEncode({
      'protocol': 'vless',
      'settings': {
        'vnext': [
          {'address': '203.0.113.9', 'port': 443},
        ],
      },
    });
    final sCustom = DarkTunnel.encodeRaw({
      'type': 'V2RAY_CUSTOM_CONFIG',
      'name': 'Custom Xray',
      'v2rayCustomConfigTunnelConfig': {'v2rayCustomConfig': rawOutbound},
    });
    final cCustom = DarkTunnel.parseOne(sCustom)!;
    expect(cCustom.protocol, 'custom');
    expect(cCustom.name, 'Custom Xray');
    expect(cCustom.host, '203.0.113.9');
    expect(cCustom.port, 443);
  });

  test('detects locked configs and unsupported OpenVPN without decrypting or faking', () {
    final locked = DarkTunnel.encodeRaw({
      'type': 'SSH',
      'name': 'Locked Sample',
      'encryptedLockedConfig': 'dGVzdA==',
    });
    final ovpn = DarkTunnel.encodeRaw({
      'type': 'OPENVPN',
      'name': 'OpenVPN Sample',
    });
    final good = DarkTunnel.encodeRaw({
      'type': 'VLESS',
      'name': 'Working VLESS',
      'vlessTunnelConfig': {
        'v2rayConfig': {'host': '198.51.100.10', 'port': 443, 'uuid': 'u1'},
      },
    });

    final backup = '$locked\n$ovpn\n$good\n';
    final res = DarkTunnel.parseMany(backup);
    expect(res.configs.length, 1);
    expect(res.configs.first.name, 'Working VLESS');
    expect(res.lockedCount, 1);
    expect(res.unsupportedCount, 1);
    expect(res.skipped, 0);

    // ShareLink.parseMany also routes darktunnel:// cleanly
    final viaShare = ShareLink.parseMany(backup);
    expect(viaShare.configs.length, 1);
    expect(viaShare.skipped, 2);
  });

  test('round-trips unlocked profiles and refuses locked NikoRay profiles', () {
    final open = VpnConfig(
      id: '1',
      name: 'DE · Frankfurt',
      host: '203.0.113.20',
      port: 443,
      protocol: 'vless',
      settings: const {'uuid': 'abc-123', 'network': 'ws', 'tls': 'tls', 'path': '/ws', 'reqHost': 'cdn.example.com'},
      createdAt: DateTime(2026, 12, 1),
    );
    final locked = open.copyWith(id: '2', settings: const {'uuid': 'abc-123', '_locked': true});

    final link = DarkTunnel.encodeConfig(open);
    expect(link, isNotNull);
    final back = DarkTunnel.parseOne(link!)!;
    expect(back.name, 'DE · Frankfurt');
    expect(back.host, '203.0.113.20');
    expect(back.port, 443);
    expect(back.protocol, 'vless');
    expect(back.settings['uuid'], 'abc-123');
    expect(back.settings['path'], '/ws');

    expect(DarkTunnel.encodeConfig(locked), isNull);
    expect(DarkTunnel.encodeBackup([open, locked]).trim().split('\n').length, 1);
  });

  test('accepts unpadded base64url strings gracefully', () {
    final encoded = DarkTunnel.encodeRaw({
      'type': 'VMESS',
      'name': 'NoPad',
      'vmessTunnelConfig': {
        'v2rayConfig': {'host': '192.0.2.1', 'port': 80, 'uuid': 'u1', 'tls': false},
      },
    }).replaceAll('=', '');

    final cfg = DarkTunnel.parseOne(encoded)!;
    expect(cfg.protocol, 'vmess');
    expect(cfg.settings['tls'], 'none');
  });

  test('handles mixed link lists alongside darktunnel:// cleanly', () {
    final dt = DarkTunnel.encodeRaw({
      'type': 'VLESS',
      'name': 'DT VLESS',
      'vlessTunnelConfig': {
        'v2rayConfig': {'host': '198.51.100.10', 'port': 443, 'uuid': 'u1'},
      },
    });
    const vless = 'vless://11111111-2222-3333-4444-555555555555@203.0.113.5:443?security=tls#Normal';

    expect(DarkTunnel.isOnlyDarkTunnel('   \n  '), isFalse);
    expect(DarkTunnel.isOnlyDarkTunnel(dt), isTrue);
    expect(DarkTunnel.isOnlyDarkTunnel('$dt\n$vless'), isFalse);
    expect(DarkTunnel.isDarkTunnel('$dt\n$vless'), isTrue);

    final mixed = ShareLink.parseMany('$dt\n$vless');
    expect(mixed.configs.length, 2);
    expect(mixed.skipped, 0);
  });
}
