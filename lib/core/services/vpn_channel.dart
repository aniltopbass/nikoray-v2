import 'dart:async';
import 'dart:convert';
import 'package:flutter/services.dart';
import '../models/vpn_config.dart';

class VpnChannel {
  static const _method = MethodChannel('com.nikoray/vpn');
  static const _events = EventChannel('com.nikoray/vpn_events');

  static Stream<Map<String, dynamic>>? _eventStream;

  static Stream<Map<String, dynamic>> get events {
    _eventStream ??= _events
        .receiveBroadcastStream()
        .map((e) => Map<String, dynamic>.from(e as Map));
    return _eventStream!;
  }

  /// Send connect command with serialized VpnConfig to the native VPN service.
  static Future<void> connect(VpnConfig config) async {
    await _method.invokeMethod('connect', {
      'config': _serializeConfig(config),
    });
  }

  static Future<void> disconnect() async {
    await _method.invokeMethod('disconnect');
  }

  static Future<String> getStatus() async {
    return await _method.invokeMethod<String>('getStatus') ?? 'disconnected';
  }

  static Future<int> ping(String host) async {
    return await _method.invokeMethod<int>('ping', {'host': host}) ?? -1;
  }

  static String _serializeConfig(VpnConfig config) {
    return jsonEncode({
      'protocol': config.protocol,
      'host': config.host,
      'port': config.port,
      'settings': config.settings,
    });
  }
}
