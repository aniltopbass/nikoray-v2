import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/vpn_config.dart';

class InstalledApp {
  const InstalledApp({required this.package, required this.label, this.system = false, this.icon});
  final String package;
  final String label;
  final bool system;
  final Uint8List? icon;
}

/// Bridge to the Android VPN service (NikoVpnPlugin.kt).
abstract final class VpnChannel {
  static const _method = MethodChannel('com.nikoray/vpn');
  static const _events = EventChannel('com.nikoray/vpn_events');

  /// Local HTTP proxy exposed by Xray while connected (used for URL tests,
  /// speed test and "through the tunnel" checks).
  static const localHttpPort = 10809;

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Stream<Map<String, dynamic>>? _eventStream;

  static Stream<Map<String, dynamic>> get events {
    _eventStream ??= _events
        .receiveBroadcastStream()
        .map<Map<String, dynamic>>((e) => e is Map
            ? Map<String, dynamic>.from(e)
            : <String, dynamic>{'event': 'error', 'message': e.toString()})
        .transform(StreamTransformer.fromHandlers(
          handleError: (e, st, sink) =>
              sink.add(<String, dynamic>{'event': 'error', 'message': e.toString()}),
        ));
    return _eventStream!;
  }

  static Future<void> connect(VpnConfig config, Map<String, dynamic> options) =>
      _method.invokeMethod('connect', {
        'config': jsonEncode({
          'name': config.name,
          'protocol': config.protocol,
          'host': config.host,
          'port': config.port,
          'settings': config.settings,
        }),
        'options': jsonEncode(options),
      });

  static Future<void> disconnect() => _method.invokeMethod('disconnect');

  static String _configJson(VpnConfig c) => jsonEncode({
        'name': c.name,
        'protocol': c.protocol,
        'host': c.host,
        'port': c.port,
        'settings': c.settings,
      });

  /// Real delay through the profile using a temporary Xray instance (no VPN needed).
  static Future<int> measureDelay(VpnConfig c, Map<String, dynamic> options, String url) async {
    if (!isSupported) return -1;
    final ms = await _method.invokeMethod<num>('measureDelay', {
      'config': _configJson(c),
      'options': jsonEncode(options),
      'url': url,
    });
    return ms?.toInt() ?? -1;
  }

  /// Settings the native side needs while the app is closed (tile, boot).
  static Future<void> setNativePrefs(Map<String, dynamic> prefs) async {
    if (isSupported) await _method.invokeMethod('setNativePrefs', prefs);
  }

  static Future<String> getStatus() async =>
      await _method.invokeMethod<String>('getStatus') ?? 'disconnected';

  static Future<String> hwid() async {
    if (!isSupported) return 'web-demo-0000000000000000';
    return await _method.invokeMethod<String>('getHwid') ?? '';
  }

  static Future<List<InstalledApp>> installedApps() async {
    if (!isSupported) return const [];
    final raw = await _method.invokeMethod<List<dynamic>>('getInstalledApps') ?? const [];
    final apps = raw.map((e) {
      final m = Map<String, dynamic>.from(e as Map);
      return InstalledApp(
        package: m['package'] as String,
        label: m['label'] as String? ?? m['package'] as String,
        system: m['system'] as bool? ?? false,
        icon: m['icon'] as Uint8List?,
      );
    }).toList()
      ..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
    return apps;
  }

  static Future<void> openVpnSettings() async {
    if (isSupported) await _method.invokeMethod('openVpnSettings');
  }

  static Future<void> openBatterySettings() async {
    if (isSupported) await _method.invokeMethod('openBatterySettings');
  }
}
