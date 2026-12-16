import 'package:flutter_test/flutter_test.dart';
import 'package:nikoray/core/models/app_settings.dart';
import 'package:nikoray/core/models/vpn_config.dart';
import 'package:nikoray/core/providers/connection_provider.dart';

VpnConfig _c(String id, String protocol, [Map<String, dynamic> s = const {}]) => VpnConfig(
      id: id,
      name: id,
      host: 'srv-$id.example.com',
      port: 443,
      protocol: protocol,
      settings: s,
      createdAt: DateTime(2026),
    );

void main() {
  group('load balancing', () {
    test('adds Xray members with the chosen strategy', () {
      final a = _c('a', 'vless', {'balanceWith': ['b', 'c', 's'], 'balanceStrategy': 'roundRobin'});
      final all = [a, _c('b', 'trojan'), _c('c', 'vmess'), _c('s', 'ssh')];
      final o = nativeOptionsFor(const AppSettings(), all, a);
      final bal = o['balance'] as Map;
      expect(bal['strategy'], 'roundRobin');
      // SSH runs in the helper engine, so it cannot share an Xray balancer.
      expect((bal['members'] as List).map((m) => m['host']), ['srv-b.example.com', 'srv-c.example.com']);
    });

    test('unknown strategy falls back to leastPing; comma string accepted', () {
      final a = _c('a', 'vless', {'balanceWith': 'b', 'balanceStrategy': 'bogus'});
      final o = nativeOptionsFor(const AppSettings(), [a, _c('b', 'vless')], a);
      expect((o['balance'] as Map)['strategy'], 'leastPing');
    });

    test('no balance when chained or when the profile is not Xray', () {
      final chained = _c('a', 'vless', {'balanceWith': ['b'], 'chainVia': 'c'});
      final all = [chained, _c('b', 'vless'), _c('c', 'vless')];
      expect(nativeOptionsFor(const AppSettings(), all, chained)['balance'], isNull);
      final ssh = _c('s', 'ssh', {'balanceWith': ['b']});
      expect(nativeOptionsFor(const AppSettings(), [ssh, _c('b', 'vless')], ssh)['balance'], isNull);
    });

    test('self and missing ids are ignored', () {
      final a = _c('a', 'vless', {'balanceWith': ['a', 'zzz']});
      expect(nativeOptionsFor(const AppSettings(), [a], a)['balance'], isNull);
    });
  });

  group('settings', () {
    test('noise is sent to the engine and survives a JSON round trip', () {
      const s = AppSettings(noise: true, noiseType: 'str', noisePacket: 'hello', noiseDelay: '5-10');
      expect(s.toNativeOptions()['noise'], {'enabled': true, 'type': 'str', 'packet': 'hello', 'delay': '5-10'});
      final back = AppSettings.fromJson(s.toJson());
      expect(back.noise, isTrue);
      expect(back.noisePacket, 'hello');
    });

    test('auto ping uses its own URL or falls back to the test URL', () {
      expect(const AppSettings().pingUrl, const AppSettings().testUrl);
      expect(const AppSettings(autoPingUrl: ' https://example.com/ ').pingUrl, 'https://example.com/');
      expect(AppSettings.fromJson(const {}).autoPingSeconds, 20);
    });
  });
}
