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
        .map<Map<String, dynamic>>((e) => e is Map
            ? Map<String, dynamic>.from(e)
            : <String, dynamic>{'event': 'error', 'message': e.toString()})
        .transform(
          StreamTransformer.fromHandlers(
            handleError: (e, st, sink) {
              // Native errors arrive as PlatformExceptions — convert to a data
              // event instead of letting the error propagate, so the stream
              // (and the app's ability to react to later events) stays alive.
              sink.add(<String, dynamic>{'event': 'error', 'message': e.toString()});
            },
          ),
        );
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
