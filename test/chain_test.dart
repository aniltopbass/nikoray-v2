import 'package:flutter_test/flutter_test.dart';
import 'package:nikoray/core/models/app_settings.dart';
import 'package:nikoray/core/models/vpn_config.dart';
import 'package:nikoray/core/providers/connection_provider.dart';

VpnConfig _c(String id, String protocol, [Map<String, dynamic> s = const {}]) => VpnConfig(
      id: id,
      name: id,
      host: '203.0.113.$id'.replaceAll(RegExp(r'[a-z]'), '1'),
      port: 443,
      protocol: protocol,
      settings: s,
      createdAt: DateTime(2026),
    );

void main() {
  final front = _c('front', 'vless', const {'uuid': 'u'});

  test('SSH profile chained through an Xray profile gets the chain option', () {
    final ssh = _c('ssh', 'ssh', const {'user': 'u', 'chainVia': 'front'});
    final o = nativeOptionsFor(const AppSettings(), [front, ssh], ssh);
    expect((o['chain'] as Map)['protocol'], 'vless');
  });

  test('helper protocols other than SSH are not chained', () {
    final hy = _c('hy', 'hysteria2', const {'chainVia': 'front'});
    final o = nativeOptionsFor(const AppSettings(), [front, hy], hy);
    expect(o.containsKey('chain'), isFalse);
  });

  test('an SSH profile cannot be the front profile', () {
    final sshFront = _c('sf', 'ssh');
    final v = _c('v', 'vmess', const {'chainVia': 'sf'});
    final o = nativeOptionsFor(const AppSettings(), [sshFront, v], v);
    expect(o.containsKey('chain'), isFalse);
  });
}
