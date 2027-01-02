import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../models/vpn_config.dart';
import 'config_formats.dart';
import 'darktunnel.dart';

const _uuid = Uuid();

/// Result of parsing free text (clipboard, file, subscription body).
class ParseResult {
  ParseResult(this.configs, this.skipped);
  final List<VpnConfig> configs;

  /// Lines that looked like links but could not be parsed.
  final int skipped;
}

abstract final class ShareLink {
  static const schemes = [
    'vmess://', 'vless://', 'trojan://', 'ss://', 'socks://', 'socks5://',
    'wireguard://', 'wg://', 'hysteria2://', 'hy2://', 'tuic://', 'hysteria://',
    'ssh://', 'slowdns://', 'anytls://', 'trojan-go://', 'naive+https://', 'naive+quic://', 'mierus://',
    'darktunnel://',
  ];

  static const _udpCustomPort = 36712;

  /// SSH seller format `host:port@user:pass`; a port range (`1-65535`) means UDP Custom.
  static final _account = RegExp(r'^([A-Za-z0-9.\-]+):(\d{1,5}(?:-\d{1,5})?)@([^:@\s]+):(\S+)$');

  static bool looksLikeLink(String s) {
    final t = s.trim().toLowerCase();
    return schemes.any(t.startsWith) || _account.hasMatch(s.trim());
  }

  /// Parses many links separated by whitespace/newlines. Also accepts a
  /// base64-encoded block (the usual subscription body format).
  static ParseResult parseMany(String text, {String group = kLocalGroup}) {
    var body = text.trim();
    final structured = ConfigFormats.tryParse(body, group: group);
    if (structured != null) return ParseResult(structured, 0);
    final lines = body.split(RegExp(r'[\r\n]+')).map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
    if (lines.isNotEmpty && lines.every((l) => l.toLowerCase().startsWith(DarkTunnel.prefix))) {
      final dt = DarkTunnel.parseMany(body, group: group);
      return ParseResult(dt.configs, dt.skipped + dt.lockedCount + dt.unsupportedCount);
    }
    if (!body.contains('://')) {
      final decoded = tryDecodeB64(body);
      if (decoded != null && decoded.contains('://')) body = decoded;
    }
    final out = <VpnConfig>[];
    var skipped = 0;
    for (final raw in body.split(RegExp(r'[\r\n\s]+'))) {
      final line = raw.trim();
      if (line.isEmpty || !looksLikeLink(line)) continue;
      final c = parse(line, group: group);
      if (c == null) {
        skipped++;
      } else {
        out.add(c);
      }
    }
    return ParseResult(out, skipped);
  }

  static VpnConfig? parse(String link, {String group = kLocalGroup}) {
    try {
      final l = link.trim();
      final lower = l.toLowerCase();
      if (lower.startsWith('vmess://')) return _vmess(l, group);
      if (lower.startsWith('vless://')) return _uriBased(l, 'vless', group);
      if (lower.startsWith('trojan://')) return _uriBased(l, 'trojan', group);
      if (lower.startsWith('ss://')) return _ss(l, group);
      if (lower.startsWith('socks://') || lower.startsWith('socks5://')) return _socks(l, group);
      if (lower.startsWith('wireguard://') || lower.startsWith('wg://')) return _wireguard(l, group);
      if (lower.startsWith('hysteria2://') || lower.startsWith('hy2://')) return _hysteria2(l, group);
      if (lower.startsWith('tuic://')) return _tuic(l, group);
      if (lower.startsWith('hysteria://')) return _hysteria1(l, group);
      if (lower.startsWith('ssh://')) return _ssh(l, group);
      if (lower.startsWith('slowdns://')) return _slowdns(l, group);
      if (lower.startsWith('anytls://')) return _anytls(l, group);
      if (lower.startsWith('trojan-go://')) return _trojanGo(l, group);
      if (lower.startsWith('naive+')) return _naive(l, group);
      if (lower.startsWith('mierus://')) return _mieru(l, group);
      if (lower.startsWith('darktunnel://')) return DarkTunnel.parseOne(l, group: group);
      final m = _account.firstMatch(l);
      if (m != null) return _account2(m, group);
    } catch (_) {
      // fall through
    }
    return null;
  }

  // ── decoders ──────────────────────────────────────────────────────────────

  static String? tryDecodeB64(String input) {
    try {
      var s = input.replaceAll(RegExp(r'\s'), '').replaceAll('-', '+').replaceAll('_', '/');
      if (s.isEmpty) return null;
      final pad = s.length % 4;
      if (pad == 1) return null;
      if (pad > 0) s += '=' * (4 - pad);
      return utf8.decode(base64.decode(s), allowMalformed: false);
    } catch (_) {
      return null;
    }
  }

  static String _b64url(String s) => base64Url.encode(utf8.encode(s)).replaceAll('=', '');
  static String _b64(String s) => base64.encode(utf8.encode(s));

  static String _name(Uri u, String fallback) {
    final f = u.fragment;
    if (f.isEmpty) return fallback;
    try {
      return Uri.decodeComponent(f);
    } catch (_) {
      return f;
    }
  }

  static VpnConfig _make({
    required String protocol,
    required String name,
    required String host,
    required int port,
    required Map<String, dynamic> settings,
    required String group,
  }) {
    if (host.isEmpty || port <= 0 || port > 65535) {
      throw const FormatException('bad host/port');
    }
    return VpnConfig(
      id: _uuid.v4(),
      name: name.trim().isEmpty ? '$host:$port' : name.trim(),
      host: host,
      port: port,
      protocol: protocol,
      settings: settings,
      group: group,
      createdAt: DateTime.now(),
    );
  }

  static Map<String, dynamic> _stream(Map<String, String> q, {String defaultSecurity = 'none'}) {
    final network = (q['type'] ?? q['net'] ?? 'tcp').toLowerCase();
    final security = (q['security'] ?? defaultSecurity).toLowerCase();
    final insecure = q['allowInsecure'] ?? q['insecure'] ?? '0';
    return {
      'network': network == 'http' ? 'h2' : (network == 'splithttp' ? 'xhttp' : network),
      'headerType': q['headerType'] ?? 'none',
      'path': q['path'] ?? (network == 'grpc' ? '' : '/'),
      'reqHost': q['host'] ?? '',
      'serviceName': q['serviceName'] ?? '',
      'mode': q['mode'] ?? '',
      'seed': q['seed'] ?? '',
      'tls': security == 'xtls' ? 'tls' : security,
      'sni': q['sni'] ?? q['peer'] ?? '',
      'alpn': q['alpn'] ?? '',
      'fp': q['fp'] ?? '',
      'allowInsecure': insecure == '1' || insecure == 'true',
      'publicKey': q['pbk'] ?? '',
      'shortId': q['sid'] ?? '',
      'spiderX': q['spx'] ?? '',
    };
  }

  // ── protocols ─────────────────────────────────────────────────────────────

  static VpnConfig _vmess(String link, String group) {
    final payload = link.substring('vmess://'.length).split('#').first;
    final decoded = tryDecodeB64(payload);
    if (decoded == null) throw const FormatException('vmess b64');
    final m = Map<String, dynamic>.from(jsonDecode(decoded) as Map);
    String s(String k, [String d = '']) => (m[k] ?? d).toString();
    final net = s('net', 'tcp');
    final q = <String, String>{
      'type': net,
      'headerType': s('type', 'none'),
      'path': net == 'grpc' ? '' : s('path', '/'),
      'serviceName': net == 'grpc' ? s('path') : '',
      'mode': net == 'grpc' && s('type') == 'multi' ? 'multi' : '',
      'host': s('host'),
      'security': s('tls').isEmpty ? 'none' : s('tls'),
      'sni': s('sni'),
      'alpn': s('alpn'),
      'fp': s('fp'),
      'allowInsecure': s('allowInsecure', '0'),
    };
    if (net == 'grpc') q['headerType'] = 'none';
    final settings = {
      'uuid': s('id'),
      'aid': int.tryParse(s('aid', '0')) ?? 0,
      'cipher': s('scy', 'auto').isEmpty ? 'auto' : s('scy', 'auto'),
      ..._stream(q),
    };
    return _make(
      protocol: 'vmess',
      name: s('ps'),
      host: s('add'),
      port: int.tryParse(s('port')) ?? 0,
      settings: settings,
      group: group,
    );
  }

  static VpnConfig _uriBased(String link, String protocol, String group) {
    final u = Uri.parse(link);
    final q = u.queryParameters;
    final cred = Uri.decodeComponent(u.userInfo);
    final settings = <String, dynamic>{
      ..._stream(q, defaultSecurity: protocol == 'trojan' ? 'tls' : 'none'),
      if (protocol == 'vless') ...{'uuid': cred, 'flow': q['flow'] ?? ''},
      if (protocol == 'trojan') 'password': cred,
    };
    return _make(
      protocol: protocol,
      name: _name(u, ''),
      host: u.host,
      port: u.hasPort ? u.port : 443,
      settings: settings,
      group: group,
    );
  }

  static VpnConfig _ss(String link, String group) {
    var rest = link.substring('ss://'.length);
    var name = '';
    final hash = rest.indexOf('#');
    if (hash >= 0) {
      name = Uri.decodeComponent(rest.substring(hash + 1));
      rest = rest.substring(0, hash);
    }
    final question = rest.indexOf('?');
    final plugin = question < 0 ? '' : Uri.splitQueryString(rest.substring(question + 1))['plugin'] ?? '';
    rest = rest.split('?').first.replaceAll(RegExp(r'/$'), '');
    String method, password, host;
    int port;
    if (rest.contains('@')) {
      final at = rest.lastIndexOf('@');
      final user = rest.substring(0, at);
      final server = rest.substring(at + 1);
      final decoded = user.contains(':') ? Uri.decodeComponent(user) : tryDecodeB64(user);
      if (decoded == null || !decoded.contains(':')) throw const FormatException('ss user');
      final i = decoded.indexOf(':');
      method = decoded.substring(0, i);
      password = decoded.substring(i + 1);
      final hp = Uri.parse('ss://x@$server');
      host = hp.host;
      port = hp.port;
    } else {
      final decoded = tryDecodeB64(rest);
      if (decoded == null) throw const FormatException('ss legacy');
      final at = decoded.lastIndexOf('@');
      final mp = decoded.substring(0, at);
      final hp = Uri.parse('ss://x@${decoded.substring(at + 1)}');
      final i = mp.indexOf(':');
      method = mp.substring(0, i);
      password = mp.substring(i + 1);
      host = hp.host;
      port = hp.port;
    }
    // SIP002 plugin: "shadow-tls;host=…;password=…;version=3"
    if (plugin.startsWith('shadow-tls')) {
      final o = {
        // Values may hold backslash-escaped separators (SIP003).
        for (final m in RegExp(r';([^=;]+)=((?:[^;\\]|\\.)*)').allMatches(plugin))
          m[1]!: m[2]!.replaceAllMapped(RegExp(r'\\(.)'), (e) => e[1]!),
      };
      return _make(
        protocol: 'shadowtls',
        name: name,
        host: host,
        port: port,
        settings: {
          'method': method.toLowerCase(),
          'password': password,
          'sni': o['host'] ?? '',
          'tlsPassword': o['password'] ?? '',
          'tlsVersion': o['version'] ?? '3',
        },
        group: group,
      );
    }
    return _make(
      protocol: 'shadowsocks',
      name: name,
      host: host,
      port: port,
      settings: {'method': method.toLowerCase(), 'password': password},
      group: group,
    );
  }

  static VpnConfig _socks(String link, String group) {
    final u = Uri.parse(link.replaceFirst(RegExp(r'^socks5://', caseSensitive: false), 'socks://'));
    var user = '';
    var pass = '';
    if (u.userInfo.isNotEmpty) {
      final info = u.userInfo.contains(':')
          ? Uri.decodeComponent(u.userInfo)
          : (tryDecodeB64(Uri.decodeComponent(u.userInfo)) ?? '');
      final i = info.indexOf(':');
      if (i >= 0) {
        user = info.substring(0, i);
        pass = info.substring(i + 1);
      } else {
        user = info;
      }
    }
    return _make(
      protocol: 'socks',
      name: _name(u, ''),
      host: u.host,
      port: u.hasPort ? u.port : 1080,
      settings: {'user': user, 'password': pass},
      group: group,
    );
  }

  static VpnConfig _wireguard(String link, String group) {
    final u = Uri.parse(link.replaceFirst(RegExp(r'^wg://', caseSensitive: false), 'wireguard://'));
    final q = u.queryParameters;
    return _make(
      protocol: 'wireguard',
      name: _name(u, ''),
      host: u.host,
      port: u.hasPort ? u.port : 51820,
      settings: {
        'secretKey': Uri.decodeComponent(u.userInfo),
        'publicKey': q['publickey'] ?? q['publicKey'] ?? '',
        'preSharedKey': q['presharedkey'] ?? q['preSharedKey'] ?? '',
        'address': q['address'] ?? q['ip'] ?? '172.16.0.2/32',
        'reserved': q['reserved'] ?? '',
        'mtu': int.tryParse(q['mtu'] ?? '') ?? 1420,
      },
      group: group,
    );
  }

  static VpnConfig _hysteria2(String link, String group) {
    final u = Uri.parse(link.replaceFirst(RegExp(r'^hy2://', caseSensitive: false), 'hysteria2://'));
    final q = u.queryParameters;
    return _make(
      protocol: 'hysteria2',
      name: _name(u, ''),
      host: u.host,
      port: u.hasPort ? u.port : 443,
      settings: {
        'password': Uri.decodeComponent(u.userInfo),
        'sni': q['sni'] ?? '',
        'obfs': q['obfs'] ?? '',
        'obfsPassword': q['obfs-password'] ?? '',
        'allowInsecure': (q['insecure'] ?? '0') == '1',
        'ports': q['mport'] ?? '',
        'upMbps': int.tryParse(q['upmbps'] ?? '') ?? 0,
        'downMbps': int.tryParse(q['downmbps'] ?? '') ?? 0,
      },
      group: group,
    );
  }

  static VpnConfig _tuic(String link, String group) {
    final u = Uri.parse(link);
    final q = u.queryParameters;
    final info = Uri.decodeComponent(u.userInfo);
    final i = info.indexOf(':');
    return _make(
      protocol: 'tuic',
      name: _name(u, ''),
      host: u.host,
      port: u.hasPort ? u.port : 443,
      settings: {
        'uuid': i >= 0 ? info.substring(0, i) : info,
        'password': i >= 0 ? info.substring(i + 1) : '',
        'sni': q['sni'] ?? '',
        'alpn': q['alpn'] ?? '',
        'congestion': q['congestion_control'] ?? 'bbr',
        'allowInsecure': (q['allow_insecure'] ?? q['insecure'] ?? '0') == '1',
      },
      group: group,
    );
  }

  /// Hysteria v1. UDP Custom servers use the same link, on their usual port.
  static VpnConfig _hysteria1(String link, String group) {
    final u = Uri.parse(link);
    final q = u.queryParameters;
    final port = u.hasPort ? u.port : _udpCustomPort;
    return _make(
      protocol: port == _udpCustomPort ? 'udp-custom' : 'hysteria',
      name: _name(u, ''),
      host: u.host,
      port: port,
      settings: {
        'authStr': q['auth'] ?? q['auth_str'] ?? Uri.decodeComponent(u.userInfo),
        'sni': q['peer'] ?? q['sni'] ?? '',
        'allowInsecure': (q['insecure'] ?? (port == _udpCustomPort ? '1' : '0')) == '1',
        'upMbps': int.tryParse(q['upmbps'] ?? '') ?? 50,
        'downMbps': int.tryParse(q['downmbps'] ?? '') ?? 100,
        'obfs': q['obfsParam'] ?? q['obfs'] ?? '',
        'alpn': q['alpn'] ?? '',
      },
      group: group,
    );
  }

  static bool _on(String? v) => v == '1' || v == 'true';

  static VpnConfig _anytls(String link, String group) {
    final u = Uri.parse(link);
    final q = u.queryParameters;
    return _make(
      protocol: 'anytls',
      name: _name(u, ''),
      host: u.host,
      port: u.hasPort ? u.port : 443,
      settings: {
        'password': Uri.decodeComponent(u.userInfo),
        'sni': q['sni'] ?? '',
        'alpn': q['alpn'] ?? '',
        'fp': q['fp'] ?? '',
        'allowInsecure': _on(q['insecure'] ?? q['allowInsecure']),
      },
      group: group,
    );
  }

  /// trojan-go://password@host:port?sni=&type=ws&host=&path=&encryption=ss;method;password#name
  static VpnConfig _trojanGo(String link, String group) {
    final u = Uri.parse(link);
    final q = u.queryParameters;
    final enc = (q['encryption'] ?? '').split(';');
    final ss = enc.length >= 3 && enc.first == 'ss';
    return _make(
      protocol: 'trojan-go',
      name: _name(u, ''),
      host: u.host,
      port: u.hasPort ? u.port : 443,
      settings: {
        'password': Uri.decodeComponent(u.userInfo),
        'sni': q['sni'] ?? '',
        'fp': q['fp'] ?? '',
        'allowInsecure': _on(q['allowInsecure'] ?? q['insecure']),
        'network': q['type'] == 'ws' ? 'ws' : 'tcp',
        'path': q['path'] ?? '',
        'reqHost': q['host'] ?? '',
        'ssMethod': ss ? enc[1].toLowerCase() : '',
        'ssPassword': ss ? enc.sublist(2).join(';') : '',
      },
      group: group,
    );
  }

  /// naive+https://user:pass@host:port#name · naive+quic://…
  static VpnConfig _naive(String link, String group) {
    final u = Uri.parse(link);
    final (user, pass) = _userPass(u);
    return _make(
      protocol: 'naive',
      name: _name(u, ''),
      host: u.host,
      port: u.hasPort ? u.port : 443,
      settings: {'user': user, 'password': pass, 'naiveProto': u.scheme == 'naive+quic' ? 'quic' : 'https'},
      group: group,
    );
  }

  /// mierus://user:pass@host?port=2999&protocol=TCP&multiplexing=…; port and protocol come in
  /// pairs and may repeat. The first pair is used; a range is kept in `ports`.
  static VpnConfig _mieru(String link, String group) {
    final u = Uri.parse(link);
    final q = u.queryParameters;
    final all = u.queryParametersAll;
    final (user, pass) = _userPass(u);
    final spec = all['port']?.first ?? '${u.port}';
    return _make(
      protocol: 'mieru',
      name: _name(u, q['profile'] ?? ''),
      host: u.host,
      port: int.tryParse(spec.split('-').first) ?? 0,
      settings: {
        'user': user,
        'password': pass,
        'ports': spec.contains('-') ? spec : '',
        'mieruTransport': (all['protocol']?.first ?? 'TCP').toUpperCase(),
        'multiplexing': q['multiplexing'] ?? 'MULTIPLEXING_LOW',
      },
      group: group,
    );
  }

  static (String, String) _userPass(Uri u) {
    final info = Uri.decodeComponent(u.userInfo);
    final i = info.indexOf(':');
    return i < 0 ? (info, '') : (info.substring(0, i), info.substring(i + 1));
  }

  /// NikoRay SSH link: ssh://user:pass@host:port?mode=&payload=&proxy=h:p&sni=&insecure=&after=&udpgw=&ua=&resp=&strict=#name
  static VpnConfig _ssh(String link, String group) {
    final u = Uri.parse(link);
    final q = u.queryParameters;
    final (user, pass) = _userPass(u);
    final proxy = (q['proxy'] ?? '').split(':');
    final mode = q['mode'] ?? (q['payload'] != null ? 'payload' : 'direct');
    return _make(
      protocol: 'ssh',
      name: _name(u, ''),
      host: u.host,
      port: u.hasPort ? u.port : 22,
      settings: {
        'user': user,
        'password': pass,
        'sshMode': mode,
        'payload': q['payload'] ?? '',
        'proxyHost': proxy.first,
        'proxyPort': proxy.length > 1 ? int.tryParse(proxy[1]) ?? 8080 : 8080,
        'ssl': mode == 'ssl' || mode == 'ssl-payload',
        'sni': q['sni'] ?? '',
        'allowInsecure': (q['insecure'] ?? '1') == '1',
        'sslAfterPayload': (q['after'] ?? '0') == '1',
        'udpgw': q['udpgw'] ?? '127.0.0.1:7300',
        'userAgent': q['ua'] ?? '',
        'responseRules': q['resp'] ?? '',
        'strictResponse': q['strict'] == '1',
      },
      group: group,
    );
  }

  /// slowdns://user:pass@host:port?ns=&pubkey=&dns=8.8.8.8:53&transport=udp&udpgw=#name
  static VpnConfig _slowdns(String link, String group) {
    final u = Uri.parse(link);
    final q = u.queryParameters;
    final (user, pass) = _userPass(u);
    return _make(
      protocol: 'slowdns',
      name: _name(u, ''),
      host: u.host,
      port: u.hasPort ? u.port : 22,
      settings: {
        'user': user,
        'password': pass,
        'nsDomain': q['ns'] ?? '',
        'pubKey': q['pubkey'] ?? '',
        'dnsResolver': q['dns'] ?? '8.8.8.8:53',
        'dnsTransport': q['transport'] ?? 'udp',
        'udpgw': q['udpgw'] ?? '127.0.0.1:7300',
      },
      group: group,
    );
  }

  /// host:port@user:pass (SSH) · host:1-65535@user:pass (UDP Custom)
  static VpnConfig _account2(RegExpMatch m, String group) {
    final host = m.group(1)!;
    final portSpec = m.group(2)!;
    final user = m.group(3)!;
    final pass = m.group(4)!;
    if (portSpec.contains('-')) {
      final parts = portSpec.split('-').map(int.parse).toList();
      final port = (parts[0] <= 36712 && 36712 <= parts[1]) ? 36712 : parts[0];
      return _make(
        protocol: 'udp-custom',
        name: '$host (UDP)',
        host: host,
        port: port,
        settings: {'authStr': '$user:$pass', 'allowInsecure': true, 'upMbps': 50, 'downMbps': 100},
        group: group,
      );
    }
    return _make(
      protocol: 'ssh',
      name: '$host (SSH)',
      host: host,
      port: int.parse(portSpec),
      settings: {'user': user, 'password': pass, 'sshMode': 'direct', 'udpgw': '127.0.0.1:7300'},
      group: group,
    );
  }

  // ── encoder ───────────────────────────────────────────────────────────────

  /// Returns a standard share link, or null when the protocol has no format.
  static String? toLink(VpnConfig c) {
    final s = c.settings;
    String v(String k, [String d = '']) => (s[k] ?? d).toString();
    final name = Uri.encodeComponent(c.name);
    final hostPart = c.host.contains(':') ? '[${c.host}]' : c.host;

    Map<String, String> streamQuery() {
      final q = <String, String>{
        'type': c.network,
        'security': c.security,
      };
      void put(String k, String val) {
        if (val.isNotEmpty) q[k] = val;
      }
      final hdr = v('headerType', 'none');
      if (hdr != 'none') put('headerType', hdr);
      if (c.network == 'grpc') {
        put('serviceName', v('serviceName'));
        put('mode', v('mode'));
      } else {
        put('path', v('path', v('wsPath')));
        put('host', v('reqHost', v('wsHost')));
        if (c.network == 'xhttp') put('mode', v('mode'));
      }
      if (c.security != 'none') {
        put('sni', v('sni'));
        put('fp', v('fp'));
        put('alpn', v('alpn'));
        if (s['allowInsecure'] == true) q['allowInsecure'] = '1';
      }
      if (c.security == 'reality') {
        put('pbk', v('publicKey'));
        put('sid', v('shortId'));
        put('spx', v('spiderX'));
      }
      return q;
    }

    String query(Map<String, String> q) =>
        q.entries.map((e) => '${e.key}=${Uri.encodeQueryComponent(e.value)}').join('&');

    switch (c.protocol) {
      case 'vmess':
        final net = c.network;
        final j = {
          'v': '2',
          'ps': c.name,
          'add': c.host,
          'port': '${c.port}',
          'id': v('uuid'),
          'aid': v('aid', '0'),
          'scy': v('cipher', 'auto'),
          'net': net,
          'type': net == 'grpc' ? (v('mode') == 'multi' ? 'multi' : 'gun') : v('headerType', 'none'),
          'host': v('reqHost', v('wsHost')),
          'path': net == 'grpc' ? v('serviceName') : v('path', v('wsPath', '/')),
          'tls': c.security == 'none' ? '' : c.security,
          'sni': v('sni'),
          'alpn': v('alpn'),
          'fp': v('fp'),
        };
        return 'vmess://${_b64(jsonEncode(j))}';
      case 'vless':
        final q = streamQuery()..['encryption'] = 'none';
        if (v('flow').isNotEmpty) q['flow'] = v('flow');
        return 'vless://${v('uuid')}@$hostPart:${c.port}?${query(q)}#$name';
      case 'trojan':
        return 'trojan://${Uri.encodeComponent(v('password'))}@$hostPart:${c.port}?${query(streamQuery())}#$name';
      case 'shadowsocks':
        return 'ss://${_b64url('${v('method')}:${v('password')}')}@$hostPart:${c.port}#$name';
      case 'socks':
        final auth = v('user').isEmpty ? '' : '${_b64url('${v('user')}:${v('password')}')}@';
        return 'socks://$auth$hostPart:${c.port}#$name';
      case 'wireguard':
        final q = <String, String>{
          'publickey': v('publicKey'),
          'address': v('address'),
          if (v('reserved').isNotEmpty) 'reserved': v('reserved'),
          if (v('preSharedKey').isNotEmpty) 'presharedkey': v('preSharedKey'),
          'mtu': v('mtu', '1420'),
        };
        return 'wireguard://${Uri.encodeComponent(v('secretKey'))}@$hostPart:${c.port}?${query(q)}#$name';
      case 'hysteria2':
        final q = <String, String>{
          if (v('sni').isNotEmpty) 'sni': v('sni'),
          if (v('obfs').isNotEmpty) 'obfs': v('obfs'),
          if (v('obfsPassword').isNotEmpty) 'obfs-password': v('obfsPassword'),
          if (s['allowInsecure'] == true) 'insecure': '1',
        };
        return 'hysteria2://${Uri.encodeComponent(v('password'))}@$hostPart:${c.port}?${query(q)}#$name';
      case 'tuic':
        final q = <String, String>{
          if (v('sni').isNotEmpty) 'sni': v('sni'),
          if (v('alpn').isNotEmpty) 'alpn': v('alpn'),
          'congestion_control': v('congestion', 'bbr'),
          if (s['allowInsecure'] == true) 'allow_insecure': '1',
        };
        final cred = '${Uri.encodeComponent(v('uuid'))}:${Uri.encodeComponent(v('password'))}';
        return 'tuic://$cred@$hostPart:${c.port}?${query(q)}#$name';
      case 'udp-custom':
      case 'hysteria':
        final q = <String, String>{
          'auth': v('authStr'),
          if (v('sni').isNotEmpty) 'peer': v('sni'),
          'insecure': s['allowInsecure'] == false ? '0' : '1',
          'upmbps': v('upMbps', '50'),
          'downmbps': v('downMbps', '100'),
          if (v('obfs').isNotEmpty) 'obfsParam': v('obfs'),
          if (v('alpn').isNotEmpty) 'alpn': v('alpn'),
        };
        return 'hysteria://$hostPart:${c.port}?${query(q)}#$name';
      case 'anytls':
        final q = <String, String>{
          if (v('sni').isNotEmpty) 'sni': v('sni'),
          if (v('alpn').isNotEmpty) 'alpn': v('alpn'),
          if (v('fp').isNotEmpty) 'fp': v('fp'),
          if (s['allowInsecure'] == true) 'insecure': '1',
        };
        return 'anytls://${Uri.encodeComponent(v('password'))}@$hostPart:${c.port}?${query(q)}#$name';
      case 'shadowtls':
        String esc(String x) => x.replaceAllMapped(RegExp(r'[\\;=]'), (m) => '\\${m[0]}');
        final plugin = 'shadow-tls;host=${esc(v('sni'))};password=${esc(v('tlsPassword'))};version=${v('tlsVersion', '3')}';
        return 'ss://${_b64url('${v('method')}:${v('password')}')}@$hostPart:${c.port}?${query({'plugin': plugin})}#$name';
      case 'trojan-go':
        final ws = v('network') == 'ws';
        final q = <String, String>{
          if (v('sni').isNotEmpty) 'sni': v('sni'),
          'type': ws ? 'ws' : 'original',
          if (ws && v('reqHost').isNotEmpty) 'host': v('reqHost'),
          if (ws) 'path': v('path').isEmpty ? '/' : v('path'),
          if (v('ssMethod').isNotEmpty) 'encryption': 'ss;${v('ssMethod')};${v('ssPassword')}',
          if (v('fp').isNotEmpty) 'fp': v('fp'),
          if (s['allowInsecure'] == true) 'allowInsecure': '1',
        };
        return 'trojan-go://${Uri.encodeComponent(v('password'))}@$hostPart:${c.port}?${query(q)}#$name';
      case 'naive':
        final cred = '${Uri.encodeComponent(v('user'))}:${Uri.encodeComponent(v('password'))}';
        return 'naive+${v('naiveProto', 'https')}://$cred@$hostPart:${c.port}#$name';
      case 'mieru':
        final q = <String, String>{
          'port': v('ports').isEmpty ? '${c.port}' : v('ports'),
          'protocol': v('mieruTransport', 'TCP'),
          'multiplexing': v('multiplexing', 'MULTIPLEXING_LOW'),
          'profile': 'default',
        };
        final cred = '${Uri.encodeComponent(v('user'))}:${Uri.encodeComponent(v('password'))}';
        return 'mierus://$cred@$hostPart?${query(q)}#$name';
      case 'ssh':
        final mode = v('sshMode', 'direct');
        final q = <String, String>{
          'mode': mode,
          if (v('payload').isNotEmpty) 'payload': v('payload'),
          if (v('proxyHost').isNotEmpty) 'proxy': '${v('proxyHost')}:${v('proxyPort', '8080')}',
          if (v('sni').isNotEmpty) 'sni': v('sni'),
          if (s['allowInsecure'] == false) 'insecure': '0',
          if (s['sslAfterPayload'] == true) 'after': '1',
          if (v('udpgw').isNotEmpty) 'udpgw': v('udpgw'),
          if (v('userAgent').isNotEmpty) 'ua': v('userAgent'),
          if (v('responseRules').isNotEmpty) 'resp': v('responseRules'),
          if (s['strictResponse'] == true) 'strict': '1',
        };
        final cred = '${Uri.encodeComponent(v('user'))}:${Uri.encodeComponent(v('password'))}';
        return 'ssh://$cred@$hostPart:${c.port}?${query(q)}#$name';
      case 'slowdns':
        final q = <String, String>{
          'ns': v('nsDomain'),
          'pubkey': v('pubKey'),
          'dns': v('dnsResolver', '8.8.8.8:53'),
          'transport': v('dnsTransport', 'udp'),
          if (v('udpgw').isNotEmpty) 'udpgw': v('udpgw'),
        };
        final cred = '${Uri.encodeComponent(v('user'))}:${Uri.encodeComponent(v('password'))}';
        return 'slowdns://$cred@$hostPart:${c.port}?${query(q)}#$name';
    }
    return null;
  }
}

/// `subscription-userinfo` header sent by 3x-ui / Marzban / most panels.
class SubUsage {
  const SubUsage({this.upload = 0, this.download = 0, this.total = 0, this.expire});
  final int upload;
  final int download;
  final int total;
  final DateTime? expire;

  int get used => upload + download;
  double? get ratio => total > 0 ? (used / total).clamp(0, 1).toDouble() : null;

  static SubUsage? parse(String? header) {
    if (header == null || header.trim().isEmpty) return null;
    final m = <String, int>{};
    for (final part in header.split(';')) {
      final kv = part.split('=');
      if (kv.length == 2) m[kv[0].trim()] = int.tryParse(kv[1].trim()) ?? 0;
    }
    final exp = m['expire'] ?? 0;
    return SubUsage(
      upload: m['upload'] ?? 0,
      download: m['download'] ?? 0,
      total: m['total'] ?? 0,
      expire: exp > 0 ? DateTime.fromMillisecondsSinceEpoch(exp * 1000) : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'upload': upload,
        'download': download,
        'total': total,
        'expire': expire?.millisecondsSinceEpoch,
      };

  factory SubUsage.fromJson(Map<String, dynamic> j) => SubUsage(
        upload: (j['upload'] as num?)?.toInt() ?? 0,
        download: (j['download'] as num?)?.toInt() ?? 0,
        total: (j['total'] as num?)?.toInt() ?? 0,
        expire: j['expire'] == null ? null : DateTime.fromMillisecondsSinceEpoch((j['expire'] as num).toInt()),
      );
}
