import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import '../demo.dart';
import 'vpn_channel.dart';

class HttpCheckResult {
  HttpCheckResult({
    required this.statusCode,
    required this.reason,
    required this.headers,
    required this.elapsed,
    this.error,
  });
  final int statusCode;
  final String reason;
  final Map<String, String> headers;
  final Duration elapsed;
  final String? error;
}

class IpInfo {
  const IpInfo({required this.ip, this.country, this.city, this.isp, this.asn, this.flag});
  final String ip;
  final String? country;
  final String? city;
  final String? isp;
  final String? asn;
  final String? flag;
}

class LocalAddress {
  const LocalAddress(this.interface, this.address);
  final String interface;
  final String address;

  bool get isMobile => RegExp(r'^(rmnet|ccmni|pdp|ppp|wwan|rmnet_data|seth|v4-rmnet)').hasMatch(interface);
  bool get isHotspot => RegExp(r'^(ap|swlan|wlan1|softap|wigig)').hasMatch(interface);
}

/// Real network diagnostics (TCP ping, DNS, HTTP, public IP, speed test).
abstract final class NetTools {
  static final _rnd = Random();

  static bool get available => !kIsWeb;

  /// HTTP client. With [viaTunnel] the request goes through Xray's local HTTP
  /// inbound, i.e. through the active VPN server.
  static http.Client client({bool viaTunnel = false}) {
    final hc = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8)
      ..userAgent = 'NikoRay/2.0';
    if (viaTunnel) {
      hc.findProxy = (_) => 'PROXY 127.0.0.1:${VpnChannel.localHttpPort}';
    }
    return IOClient(hc);
  }

  /// TCP connect time in ms, or -1 when unreachable.
  static Future<int> tcpPing(String host, int port, {Duration timeout = const Duration(seconds: 3)}) async {
    if (kShots || kIsWeb) {
      await Future<void>.delayed(Duration(milliseconds: 150 + _rnd.nextInt(400)));
      return 30 + _rnd.nextInt(180);
    }
    final sw = Stopwatch()..start();
    try {
      final s = await Socket.connect(host, port, timeout: timeout);
      sw.stop();
      s.destroy();
      return sw.elapsedMilliseconds;
    } catch (_) {
      return -1;
    }
  }

  /// HTTP latency of [url] through the tunnel (NekoBox / v2rayNG "URL test").
  static Future<int> urlTest(String url) async {
    if (kShots || kIsWeb) return 60 + _rnd.nextInt(40);
    final c = client(viaTunnel: true);
    final sw = Stopwatch()..start();
    try {
      final r = await c.get(Uri.parse(url)).timeout(const Duration(seconds: 8));
      sw.stop();
      return r.statusCode < 500 ? sw.elapsedMilliseconds : -1;
    } catch (_) {
      return -1;
    } finally {
      c.close();
    }
  }

  static Future<List<String>> lookup(String host) async {
    final list = await InternetAddress.lookup(host).timeout(const Duration(seconds: 6));
    return list.map((a) => '${a.address}  (${a.type == InternetAddressType.IPv6 ? 'IPv6' : 'IPv4'})').toList();
  }

  static Future<String?> reverse(String ip) async {
    try {
      final a = await InternetAddress(ip).reverse().timeout(const Duration(seconds: 6));
      return a.host;
    } catch (_) {
      return null;
    }
  }

  static Future<HttpCheckResult> httpCheck(
    String url, {
    String method = 'GET',
    bool viaTunnel = false,
    Map<String, String> headers = const {},
  }) async {
    final c = client(viaTunnel: viaTunnel);
    final sw = Stopwatch()..start();
    try {
      final uri = Uri.parse(url.contains('://') ? url : 'http://$url');
      final req = http.Request(method, uri)
        ..followRedirects = false
        ..headers.addAll(headers);
      final res = await c.send(req).timeout(const Duration(seconds: 10));
      sw.stop();
      await res.stream.drain<void>();
      return HttpCheckResult(
        statusCode: res.statusCode,
        reason: res.reasonPhrase ?? '',
        headers: res.headers,
        elapsed: sw.elapsed,
      );
    } catch (e) {
      sw.stop();
      return HttpCheckResult(statusCode: 0, reason: '', headers: const {}, elapsed: sw.elapsed, error: '$e');
    } finally {
      c.close();
    }
  }

  static Future<IpInfo> ipInfo({bool viaTunnel = false}) async {
    if (kShots || kIsWeb) {
      return const IpInfo(ip: '198.51.100.10', country: 'Türkiye', city: 'İstanbul', isp: 'Örnek Barındırma', asn: 'AS64500', flag: '🇹🇷');
    }
    final c = client(viaTunnel: viaTunnel);
    try {
      final r = await c.get(Uri.parse('https://ipwho.is/?lang=tr')).timeout(const Duration(seconds: 10));
      final j = jsonDecode(r.body) as Map<String, dynamic>;
      if (j['success'] == false) throw Exception(j['message'] ?? 'ipwho.is hata');
      final conn = (j['connection'] as Map?)?.cast<String, dynamic>() ?? const {};
      return IpInfo(
        ip: j['ip'] as String? ?? '?',
        country: j['country'] as String?,
        city: j['city'] as String?,
        isp: (conn['isp'] ?? conn['org']) as String?,
        asn: conn['asn'] == null ? null : 'AS${conn['asn']}',
        flag: (j['flag'] as Map?)?['emoji'] as String?,
      );
    } finally {
      c.close();
    }
  }

  /// Downloads up to [bytes] and reports progress as bytes/second.
  static Stream<double> downloadSpeed({bool viaTunnel = false, int bytes = 25000000}) async* {
    if (kShots || kIsWeb) {
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 150));
        yield 3.2e6 + _rnd.nextDouble() * 1.5e6;
      }
      return;
    }
    final c = client(viaTunnel: viaTunnel);
    try {
      final req = http.Request('GET', Uri.parse('https://speed.cloudflare.com/__down?bytes=$bytes'));
      final res = await c.send(req).timeout(const Duration(seconds: 10));
      final sw = Stopwatch()..start();
      var received = 0;
      var lastEmit = 0;
      await for (final chunk in res.stream.timeout(const Duration(seconds: 10))) {
        received += chunk.length;
        final ms = sw.elapsedMilliseconds;
        if (ms - lastEmit >= 200 && ms > 0) {
          lastEmit = ms;
          yield received / (ms / 1000);
        }
        if (ms > 15000) break;
      }
      final ms = max(sw.elapsedMilliseconds, 1);
      yield received / (ms / 1000);
    } finally {
      c.close();
    }
  }

  static Future<List<LocalAddress>> localAddresses() async {
    if (kShots || kIsWeb) {
      return const [LocalAddress('rmnet_data1', '10.172.44.19'), LocalAddress('ap0', '192.168.43.1')];
    }
    final out = <LocalAddress>[];
    for (final i in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
      for (final a in i.addresses) {
        if (!a.isLoopback) out.add(LocalAddress(i.name, a.address));
      }
    }
    return out;
  }
}
