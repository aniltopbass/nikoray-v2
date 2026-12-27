import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../models/vpn_config.dart';

/// "Özel JSON" profiles: a full Xray or sing-box configuration, or a single outbound.
/// The app supplies its own inbounds; everything else in the text is used as written.
abstract final class CustomJson {
  /// Xray outbounds have a `protocol`; sing-box ones have a `type`.
  static bool isXray(Object? j) => j is Map && _first(j)?.containsKey('protocol') == true;

  static Map? _first(Map j) {
    final list = j['outbounds'];
    if (list == null) return j;
    return list is List ? list.whereType<Map>().firstOrNull : null;
  }

  /// Error text for the editor, or null when [text] is usable.
  static String? validate(String text) {
    final Object? j;
    try {
      j = jsonDecode(text);
    } on FormatException {
      return 'Geçerli bir JSON değil';
    }
    if (j is! Map) return 'JSON bir nesne olmalı: { … }';
    final o = _first(j);
    if (o == null || !(o.containsKey('protocol') || o.containsKey('type'))) {
      return '“outbounds” listesi veya tek bir çıkış (protocol / type) gerekli';
    }
    return null;
  }

  /// Address of the first real server in the text, for the list and the latency test.
  static (String host, int port) endpoint(String text) {
    try {
      final j = jsonDecode(text);
      if (j is Map) {
        final all = [if (j['outbounds'] case final List l) ...l.whereType<Map>() else j];
        for (final o in all) {
          final s = o['settings'];
          final servers = s is Map ? (s['vnext'] ?? s['servers']) : null;
          final m = servers is List && servers.isNotEmpty && servers.first is Map
              ? servers.first as Map
              : (s is Map && s['address'] is String ? s : o);
          final host = m['address'] ?? m['server'];
          final port = m['port'] ?? m['server_port'];
          if (host is String && host.isNotEmpty && port is int) return (host, port);
        }
      }
    } on FormatException {
      // reported by validate()
    }
    return ('', 0);
  }

  static VpnConfig toProfile(String text, {String group = kLocalGroup, String name = ''}) {
    final (host, port) = endpoint(text);
    final remarks = (jsonDecode(text) as Map)['remarks'];
    final fallback = host.isEmpty ? 'Özel JSON' : '$host:$port';
    return VpnConfig(
      id: const Uuid().v4(),
      name: name.isNotEmpty ? name : (remarks is String && remarks.isNotEmpty ? remarks : fallback),
      host: host,
      port: port,
      protocol: 'custom',
      settings: {'json': text},
      group: group,
      createdAt: DateTime.now(),
    );
  }
}
