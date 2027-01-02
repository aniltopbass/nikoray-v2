import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../models/vpn_config.dart';
import 'custom_json.dart';

const _uuid = Uuid();

/// Result of parsing one or more DarkTunnel (`.dark` / `.dark.backup`) entries.
class DarkTunnelParseResult {
  const DarkTunnelParseResult(
    this.configs, {
    this.skipped = 0,
    this.lockedCount = 0,
    this.unsupportedCount = 0,
  });

  final List<VpnConfig> configs;
  final int skipped;
  final int lockedCount;
  final int unsupportedCount;
}

/// DarkTunnel (`.dark` / `darktunnel://...` / `.dark.backup`) unlocked codec.
///
/// Format: `"darktunnel://" + base64url(compact UTF-8 JSON)` (with `=` padding).
/// Fields equal to DarkTunnel's default values are omitted on encode so output
/// stays compatible with the app's kotlinx.serialization format.
///
/// Locked DarkTunnel files containing `encryptedLockedConfig` are detected and
/// reported honestly without decrypting third-party protected payloads.
abstract final class DarkTunnel {
  static const prefix = 'darktunnel://';

  static const defaultPayload = '[method] [host_port] [protocol][crlf]Host: [host][crlf]'
      'Service: SSH[crlf]Mode: Bypass[crlf][crlf]';

  static const _dSsh = <String, Object>{
    'host': 'localhost',
    'port': 22,
    'username': 'username',
    'password': 'password',
  };

  static const _dDnstt = <String, Object>{
    'udpDnsHost': '1.1.1.1',
    'udpDnsPort': 53,
    'serverName': '',
    'publicKey': '',
  };

  static const _dInject = <String, Object>{
    'enabled': false,
    'mode': 'DIRECT',
    'serverNameIndication': '',
    'proxyHost': 'localhost',
    'proxyPort': 8080,
    'dnsttUdpDnsHost': '1.1.1.1',
    'dnsttUdpDnsPort': 53,
    'dnsttServerName': '',
    'dnsttPublicKey': '',
    'payload': defaultPayload,
    'payloadEnhanced': false,
  };

  static Map<String, Object> _dV2ray(String transport) => <String, Object>{
        'host': 'localhost',
        'port': 80,
        'uuid': '',
        'transportNetwork': transport,
        'tls': true,
        'serverNameIndication': '',
        'mux': false,
        'wsPath': '',
        'wsHeaderHost': '',
        'grpcServiceName': '',
      };

  static const _supportedTypes = {
    'UNSUPPORTED',
    'SSH',
    'SSH_DNSTT',
    'OPENVPN',
    'VMESS',
    'VLESS',
    'TROJAN',
    'SHADOWSOCKS',
    'V2RAY_CUSTOM_CONFIG',
  };

  static bool isDarkTunnel(String text) {
    for (final raw in text.split(RegExp(r'[\r\n]+'))) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      if (line.toLowerCase().startsWith(prefix)) return true;
    }
    return false;
  }

  /// True when [text] has at least one non-empty line and every line starts with `darktunnel://`.
  static bool isOnlyDarkTunnel(String text) {
    var sawLine = false;
    for (final raw in text.split(RegExp(r'[\r\n]+'))) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      if (!line.toLowerCase().startsWith(prefix)) return false;
      sawLine = true;
    }
    return sawLine;
  }

  static bool isLockedMap(Map<String, dynamic> raw) {
    final blob = raw['encryptedLockedConfig'];
    return blob is String && blob.isNotEmpty;
  }

  /// Decodes a single `darktunnel://...` string into its outer JSON map.
  /// Works on both unlocked and locked configs (without decrypting locked blobs).
  static Map<String, dynamic> decodeRaw(String text) {
    final trimmed = text.trim();
    if (!trimmed.toLowerCase().startsWith(prefix)) {
      throw const FormatException('Geçerli bir DarkTunnel bağlantısı değil');
    }
    var payload = trimmed.substring(prefix.length).replaceAll(RegExp(r'\s'), '');
    if (payload.isEmpty) {
      throw const FormatException('DarkTunnel içeriği boş');
    }
    final pad = payload.length % 4;
    if (pad == 1) {
      throw const FormatException('DarkTunnel base64 uzunluğu geçersiz');
    }
    if (pad > 0) payload += '=' * (4 - pad);
    final bytes = base64Url.decode(payload);
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! Map) {
      throw const FormatException('DarkTunnel verisi JSON nesnesi değil');
    }
    return Map<String, dynamic>.from(decoded);
  }

  /// Encodes a normalized DarkTunnel config map using compact JSON (defaults omitted)
  /// wrapped with `darktunnel://` + URL-safe Base64 (padding kept).
  static String encodeRaw(Map<String, dynamic> cfg) {
    final type = _s(cfg['type']);
    if (!_supportedTypes.contains(type)) {
      throw FormatException('Desteklenmeyen DarkTunnel türü: $type');
    }
    final normalized = _emitTunnel(cfg);
    final jsonText = jsonEncode(normalized);
    return '$prefix${base64Url.encode(utf8.encode(jsonText))}';
  }

  /// Parses a single `.dark` line or multi-line `.dark.backup` text into NikoRay profiles.
  static DarkTunnelParseResult parseMany(String text, {String group = kLocalGroup}) {
    final out = <VpnConfig>[];
    var skipped = 0;
    var lockedCount = 0;
    var unsupportedCount = 0;

    for (final rawLine in text.split(RegExp(r'[\r\n]+'))) {
      final line = rawLine.trim();
      if (line.isEmpty || !line.toLowerCase().startsWith(prefix)) continue;
      final Map<String, dynamic> obj;
      try {
        obj = decodeRaw(line);
      } catch (_) {
        skipped++;
        continue;
      }
      if (isLockedMap(obj)) {
        lockedCount++;
        continue;
      }
      final type = _s(obj['type']).toUpperCase();
      if (type == 'OPENVPN' || type == 'UNSUPPORTED') {
        unsupportedCount++;
        continue;
      }
      final cfg = _toProfile(obj, group: group);
      if (cfg == null) {
        skipped++;
      } else {
        out.add(cfg);
      }
    }

    return DarkTunnelParseResult(
      out,
      skipped: skipped,
      lockedCount: lockedCount,
      unsupportedCount: unsupportedCount,
    );
  }

  /// Parses a single unlocked `darktunnel://...` line into a [VpnConfig], or null.
  static VpnConfig? parseOne(String line, {String group = kLocalGroup}) {
    final res = parseMany(line, group: group);
    return res.configs.isEmpty ? null : res.configs.first;
  }

  /// Exports an unlocked NikoRay [VpnConfig] to a `darktunnel://...` string.
  /// Returns null for locked profiles or protocols not supported by DarkTunnel.
  static String? encodeConfig(VpnConfig c) {
    if (c.settings['_locked'] == true) return null;
    final s = c.settings;
    switch (c.protocol) {
      case 'ssh':
        final mode = _s(s['sshMode'], 'direct');
        final hasInject = mode != 'direct';
        final dtMode = switch (mode) {
          'ssl' => 'DIRECT_SNI',
          'ssl-payload' => 'PROXY_SNI',
          'payload' || 'ws' => 'PROXY',
          _ => 'DIRECT',
        };
        final inject = <String, dynamic>{
          if (hasInject) 'enabled': true,
          if (hasInject) 'mode': dtMode,
          if (_s(s['sni']).isNotEmpty) 'serverNameIndication': _s(s['sni']),
          if (_s(s['proxyHost']).isNotEmpty) 'proxyHost': _s(s['proxyHost']),
          if (_i(s['proxyPort']) > 0) 'proxyPort': _i(s['proxyPort']),
          if (_s(s['payload']).isNotEmpty) 'payload': _s(s['payload']),
        };
        return encodeRaw({
          'id': 0,
          'type': 'SSH',
          'name': c.name,
          'sshTunnelConfig': {
            'sshConfig': {
              'host': c.host,
              'port': c.port,
              'username': _s(s['user']),
              'password': _s(s['password']),
            },
            if (hasInject) 'injectConfig': inject,
          },
        });
      case 'slowdns':
        final resolver = _s(s['dnsResolver'], '1.1.1.1:53');
        final parts = resolver.split(':');
        final dnsHost = parts.first.isEmpty ? '1.1.1.1' : parts.first;
        final dnsPort = parts.length > 1 ? (int.tryParse(parts.last) ?? 53) : 53;
        return encodeRaw({
          'id': 0,
          'type': 'SSH_DNSTT',
          'name': c.name,
          'sshDnsttTunnelConfig': {
            'sshConfig': {
              'host': c.host,
              'port': c.port,
              'username': _s(s['user']),
              'password': _s(s['password']),
            },
            'dnsttConfig': {
              'udpDnsHost': dnsHost,
              'udpDnsPort': dnsPort,
              'serverName': _s(s['nsDomain']),
              'publicKey': _s(s['pubKey']),
            },
          },
        });
      case 'vmess':
      case 'vless':
      case 'trojan':
      case 'shadowsocks':
        final type = c.protocol.toUpperCase();
        final holder = '${c.protocol}TunnelConfig';
        final net = switch (c.network) {
          'ws' => 'WEBSOCKET',
          'grpc' => 'GRPC',
          _ => 'TCP',
        };
        final cred = (c.protocol == 'vmess' || c.protocol == 'vless') ? _s(s['uuid']) : _s(s['password']);
        return encodeRaw({
          'id': 0,
          'type': type,
          'name': c.name,
          holder: {
            'v2rayConfig': {
              'host': c.host,
              'port': c.port,
              'uuid': cred,
              'transportNetwork': net,
              'tls': c.security != 'none',
              'serverNameIndication': _s(s['sni']),
              'mux': false,
              'wsPath': _s(s['path']),
              'wsHeaderHost': _s(s['reqHost']),
              'grpcServiceName': _s(s['serviceName']),
            },
          },
        });
      case 'custom':
        final rawJson = _s(s['json']);
        if (rawJson.isEmpty) return null;
        return encodeRaw({
          'id': 0,
          'type': 'V2RAY_CUSTOM_CONFIG',
          'name': c.name,
          'v2rayCustomConfigTunnelConfig': {'v2rayCustomConfig': rawJson},
        });
      default:
        return null;
    }
  }

  /// Encodes multiple unlocked profiles as a multi-line `.dark.backup` file.
  static String encodeBackup(Iterable<VpnConfig> configs) {
    final lines = configs.map(encodeConfig).whereType<String>().toList();
    return lines.isEmpty ? '' : '${lines.join('\n')}\n';
  }

  // ── Internal conversion ───────────────────────────────────────────────────

  static VpnConfig? _toProfile(Map<String, dynamic> obj, {required String group}) {
    final type = _s(obj['type']).toUpperCase();
    final name = _s(obj['name']);
    switch (type) {
      case 'SSH':
        final holder = _map(obj['sshTunnelConfig']);
        final ssh = _map(holder['sshConfig']);
        final inj = _map(holder['injectConfig']);
        final host = _s(ssh['host'], _s(_dSsh['host']));
        final port = _i(ssh['port'], _i(_dSsh['port']));
        if (host.isEmpty || port <= 0) return null;
        final user = _s(ssh['username'], _s(_dSsh['username']));
        final pass = _s(ssh['password'], _s(_dSsh['password']));
        final injEnabled = _b(inj['enabled']);
        final injMode = _s(inj['mode'], 'DIRECT').toUpperCase();
        if (injEnabled && injMode == 'DNSTT') {
          final dnsHost = _s(inj['dnsttUdpDnsHost'], '1.1.1.1');
          final dnsPort = _i(inj['dnsttUdpDnsPort'], 53);
          return VpnConfig(
            id: _uuid.v4(),
            name: name.isEmpty ? '$host:$port' : name,
            host: host,
            port: port,
            protocol: 'slowdns',
            settings: {
              'user': user,
              'password': pass,
              'nsDomain': _s(inj['dnsttServerName']),
              'pubKey': _s(inj['dnsttPublicKey']),
              'dnsTransport': 'udp',
              'dnsResolver': '$dnsHost:$dnsPort',
              'udpgw': '127.0.0.1:7300',
            },
            group: group,
            createdAt: DateTime.now(),
          );
        }
        final sshMode = !injEnabled
            ? 'direct'
            : switch (injMode) {
                'DIRECT_SNI' => 'ssl',
                'PROXY' => 'payload',
                'PROXY_SNI' => 'ssl-payload',
                _ => 'payload',
              };
        final payload = _s(inj['payload'], defaultPayload);
        final sni = _s(inj['serverNameIndication']);
        final proxyHost = _s(inj['proxyHost']);
        final proxyPort = _i(inj['proxyPort'], 8080);
        return VpnConfig(
          id: _uuid.v4(),
          name: name.isEmpty ? '$host:$port' : name,
          host: host,
          port: port,
          protocol: 'ssh',
          settings: {
            'user': user,
            'password': pass,
            'sshMode': sshMode,
            if (injEnabled && sshMode != 'ssl') 'payload': payload,
            if (sshMode == 'payload' && proxyHost.isNotEmpty) 'proxyHost': proxyHost,
            if (sshMode == 'payload' && proxyHost.isNotEmpty) 'proxyPort': proxyPort,
            'ssl': sshMode == 'ssl' || sshMode == 'ssl-payload',
            if (sni.isNotEmpty) 'sni': sni,
            'allowInsecure': true,
            'udpgw': '127.0.0.1:7300',
          },
          group: group,
          createdAt: DateTime.now(),
        );

      case 'SSH_DNSTT':
        final holder = _map(obj['sshDnsttTunnelConfig']);
        final ssh = _map(holder['sshConfig']);
        final dnstt = _map(holder['dnsttConfig']);
        final host = _s(ssh['host'], _s(_dSsh['host']));
        final port = _i(ssh['port'], _i(_dSsh['port']));
        if (host.isEmpty || port <= 0) return null;
        final dnsHost = _s(dnstt['udpDnsHost'], '1.1.1.1');
        final dnsPort = _i(dnstt['udpDnsPort'], 53);
        return VpnConfig(
          id: _uuid.v4(),
          name: name.isEmpty ? '$host:$port' : name,
          host: host,
          port: port,
          protocol: 'slowdns',
          settings: {
            'user': _s(ssh['username'], _s(_dSsh['username'])),
            'password': _s(ssh['password'], _s(_dSsh['password'])),
            'nsDomain': _s(dnstt['serverName']),
            'pubKey': _s(dnstt['publicKey']),
            'dnsTransport': 'udp',
            'dnsResolver': '$dnsHost:$dnsPort',
            'udpgw': '127.0.0.1:7300',
          },
          group: group,
          createdAt: DateTime.now(),
        );

      case 'VMESS':
      case 'VLESS':
      case 'TROJAN':
      case 'SHADOWSOCKS':
        final (holderKey, defaultTransport, proto) = switch (type) {
          'VMESS' => ('vmessTunnelConfig', 'WEBSOCKET', 'vmess'),
          'VLESS' => ('vlessTunnelConfig', 'WEBSOCKET', 'vless'),
          'TROJAN' => ('trojanTunnelConfig', 'TCP', 'trojan'),
          _ => ('shadowsocksTunnelConfig', 'TCP', 'shadowsocks'),
        };
        final holder = _map(obj[holderKey]);
        final v2 = _map(holder['v2rayConfig']);
        final host = _s(v2['host'], 'localhost');
        final port = _i(v2['port'], 80);
        if (host.isEmpty || port <= 0) return null;
        final rawNet = _s(v2['transportNetwork'], defaultTransport).toUpperCase();
        final network = switch (rawNet) {
          'WEBSOCKET' => 'ws',
          'GRPC' => 'grpc',
          _ => 'tcp',
        };
        final tls = v2.containsKey('tls') ? _b(v2['tls']) : true;
        final cred = _s(v2['uuid']);
        final sni = _s(v2['serverNameIndication']);
        final wsPath = _s(v2['wsPath']);
        final wsHost = _s(v2['wsHeaderHost']);
        final grpcService = _s(v2['grpcServiceName']);
        final settings = <String, dynamic>{
          if (proto == 'vmess') ...{'uuid': cred, 'aid': 0, 'cipher': 'auto'},
          if (proto == 'vless') ...{'uuid': cred, 'flow': ''},
          if (proto == 'trojan') 'password': cred,
          if (proto == 'shadowsocks') ...{'password': cred, 'method': 'chacha20-ietf-poly1305'},
          'network': network,
          'tls': tls ? 'tls' : 'none',
          if (sni.isNotEmpty) 'sni': sni,
          if (wsPath.isNotEmpty) 'path': wsPath,
          if (wsHost.isNotEmpty) 'reqHost': wsHost,
          if (grpcService.isNotEmpty) 'serviceName': grpcService,
        };
        return VpnConfig(
          id: _uuid.v4(),
          name: name.isEmpty ? '$host:$port' : name,
          host: host,
          port: port,
          protocol: proto,
          settings: settings,
          group: group,
          createdAt: DateTime.now(),
        );

      case 'V2RAY_CUSTOM_CONFIG':
        final holder = _map(obj['v2rayCustomConfigTunnelConfig']);
        final rawJson = _s(holder['v2rayCustomConfig']);
        if (rawJson.trim().isEmpty || CustomJson.validate(rawJson) != null) return null;
        return CustomJson.toProfile(rawJson, group: group, name: name);

      default:
        return null;
    }
  }

  // Exact field descriptor order + omit defaults (kotlinx encodeDefaults=false)
  static Map<String, dynamic> _emitTunnel(Map<String, dynamic> cfg) {
    final out = <String, dynamic>{};
    final id = _i(cfg['id']);
    if (id != 0) out['id'] = id;
    out['type'] = _s(cfg['type']);
    out['name'] = _s(cfg['name']);

    void putHolder(String key, Map<String, dynamic> Function(Map<String, dynamic>) fn) {
      final raw = cfg[key];
      if (raw is! Map) return;
      final sub = fn(Map<String, dynamic>.from(raw));
      if (sub.isNotEmpty) out[key] = sub;
    }

    putHolder('sshTunnelConfig', (h) {
      final m = <String, dynamic>{};
      final ssh = _emitMap(_map(h['sshConfig']), _dSsh);
      if (ssh.isNotEmpty) m['sshConfig'] = ssh;
      final inj = _emitMap(_map(h['injectConfig']), _dInject);
      if (inj.isNotEmpty) m['injectConfig'] = inj;
      return m;
    });
    putHolder('sshDnsttTunnelConfig', (h) {
      final m = <String, dynamic>{};
      final ssh = _emitMap(_map(h['sshConfig']), _dSsh);
      if (ssh.isNotEmpty) m['sshConfig'] = ssh;
      final dnstt = _emitMap(_map(h['dnsttConfig']), _dDnstt);
      if (dnstt.isNotEmpty) m['dnsttConfig'] = dnstt;
      return m;
    });
    putHolder('vmessTunnelConfig', (h) => _emitV2Holder(h, 'WEBSOCKET'));
    putHolder('vlessTunnelConfig', (h) => _emitV2Holder(h, 'WEBSOCKET'));
    putHolder('trojanTunnelConfig', (h) => _emitV2Holder(h, 'TCP'));
    putHolder('shadowsocksTunnelConfig', (h) => _emitV2Holder(h, 'TCP'));
    putHolder('v2rayCustomConfigTunnelConfig', (h) {
      final s = _s(h['v2rayCustomConfig']);
      return s.isEmpty ? {} : {'v2rayCustomConfig': s};
    });

    final locked = _s(cfg['encryptedLockedConfig']);
    if (locked.isNotEmpty) out['encryptedLockedConfig'] = locked;
    return out;
  }

  static Map<String, dynamic> _emitV2Holder(Map<String, dynamic> h, String defaultTransport) {
    final m = <String, dynamic>{};
    final v2 = _emitMap(_map(h['v2rayConfig']), _dV2ray(defaultTransport));
    if (v2.isNotEmpty) m['v2rayConfig'] = v2;
    final inj = _emitMap(_map(h['injectConfig']), _dInject);
    if (inj.isNotEmpty) m['injectConfig'] = inj;
    return m;
  }

  static Map<String, dynamic> _emitMap(Map<String, dynamic> src, Map<String, Object> defaults) {
    final out = <String, dynamic>{};
    for (final entry in defaults.entries) {
      if (!src.containsKey(entry.key)) continue;
      final v = src[entry.key];
      if (v == null) continue;
      if (v != entry.value) out[entry.key] = v;
    }
    return out;
  }

  static Map<String, dynamic> _map(Object? v) => v is Map ? Map<String, dynamic>.from(v) : const {};
  static String _s(Object? v, [String fallback = '']) => v == null ? fallback : '$v';
  static int _i(Object? v, [int fallback = 0]) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse('$v') ?? fallback;
  }

  static bool _b(Object? v) => v == true || v == 'true' || v == 1;
}
