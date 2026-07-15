import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/vpn_config.dart';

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
  }) => NikoConnectionState(
    status: status ?? this.status,
    activeConfig: clearActive ? null : (activeConfig ?? this.activeConfig),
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
  Timer? _statsTimer;

  ConnectionNotifier() : super(const NikoConnectionState());

  Future<void> connect(VpnConfig config) async {
    state = state.copyWith(status: ConnectionStatus.connecting, activeConfig: config);
    _addLog('Connecting to ${config.host}:${config.port} [${config.protocol.toUpperCase()}]...');
    await Future.delayed(const Duration(seconds: 2));
    state = state.copyWith(status: ConnectionStatus.connected);
    _addLog('Connected! TUN interface up.');
    _startTimers();
  }

  Future<void> disconnect() async {
    state = state.copyWith(status: ConnectionStatus.disconnecting);
    _addLog('Disconnecting...');
    _stopTimers();
    await Future.delayed(const Duration(milliseconds: 500));
    state = state.copyWith(
      status: ConnectionStatus.disconnected,
      clearActive: true,
      uptime: Duration.zero,
      uploadSpeed: 0, downloadSpeed: 0, ping: 0,
      uploadHistory: [], downloadHistory: [],
    );
    _addLog('Disconnected.');
  }

  void clearLogs() {
    state = state.copyWith(logs: []);
  }

  void _startTimers() {
    _uptimeTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      state = state.copyWith(uptime: state.uptime + const Duration(seconds: 1));
    });
    _statsTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      final dl = 50.0 + (DateTime.now().millisecond % 200);
      final ul = 10.0 + (DateTime.now().millisecond % 50);
      final p = 20 + (DateTime.now().millisecond % 80);
      final dlH = [...state.downloadHistory, dl];
      final ulH = [...state.uploadHistory, ul];
      state = state.copyWith(
        downloadSpeed: dl, uploadSpeed: ul, ping: p,
        downloadHistory: dlH.length > 20 ? dlH.sublist(dlH.length - 20) : dlH,
        uploadHistory: ulH.length > 20 ? ulH.sublist(ulH.length - 20) : ulH,
      );
    });
  }

  void _stopTimers() {
    _uptimeTimer?.cancel();
    _statsTimer?.cancel();
  }

  void _addLog(String msg) {
    final ts = DateTime.now();
    final prefix = '${ts.hour.toString().padLeft(2,'0')}:${ts.minute.toString().padLeft(2,'0')}:${ts.second.toString().padLeft(2,'0')}';
    final entry = '[$prefix] $msg';
    final logs = [...state.logs, entry];
    state = state.copyWith(logs: logs.length > 500 ? logs.sublist(logs.length - 500) : logs);
  }

  @override
  void dispose() {
    _stopTimers();
    super.dispose();
  }
}

final connectionProvider = StateNotifierProvider<ConnectionNotifier, NikoConnectionState>(
  (ref) => ConnectionNotifier(),
);
