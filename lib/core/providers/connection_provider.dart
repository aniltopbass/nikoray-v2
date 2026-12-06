import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/vpn_config.dart';
import '../services/vpn_channel.dart';

class NikoConnectionState {
  final ConnectionStatus status;
  final VpnConfig? activeConfig;
  final Duration uptime;
  final double uploadSpeed;
  final double downloadSpeed;
  final int ping;
  final List<String> logs;
  final List<double> uploadHistory;
  final List<double> downloadHistory;

  const NikoConnectionState({
    this.status = ConnectionStatus.disconnected,
    this.activeConfig,
    this.uptime = Duration.zero,
    this.uploadSpeed = 0,
    this.downloadSpeed = 0,
    this.ping = 0,
    this.logs = const [],
    this.uploadHistory = const [],
    this.downloadHistory = const [],
  });

  NikoConnectionState copyWith({
    ConnectionStatus? status,
    VpnConfig? activeConfig,
    bool clearActive = false,
    Duration? uptime,
    double? uploadSpeed,
    double? downloadSpeed,
    int? ping,
    List<String>? logs,
    List<double>? uploadHistory,
    List<double>? downloadHistory,
  }) =>
      NikoConnectionState(
        status: status ?? this.status,
        activeConfig:
            clearActive ? null : (activeConfig ?? this.activeConfig),
        uptime: uptime ?? this.uptime,
        uploadSpeed: uploadSpeed ?? this.uploadSpeed,
        downloadSpeed: downloadSpeed ?? this.downloadSpeed,
        ping: ping ?? this.ping,
        logs: logs ?? this.logs,
        uploadHistory: uploadHistory ?? this.uploadHistory,
        downloadHistory: downloadHistory ?? this.downloadHistory,
      );
}

class ConnectionNotifier extends StateNotifier<NikoConnectionState> {
  Timer? _uptimeTimer;
  Timer? _connectTimeout;
  StreamSubscription<Map<String, dynamic>>? _eventSub;

  ConnectionNotifier() : super(const NikoConnectionState()) {
    _subscribeToNativeEvents();
  }

  // ── Platform channel events ───────────────────────────────────────────────

  void _subscribeToNativeEvents() {
    if (!_isAndroidOrIos) return;
    _eventSub = VpnChannel.events.listen(
      (event) {
        final evtType = event['event'] as String?;
        if (evtType == 'connected') {
          _onNativeConnected();
        } else if (evtType == 'disconnected') {
          _onNativeDisconnected();
        } else if (evtType == 'error') {
          final msg = event['message'] as String? ?? 'Bilinmeyen hata';
          _addLog('[HATA] $msg');
          state = state.copyWith(status: ConnectionStatus.error);
          _stopUptimeTimer();
        } else {
          // Stats update
          final dl = (event['downloadSpeed'] as num?)?.toDouble() ?? 0;
          final ul = (event['uploadSpeed'] as num?)?.toDouble() ?? 0;
          final p  = (event['ping'] as num?)?.toInt() ?? 0;
          _updateStats(dl, ul, p);
        }
      },
      onError: (e) {
        // cancelOnError: false — stream stays alive after error
        _addLog('[HATA] Platform: $e');
        state = state.copyWith(status: ConnectionStatus.error);
        _stopUptimeTimer();
      },
      cancelOnError: false,  // stream stays alive so next connect attempt works
    );
  }

  void _onNativeConnected() {
    _connectTimeout?.cancel();
    _connectTimeout = null;
    state = state.copyWith(status: ConnectionStatus.connected);
    _addLog('VPN bağlantısı kuruldu.');
    _startUptimeTimer();
  }

  void _onNativeDisconnected() {
    _stopUptimeTimer();
    state = state.copyWith(
      status: ConnectionStatus.disconnected,
      clearActive: true,
      uptime: Duration.zero,
      uploadSpeed: 0,
      downloadSpeed: 0,
      ping: 0,
      uploadHistory: [],
      downloadHistory: [],
    );
    _addLog('Bağlantı kesildi.');
  }

  void _updateStats(double dl, double ul, int p) {
    final dlH = [...state.downloadHistory, dl];
    final ulH = [...state.uploadHistory, ul];
    state = state.copyWith(
      downloadSpeed: dl,
      uploadSpeed: ul,
      ping: p,
      downloadHistory: dlH.length > 20 ? dlH.sublist(dlH.length - 20) : dlH,
      uploadHistory:   ulH.length > 20 ? ulH.sublist(ulH.length - 20) : ulH,
    );
  }

  // ── Public API ────────────────────────────────────────────────────────────

  Future<void> connect(VpnConfig config) async {
    state = state.copyWith(
        status: ConnectionStatus.connecting, activeConfig: config);
    final sni = config.settings['sni']?.toString() ?? '';
    final net = config.settings['network']?.toString() ?? 'tcp';
    final tls = config.settings['tls']?.toString() ?? '';
    _addLog('── Bağlanıyor ──────────────────────');
    _addLog('Sunucu : ${config.host}:${config.port}');
    _addLog('Protokol: ${config.protocol.toUpperCase()} | Ağ: $net | TLS: ${tls.isNotEmpty ? tls : 'yok'}');
    if (sni.isNotEmpty) _addLog('SNI    : $sni');
    _addLog('────────────────────────────────────');

    if (_isAndroidOrIos) {
      try {
        await VpnChannel.connect(config);
        // Start 20-second timeout — if connected event doesn't arrive, report error
        _connectTimeout?.cancel();
        _connectTimeout = Timer(const Duration(seconds: 20), () {
          if (state.status == ConnectionStatus.connecting) {
            _addLog('[HATA] Bağlantı zaman aşımına uğradı (20s)');
            state = state.copyWith(
                status: ConnectionStatus.error, clearActive: true);
          }
        });
      } catch (e) {
        _addLog('[HATA] VPN başlatılamadı: $e');
        state = state.copyWith(
            status: ConnectionStatus.error, clearActive: true);
      }
    } else {
      // Desktop/web: simulate
      await Future.delayed(const Duration(seconds: 1));
      _onNativeConnected();
    }
  }

  Future<void> disconnect() async {
    state = state.copyWith(status: ConnectionStatus.disconnecting);
    _addLog('Bağlantı kesiliyor...');

    if (_isAndroidOrIos) {
      try {
        await VpnChannel.disconnect();
        // Status update comes via event channel
      } catch (e) {
        _addLog('Kesme hatası: $e');
        _onNativeDisconnected();
      }
    } else {
      await Future.delayed(const Duration(milliseconds: 500));
      _onNativeDisconnected();
    }
  }

  void selectConfig(VpnConfig config) {
    if (state.status == ConnectionStatus.disconnected ||
        state.status == ConnectionStatus.error) {
      state = state.copyWith(activeConfig: config);
    }
  }

  void clearLogs() => state = state.copyWith(logs: []);

  // ── Timers ────────────────────────────────────────────────────────────────

  void _startUptimeTimer() {
    _uptimeTimer?.cancel();
    _uptimeTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      state =
          state.copyWith(uptime: state.uptime + const Duration(seconds: 1));
    });
  }

  void _stopUptimeTimer() {
    _uptimeTimer?.cancel();
    _uptimeTimer = null;
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  void _addLog(String msg) {
    final ts = DateTime.now();
    final prefix =
        '${ts.hour.toString().padLeft(2, '0')}:${ts.minute.toString().padLeft(2, '0')}:${ts.second.toString().padLeft(2, '0')}';
    final entry = '[$prefix] $msg';
    final logs = [...state.logs, entry];
    state = state.copyWith(
        logs: logs.length > 500 ? logs.sublist(logs.length - 500) : logs);
  }

  bool get _isAndroidOrIos =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  @override
  void dispose() {
    _connectTimeout?.cancel();
    _stopUptimeTimer();
    _eventSub?.cancel();
    super.dispose();
  }
}

final connectionProvider =
    StateNotifierProvider<ConnectionNotifier, NikoConnectionState>(
  (ref) => ConnectionNotifier(),
);
