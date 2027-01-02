import 'dart:convert';

import 'package:uuid/uuid.dart';
import 'package:yaml/yaml.dart';

import '../models/vpn_config.dart';
import 'custom_json.dart';

/// Structured subscription formats: Clash / Clash Meta (mihomo) YAML and
/// sing-box JSON. Only proxies are imported; routing rules are ignored
/// (same behaviour as NekoBox).
/// `format` value of a NikoRay profile file.
const kProfileFileFormat = 'nikoray-profiles';

abstract final class ConfigFormats {
  static const _uuid = Uuid();

  static List<VpnConfig>? tryParse(String body, {String group = kLocalGroup}) {
    final t = body.trimLeft();
    try {
      if (t.startsWith('{')) {
        final j = jsonDecode(t);
        if (j is Map && j['format'] == kProfileFileFormat) return _nikoray(j, group);
        if (CustomJson.isXray(j)) return [CustomJson.toProfile(t, group: group)];
        if (j is Map && j['outbounds'] is List) return _singBox(j['outbounds'] as List, group);
      }
      if (RegExp(r'^proxies\s*:', multiLine: true).hasMatch(t)) {
        final y = loadYaml(t);
        if (y is YamlMap && y['proxies'] is YamlList) return _clash(y['proxies'] as YamlList, group);
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  // ── NikoRay profile file (.json, NetMod-style single profile export) ──────

  /// Builds the JSON text of a profile file. Locked profiles are left out and
  /// app-internal keys (starting with `_`) are dropped.
  static String encodeProfiles(Iterable<VpnConfig> configs) {
    final list = configs.where((c) => c.settings['_locked'] != true).map((c) {
      final j = c.toJson()
        ..remove('id')
        ..remove('group')
        ..remove('lastPing')
        ..remove('isFavorite');
      j['settings'] = {
        for (final e in c.settings.entries)
          if (!e.key.startsWith('_') && e.key != 'chainVia') e.key: e.value,
      };
      return j;
    }).toList();
    return const JsonEncoder.withIndent('  ').convert({'format': kProfileFileFormat, 'version': 1, 'configs': list});
  }

  static List<VpnConfig> _nikoray(Map j, String group) {
    final out = <VpnConfig>[];
    for (final raw in (j['configs'] as List? ?? const [])) {
      if (raw is! Map) continue;
      try {
        final m = Map<String, dynamic>.from(raw);
        if (_s(m['protocol']).isEmpty) continue;
        final s = Map<String, dynamic>.from(m['settings'] as Map? ?? const {})
          ..removeWhere((k, _) => k.startsWith('_'));
        if (m['protocol'] == 'custom') {
          out.add(CustomJson.toProfile(_s(s['json']), group: group, name: _s(m['name'])));
          continue;
        }
        out.add(_make('${m['protocol'] ?? ''}', _s(m['name']), _s(m['host']), m['port'], s, group));
      } catch (_) {}
    }
    return out;
  }

  static VpnConfig _make(String proto, String name, String host, Object? port, Map<String, dynamic> s, String group) {
    final p = port is int ? port : int.tryParse('$port') ?? 0;
    if (host.isEmpty || p <= 0) throw const FormatException('host/port');
    return VpnConfig(
      id: _uuid.v4(),
      name: name.isEmpty ? '$host:$p' : name,
      host: host,
      port: p,
      protocol: proto,
      settings: s,
      group: group,
      createdAt: DateTime.now(),
    );
  }

  static String _s(Object? v) => v == null ? '' : '$v';
  static bool _b(Object? v) => v == true || v == 'true' || v == 1;

  // ── Clash ─────────────────────────────────────────────────────────────────

  static List<VpnConfig> _clash(YamlList proxies, String group) {
    final out = <VpnConfig>[];
    for (final raw in proxies) {
      if (raw is! YamlMap) continue;
      final m = Map<String, dynamic>.from(raw.map((k, v) => MapEntry('$k', v)));
      try {
        final c = _clashOne(m, group);
        if (c != null) out.add(c);
      } catch (_) {}
    }
    return out;
  }

  static Map<String, dynamic> _clashStream(Map<String, dynamic> m) {
    final net = _s(m['network']).isEmpty ? 'tcp' : _s(m['network']);
    final ws = (m['ws-opts'] as Map?) ?? const {};
    final grpc = (m['grpc-opts'] as Map?) ?? const {};
    final h2 = (m['h2-opts'] as Map?) ?? const {};
    final reality = (m['reality-opts'] as Map?) ?? const {};
    final headers = (ws['headers'] as Map?) ?? const {};
    final tls = _b(m['tls']) || reality.isNotEmpty;
    final alpn = m['alpn'];
    return {
      'network': net == 'http' ? 'tcp' : net,
      'headerType': net == 'http' ? 'http' : 'none',
      'path': _s(ws['path'] ?? (h2['path'])),
      'reqHost': _s(headers['Host'] ?? headers['host']),
      'serviceName': _s(grpc['grpc-service-name']),
      'tls': reality.isNotEmpty ? 'reality' : (tls ? 'tls' : 'none'),
      'sni': _s(m['servername'] ?? m['sni']),
      'fp': _s(m['client-fingerprint']),
      'alpn': alpn is List ? alpn.join(',') : _s(alpn),
      'allowInsecure': _b(m['skip-cert-verify']),
      'publicKey': _s(reality['public-key']),
      'shortId': _s(reality['short-id']),
    };
  }

  static VpnConfig? _clashOne(Map<String, dynamic> m, String g) {
    final name = _s(m['name']);
    final host = _s(m['server']);
    final port = m['port'];
    switch (_s(m['type']).toLowerCase()) {
      case 'vmess':
        return _make('vmess', name, host, port, {
          'uuid': _s(m['uuid']),
          'aid': int.tryParse(_s(m['alterId'])) ?? 0,
          'cipher': _s(m['cipher']).isEmpty ? 'auto' : _s(m['cipher']),
          ..._clashStream(m),
        }, g);
      case 'vless':
        return _make('vless', name, host, port, {'uuid': _s(m['uuid']), 'flow': _s(m['flow']), ..._clashStream(m)}, g);
      case 'trojan':
        final st = _clashStream(m);
        final ss = (m['ss-opts'] as Map?) ?? const {};
        if (_b(ss['enabled'])) {
          return _make('trojan-go', name, host, port, {
            'password': _s(m['password']),
            for (final k in const ['network', 'path', 'reqHost', 'sni', 'fp', 'allowInsecure']) k: st[k],
            'ssMethod': _s(ss['method']).toLowerCase(),
            'ssPassword': _s(ss['password']),
          }, g);
        }
        if (st['tls'] == 'none') st['tls'] = 'tls';
        return _make('trojan', name, host, port, {'password': _s(m['password']), ...st}, g);
      case 'ss':
        final base = {'method': _s(m['cipher']), 'password': _s(m['password'])};
        final po = (m['plugin-opts'] as Map?) ?? const {};
        if (_s(m['plugin']) == 'shadow-tls') {
          return _make('shadowtls', name, host, port, {
            ...base,
            'sni': _s(po['host']),
            'tlsPassword': _s(po['password']),
            'tlsVersion': _s(po['version']).isEmpty ? '2' : _s(po['version']),
          }, g);
        }
        return _make('shadowsocks', name, host, port, base, g);
      case 'anytls':
        final alpn = m['alpn'];
        return _make('anytls', name, host, port, {
          'password': _s(m['password']),
          'sni': _s(m['sni']),
          'alpn': alpn is List ? alpn.join(',') : _s(alpn),
          'fp': _s(m['client-fingerprint']),
          'allowInsecure': _b(m['skip-cert-verify']),
        }, g);
      case 'mieru':
        final range = _s(m['port-range']);
        return _make('mieru', name, host, port ?? int.tryParse(range.split('-').first), {
          'user': _s(m['username']),
          'password': _s(m['password']),
          'ports': range,
          'mieruTransport': _s(m['transport']).isEmpty ? 'TCP' : _s(m['transport']).toUpperCase(),
          'multiplexing': _s(m['multiplexing']).isEmpty ? 'MULTIPLEXING_LOW' : _s(m['multiplexing']),
        }, g);
      case 'socks5':
        return _make('socks', name, host, port, {'user': _s(m['username']), 'password': _s(m['password'])}, g);
      case 'http':
        return _make('http', name, host, port, {
          'user': _s(m['username']),
          'password': _s(m['password']),
          'tls': _b(m['tls']) ? 'tls' : 'none',
          'sni': _s(m['sni']),
        }, g);
      case 'hysteria2':
        return _make('hysteria2', name, host, port, {
          'password': _s(m['password']),
          'sni': _s(m['sni']),
          'allowInsecure': _b(m['skip-cert-verify']),
          'obfs': _s(m['obfs']),
          'obfsPassword': _s(m['obfs-password']),
          'ports': _s(m['ports']),
        }, g);
      case 'hysteria':
        return _make('hysteria', name, host, port, {
          'authStr': _s(m['auth-str'] ?? m['auth_str']),
          'sni': _s(m['sni']),
          'allowInsecure': _b(m['skip-cert-verify']),
          'obfs': _s(m['obfs']),
          'upMbps': int.tryParse(_s(m['up']).replaceAll(RegExp(r'\D'), '')) ?? 50,
          'downMbps': int.tryParse(_s(m['down']).replaceAll(RegExp(r'\D'), '')) ?? 100,
        }, g);
      case 'tuic':
        final alpn = m['alpn'];
        return _make('tuic', name, host, port, {
          'uuid': _s(m['uuid']),
          'password': _s(m['password']),
          'sni': _s(m['sni']),
          'alpn': alpn is List ? alpn.join(',') : _s(alpn),
          'congestion': _s(m['congestion-controller']).isEmpty ? 'bbr' : _s(m['congestion-controller']),
          'allowInsecure': _b(m['skip-cert-verify']),
        }, g);
      case 'wireguard':
        final reserved = m['reserved'];
        return _make('wireguard', name, host, port, {
          'secretKey': _s(m['private-key']),
          'publicKey': _s(m['public-key']),
          'preSharedKey': _s(m['pre-shared-key']),
          'address': [_s(m['ip']), _s(m['ipv6'])].where((e) => e.isNotEmpty).join(','),
          'reserved': reserved is List ? reserved.join(',') : _s(reserved),
          'mtu': int.tryParse(_s(m['mtu'])) ?? 1420,
        }, g);
      case 'ssh':
        return _make('ssh', name, host, port, {
          'user': _s(m['username']),
          'password': _s(m['password']),
          'privateKey': _s(m['private-key']),
          'sshMode': 'direct',
          'udpgw': '127.0.0.1:7300',
        }, g);
    }
    return null;
  }

  // ── sing-box ──────────────────────────────────────────────────────────────

  static List<VpnConfig> _singBox(List outbounds, String group) {
    final out = <VpnConfig>[];
    for (final raw in outbounds) {
      if (raw is! Map) continue;
      try {
        final c = _sbOne(Map<String, dynamic>.from(raw), group, outbounds);
        if (c != null) out.add(c);
      } catch (_) {}
    }
    return out;
  }

  static Map<String, dynamic> _sbStream(Map<String, dynamic> o) {
    final tls = (o['tls'] as Map?) ?? const {};
    final reality = (tls['reality'] as Map?) ?? const {};
    final utls = (tls['utls'] as Map?) ?? const {};
    final tr = (o['transport'] as Map?) ?? const {};
    final type = _s(tr['type']);
    final headers = (tr['headers'] as Map?) ?? const {};
    final host = tr['host'];
    final alpn = tls['alpn'];
    return {
      'network': switch (type) { '' => 'tcp', 'http' => 'h2', _ => type },
      'path': _s(tr['path']),
      'reqHost': _s(headers['Host'] ?? (host is List ? (host.isEmpty ? '' : host.first) : host)),
      'serviceName': _s(tr['service_name']),
      'tls': _b(reality['enabled']) ? 'reality' : (_b(tls['enabled']) ? 'tls' : 'none'),
      'sni': _s(tls['server_name']),
      'fp': _s(utls['fingerprint']),
      'alpn': alpn is List ? alpn.join(',') : _s(alpn),
      'allowInsecure': _b(tls['insecure']),
      'publicKey': _s(reality['public_key']),
      'shortId': _s(reality['short_id']),
    };
  }

  static VpnConfig? _sbOne(Map<String, dynamic> o, String g, List all) {
    final name = _s(o['tag']);
    final host = _s(o['server']);
    final port = o['server_port'];
    final tls = (o['tls'] as Map?) ?? const {};
    switch (_s(o['type'])) {
      case 'vmess':
        return _make('vmess', name, host, port, {
          'uuid': _s(o['uuid']),
          'aid': (o['alter_id'] as num?)?.toInt() ?? 0,
          'cipher': _s(o['security']).isEmpty ? 'auto' : _s(o['security']),
          ..._sbStream(o),
        }, g);
      case 'vless':
        return _make('vless', name, host, port, {'uuid': _s(o['uuid']), 'flow': _s(o['flow']), ..._sbStream(o)}, g);
      case 'trojan':
        return _make('trojan', name, host, port, {'password': _s(o['password']), ..._sbStream(o)}, g);
      case 'shadowsocks':
        final base = {'method': _s(o['method']), 'password': _s(o['password'])};
        // Shadowsocks behind ShadowTLS: the server address lives in the detour outbound.
        final front = all.whereType<Map>().where((x) => x['type'] == 'shadowtls' && x['tag'] == o['detour']).firstOrNull;
        if (front != null) {
          return _make('shadowtls', name, _s(front['server']), front['server_port'], {
            ...base,
            'sni': _s((front['tls'] as Map?)?['server_name']),
            'tlsPassword': _s(front['password']),
            'tlsVersion': _s(front['version'] ?? 1),
          }, g);
        }
        return _make('shadowsocks', name, host, port, base, g);
      case 'anytls':
        final alpn = tls['alpn'];
        return _make('anytls', name, host, port, {
          'password': _s(o['password']),
          'sni': _s(tls['server_name']),
          'alpn': alpn is List ? alpn.join(',') : _s(alpn),
          'fp': _s((tls['utls'] as Map?)?['fingerprint']),
          'allowInsecure': _b(tls['insecure']),
        }, g);
      case 'naive':
        return _make('naive', name, host, port, {
          'user': _s(o['username']),
          'password': _s(o['password']),
          'naiveProto': _b(o['quic']) ? 'quic' : 'https',
        }, g);
      case 'socks':
        return _make('socks', name, host, port, {'user': _s(o['username']), 'password': _s(o['password'])}, g);
      case 'http':
        return _make('http', name, host, port, {'user': _s(o['username']), 'password': _s(o['password']), ..._sbStream(o)}, g);
      case 'hysteria2':
        final obfs = (o['obfs'] as Map?) ?? const {};
        final ports = o['server_ports'];
        return _make('hysteria2', name, host, port ?? 443, {
          'password': _s(o['password']),
          'sni': _s(tls['server_name']),
          'allowInsecure': _b(tls['insecure']),
          'obfs': _s(obfs['type']),
          'obfsPassword': _s(obfs['password']),
          'ports': ports is List ? ports.join(',').replaceAll(':', '-') : '',
          'upMbps': (o['up_mbps'] as num?)?.toInt() ?? 0,
          'downMbps': (o['down_mbps'] as num?)?.toInt() ?? 0,
        }, g);
      case 'hysteria':
        return _make('hysteria', name, host, port, {
          'authStr': _s(o['auth_str']),
          'sni': _s(tls['server_name']),
          'allowInsecure': _b(tls['insecure']),
          'obfs': _s(o['obfs']),
          'upMbps': (o['up_mbps'] as num?)?.toInt() ?? 50,
          'downMbps': (o['down_mbps'] as num?)?.toInt() ?? 100,
        }, g);
      case 'tuic':
        final alpn = tls['alpn'];
        return _make('tuic', name, host, port, {
          'uuid': _s(o['uuid']),
          'password': _s(o['password']),
          'sni': _s(tls['server_name']),
          'alpn': alpn is List ? alpn.join(',') : '',
          'congestion': _s(o['congestion_control']).isEmpty ? 'bbr' : _s(o['congestion_control']),
          'allowInsecure': _b(tls['insecure']),
        }, g);
      case 'wireguard':
        final local = o['local_address'];
        final reserved = o['reserved'];
        return _make('wireguard', name, host, port, {
          'secretKey': _s(o['private_key']),
          'publicKey': _s(o['peer_public_key']),
          'preSharedKey': _s(o['pre_shared_key']),
          'address': local is List ? local.join(',') : _s(local),
          'reserved': reserved is List ? reserved.join(',') : '',
          'mtu': (o['mtu'] as num?)?.toInt() ?? 1420,
        }, g);
      case 'ssh':
        return _make('ssh', name, host, port ?? 22, {
          'user': _s(o['user']),
          'password': _s(o['password']),
          'privateKey': _s(o['private_key']),
          'sshMode': 'direct',
          'udpgw': '127.0.0.1:7300',
        }, g);
    }
    return null;
  }
}
