import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../demo.dart';
import '../models/app_settings.dart';
import '../models/vpn_config.dart';
import '../services/locked_profiles.dart';
import '../services/net_tools.dart';
import '../services/vpn_channel.dart';
import 'config_list_provider.dart';
import 'latency_provider.dart';
import 'settings_provider.dart';
import 'usage_provider.dart';

enum LogLevel { info, ok, warn, error }

/// Profiles that can be reached through another (front) profile: every Xray protocol,
/// plus SSH, which the SSH engine dials through the front profile.
bool canChain(VpnConfig c) => c.info.engine == 'xray' || c.protocol == 'ssh';

/// Profiles that can share traffic in one load-balanced connection (Xray balancer).
bool canBalance(VpnConfig c) => c.info.engine == 'xray' && c.info.ready;

/// Load-balance strategies (Xray balancer types) with their Turkish labels.
const kBalanceStrategies = {
  'leastPing': 'En düşük gecikme',
  'roundRobin': 'Sırayla',
  'random': 'Rastgele',
};

/// The other profiles [cfg] shares its traffic with (its `balanceWith` setting).
List<VpnConfig> balanceMembers(VpnConfig cfg, List<VpnConfig> all) {
  if (!canBalance(cfg)) return const [];
  final raw = cfg.settings['balanceWith'];
  final ids = raw is List
      ? raw.map((e) => e.toString()).toSet()
      : raw.toString().split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toSet();
  return all.where((f) => ids.contains(f.id) && f.id != cfg.id && canBalance(f)).toList();
}

/// Options sent to the engine for [cfg]: user settings plus the chain (front) profile
/// or the load-balanced group.
Map<String, dynamic> nativeOptionsFor(AppSettings s, List<VpnConfig> all, VpnConfig cfg) {
  final o = s.toNativeOptions();
  final via = (cfg.settings['chainVia'] ?? '').toString();
  if (via.isNotEmpty && canChain(cfg)) {
    for (final f in all) {
      if (f.id == via && f.id != cfg.id && f.info.engine == 'xray') {
        o['chain'] = {'protocol': f.protocol, 'host': f.host, 'port': f.port, 'settings': f.settings};
      }
    }
  }
  final members = o['chain'] == null ? balanceMembers(cfg, all) : const <VpnConfig>[];
  if (members.isNotEmpty) {
    final strategy = (cfg.settings['balanceStrategy'] ?? '').toString();
    o['balance'] = {
      'strategy': kBalanceStrategies.containsKey(strategy) ? strategy : 'leastPing',
      'probeUrl': s.testUrl,
      'members': [
        for (final f in members) {'protocol': f.protocol, 'host': f.host, 'port': f.port, 'settings': f.settings},
      ],
    };
  }
  return o;
}

class LogEntry {
  const LogEntry(this.time, this.level, this.message);
  final DateTime time;
  final LogLevel level;
  final String message;
}

class NikoConnectionState {
  const NikoConnectionState({
    this.status = ConnectionStatus.disconnected,
    this.activeConfig,
    this.uptime = Duration.zero,
    this.downSpeed = 0,
    this.upSpeed = 0,
    this.downTotal = 0,
    this.upTotal = 0,
    this.latency,
    this.logs = const [],
    this.downHistory = const [],
    this.upHistory = const [],
    this.lastError,
  });

  final ConnectionStatus status;
  final VpnConfig? activeConfig;
  final Duration uptime;

  /// Bytes per second.
  final double downSpeed;
  final double upSpeed;

  /// Bytes since connect.
  final double downTotal;
  final double upTotal;

  /// URL-test latency through the tunnel (ms); -1 failed, null unknown.
  final int? latency;
  final List<LogEntry> logs;
  final List<double> downHistory;
  final List<double> upHistory;
  final String? lastError;

  bool get isConnected => status == ConnectionStatus.connected;
  bool get isBusy => status == ConnectionStatus.connecting || status == ConnectionStatus.disconnecting;

  NikoConnectionState copyWith({
    ConnectionStatus? status,
    VpnConfig? activeConfig,
    bool clearActive = false,
    Duration? uptime,
    double? downSpeed,
    double? upSpeed,
    double? downTotal,
    double? upTotal,
    int? latency,
    bool clearLatency = false,
    List<LogEntry>? logs,
    List<double>? downHistory,
    List<double>? upHistory,
    String? lastError,
    bool clearError = false,
  }) =>
      NikoConnectionState(
        status: status ?? this.status,
        activeConfig: clearActive ? null : (activeConfig ?? this.activeConfig),
        uptime: uptime ?? this.uptime,
        downSpeed: downSpeed ?? this.downSpeed,
        upSpeed: upSpeed ?? this.upSpeed,
        downTotal: downTotal ?? this.downTotal,
        upTotal: upTotal ?? this.upTotal,
        latency: clearLatency ? null : (latency ?? this.latency),
        logs: logs ?? this.logs,
        downHistory: downHistory ?? this.downHistory,
        upHistory: upHistory ?? this.upHistory,
        lastError: clearError ? null : (lastError ?? this.lastError),
      );
}

class ConnectionNotifier extends StateNotifier<NikoConnectionState> {
  ConnectionNotifier(this._ref) : super(const NikoConnectionState()) {
    if (VpnChannel.isSupported) {
      _eventSub = VpnChannel.events.listen(_onEvent, cancelOnError: false);
      VpnChannel.getStatus().then((s) {
        if (s == 'connected' && mounted) {
          // The tunnel ran while the app was closed: its first byte count was partly
          // counted already, so it only sets the baseline for the usage total.
          _usageBaseline = true;
          _onConnected();
        }
      }).catchError((_) {});
    }
  }

  final Ref _ref;
  StreamSubscription<Map<String, dynamic>>? _eventSub;
  Timer? _uptimeTimer;
  Timer? _latencyTimer;
  Timer? _connectTimeout;
  Timer? _simTimer;
  bool _wantConnected = false;
  bool _usageBaseline = false;
  int _retries = 0;
  static const _historyLength = 40;

  // ── public API ────────────────────────────────────────────────────────────

  Future<void> toggle(VpnConfig? config) async {
    switch (state.status) {
      case ConnectionStatus.connected:
      case ConnectionStatus.connecting:
        await disconnect();
      case ConnectionStatus.disconnecting:
        return;
      case ConnectionStatus.disconnected:
      case ConnectionStatus.error:
        if (config != null) await connect(config);
    }
  }

  Future<void> connect(VpnConfig config, {bool isRetry = false}) async {
    if (!config.info.ready) {
      _log(LogLevel.error, '${config.info.label} için motor henüz hazır değil.');
      state = state.copyWith(status: ConnectionStatus.error, lastError: '${config.info.label} desteklenmiyor');
      return;
    }
    if (LockedProfiles.isExpired(config)) {
      _log(LogLevel.error, 'Bu kilitli profilin kullanım süresi doldu.');
      state = state.copyWith(status: ConnectionStatus.error, lastError: 'Profilin süresi doldu');
      return;
    }
    if (!isRetry) _retries = 0;
    _wantConnected = true;
    final settings = _ref.read(settingsProvider);
    var cfg = config;
    if (settings.sniOverride.trim().isNotEmpty && cfg.security != 'none') {
      cfg = cfg.copyWith(settings: {...cfg.settings, 'sni': settings.sniOverride.trim()});
    }

    state = state.copyWith(
      status: ConnectionStatus.connecting,
      activeConfig: cfg,
      clearError: true,
      clearLatency: true,
    );
    _log(LogLevel.info, 'Bağlanılıyor: ${cfg.name}');
    final locked = LockedProfiles.isLocked(cfg);
    if (locked) {
      _log(LogLevel.info, '${cfg.info.label} · kilitli profil');
    } else {
      _log(LogLevel.info, '${cfg.info.label}${cfg.address.isEmpty ? '' : ' → ${cfg.address}'}'
          '${cfg.transportSummary.isEmpty ? '' : ' (${cfg.transportSummary})'}');
      final sni = (cfg.settings['sni'] ?? '').toString();
      if (sni.isNotEmpty) _log(LogLevel.info, 'SNI: $sni');
    }
    if (settings.fragment) _log(LogLevel.info, 'TLS fragment açık (${settings.fragmentLength} / ${settings.fragmentInterval} ms)');
    if (settings.noise) _log(LogLevel.info, 'Gürültü açık (${settings.noiseType}, ${settings.noiseDelay} ms)');
    if (settings.mux) _log(LogLevel.info, 'Mux açık (eşzamanlılık ${settings.muxConcurrency})');
    if (settings.appMode != 'all') _log(LogLevel.info, 'Uygulama filtresi: ${settings.appModeLabel} (${settings.apps.length})');

    if (!VpnChannel.isSupported) {
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      if (_wantConnected && mounted) _onConnected();
      return;
    }
    try {
      final options = nativeOptionsFor(settings, _ref.read(configListProvider), cfg);
      if (options['chain'] != null) _log(LogLevel.info, 'Zincir: önce ön profil üzerinden bağlanılıyor');
      if (options['balance'] case {'members': final List m, 'strategy': final String st}) {
        _log(LogLevel.info, 'Yük dengeleme: ${m.length + 1} sunucu (${kBalanceStrategies[st] ?? st})');
      }
      await VpnChannel.connect(cfg, options);
      _connectTimeout?.cancel();
      _connectTimeout = Timer(const Duration(seconds: 25), () {
        if (state.status == ConnectionStatus.connecting) {
          _onError('Bağlantı zaman aşımına uğradı (25 sn)');
        }
      });
    } catch (e) {
      _onError('VPN başlatılamadı: $e');
    }
  }

  /// "Otomatik (en hızlı)": test the group, then connect to the lowest latency profile.
  Future<void> connectBest(String group) async {
    final all = _ref.read(configListProvider);
    final candidates = all
        .where((c) => c.info.ready && (group == '*' || c.group == group) && !LockedProfiles.isExpired(c))
        .toList();
    if (candidates.isEmpty) {
      _log(LogLevel.error, 'Otomatik seçim için uygun profil yok');
      return;
    }
    state = state.copyWith(status: ConnectionStatus.connecting, clearError: true);
    _log(LogLevel.info, 'En hızlı sunucu aranıyor (${candidates.length} profil)…');
    await _ref.read(latencyTesterProvider.notifier).test(candidates);
    final tested = _ref.read(configListProvider).where((c) => candidates.any((x) => x.id == c.id)).toList();
    final ok = tested.where((c) => (c.lastPing ?? -1) >= 0).toList()
      ..sort((a, b) => a.lastPing!.compareTo(b.lastPing!));
    final best = ok.isNotEmpty ? ok.first : tested.first;
    _log(LogLevel.ok, 'Seçildi: ${LockedProfiles.isLocked(best) ? best.name : '${best.name} (${best.lastPing ?? '?'} ms)'}');
    await connect(best);
  }

  Future<void> disconnect() async {
    _wantConnected = false;
    _connectTimeout?.cancel();
    if (state.status == ConnectionStatus.disconnected) return;
    state = state.copyWith(status: ConnectionStatus.disconnecting);
    _log(LogLevel.info, 'Bağlantı kesiliyor…');
    if (!VpnChannel.isSupported) {
      await Future<void>.delayed(const Duration(milliseconds: 400));
      _onDisconnected();
      return;
    }
    try {
      await VpnChannel.disconnect();
    } catch (e) {
      _log(LogLevel.warn, 'Kesme hatası: $e');
      _onDisconnected();
    }
  }

  /// Re-applies settings by reconnecting the active profile.
  Future<void> reconnect() async {
    final cfg = state.activeConfig;
    if (cfg == null || !state.isConnected) return;
    await disconnect();
    await Future<void>.delayed(const Duration(milliseconds: 600));
    await connect(cfg);
  }

  Future<void> measureLatency() async {
    if (!state.isConnected) return;
    final url = _ref.read(settingsProvider).pingUrl;
    final ms = await NetTools.urlTest(url);
    if (!mounted || !state.isConnected) return;
    state = state.copyWith(latency: ms);
    if (ms < 0) _log(LogLevel.warn, 'Ping başarısız ($url)');
  }

  void clearLogs() => state = state.copyWith(logs: const []);

  // ── native events ─────────────────────────────────────────────────────────

  void _onEvent(Map<String, dynamic> e) {
    switch (e['event']) {
      case 'connected':
        _onConnected();
      case 'disconnected':
        _onDisconnected();
      case 'error':
        _onError(e['message'] as String? ?? 'Bilinmeyen hata');
      case 'log':
        // Engine logs can reveal server details; hide them for locked profiles.
        final active = state.activeConfig;
        if (active != null && LockedProfiles.isLocked(active)) return;
        final msg = e['message'] as String? ?? '';
        final lower = msg.toLowerCase();
        final level = lower.contains('error') || lower.contains('hata') || lower.contains('failed')
            ? LogLevel.warn
            : LogLevel.info;
        _log(level, msg);
      default:
        _onStats(
          (e['downloadSpeed'] as num?)?.toDouble() ?? 0,
          (e['uploadSpeed'] as num?)?.toDouble() ?? 0,
          rx: (e['rxBytes'] as num?)?.toDouble(),
          tx: (e['txBytes'] as num?)?.toDouble(),
        );
    }
  }

  void _onConnected() {
    _connectTimeout?.cancel();
    _retries = 0;
    // Started outside the app (quick-settings tile / boot): adopt the selected profile.
    if (state.activeConfig == null) {
      _wantConnected = true;
      state = state.copyWith(activeConfig: _ref.read(selectedConfigProvider));
    }
    state = state.copyWith(
      status: ConnectionStatus.connected,
      uptime: Duration.zero,
      downTotal: 0,
      upTotal: 0,
      downHistory: const [],
      upHistory: const [],
    );
    _log(LogLevel.ok, 'Bağlantı kuruldu.');
    _uptimeTimer?.cancel();
    _uptimeTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) state = state.copyWith(uptime: state.uptime + const Duration(seconds: 1));
    });
    _latencyTimer?.cancel();
    Future<void>.delayed(const Duration(milliseconds: 1500), measureLatency);
    final every = _ref.read(settingsProvider).autoPingSeconds;
    if (every > 0) _latencyTimer = Timer.periodic(Duration(seconds: every), (_) => measureLatency());
    if (!VpnChannel.isSupported) _startSimulation();
  }

  void _onDisconnected() {
    _stopTimers();
    _ref.read(usageProvider.notifier).flush();
    final wasWanted = _wantConnected;
    state = state.copyWith(
      status: ConnectionStatus.disconnected,
      downSpeed: 0,
      upSpeed: 0,
      clearLatency: true,
    );
    _log(LogLevel.info, 'Bağlantı kesildi.');
    if (wasWanted) _maybeRetry();
  }

  void _onError(String msg) {
    _stopTimers();
    _connectTimeout?.cancel();
    state = state.copyWith(status: ConnectionStatus.error, lastError: msg, downSpeed: 0, upSpeed: 0);
    _log(LogLevel.error, msg);
    _maybeRetry();
  }

  void _maybeRetry() {
    final cfg = state.activeConfig;
    if (!_wantConnected || cfg == null || !_ref.read(settingsProvider).autoReconnect) return;
    if (_retries >= 3) {
      _log(LogLevel.warn, 'Otomatik yeniden bağlanma 3 denemeden sonra durduruldu.');
      _wantConnected = false;
      return;
    }
    _retries++;
    _log(LogLevel.warn, 'Yeniden bağlanılıyor ($_retries/3)…');
    Future<void>.delayed(Duration(seconds: 2 * _retries), () {
      if (mounted && _wantConnected && state.status != ConnectionStatus.connected) {
        connect(cfg, isRetry: true);
      }
    });
  }

  void _onStats(double down, double up, {double? rx, double? tx}) {
    if (!state.isConnected) return;
    List<double> push(List<double> h, double v) {
      final n = [...h, v];
      return n.length > _historyLength ? n.sublist(n.length - _historyLength) : n;
    }

    final downTotal = rx ?? state.downTotal + down * 2;
    final upTotal = tx ?? state.upTotal + up * 2;
    // Lifetime counter: only what this connection added since the last event.
    if (_usageBaseline) {
      _usageBaseline = false;
    } else if (!kShots) {
      _ref.read(usageProvider.notifier).add(downTotal - state.downTotal, upTotal - state.upTotal);
    }
    state = state.copyWith(
      downSpeed: down,
      upSpeed: up,
      downTotal: downTotal,
      upTotal: upTotal,
      downHistory: push(state.downHistory, down),
      upHistory: push(state.upHistory, up),
    );
  }

  /// Web / desktop / screenshot builds: realistic moving numbers.
  void _startSimulation() {
    _simTimer?.cancel();
    final rnd = Random(7);
    var t = 0.0;
    // Pre-fill history so charts are populated immediately in screenshots.
    if (kShots) {
      for (var i = 0; i < _historyLength; i++) {
        t += .35;
        _onStats(1.6e6 + 1.1e6 * sin(t) + rnd.nextDouble() * 4e5, 9e4 + 6e4 * cos(t * 1.3) + rnd.nextDouble() * 2e4);
      }
      state = state.copyWith(downTotal: 284e6, upTotal: 19.4e6, uptime: const Duration(minutes: 42, seconds: 17));
    }
    _simTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      t += .35;
      _onStats(1.6e6 + 1.1e6 * sin(t) + rnd.nextDouble() * 4e5, 9e4 + 6e4 * cos(t * 1.3) + rnd.nextDouble() * 2e4);
    });
  }

  void _stopTimers() {
    _uptimeTimer?.cancel();
    _latencyTimer?.cancel();
    _simTimer?.cancel();
  }

  void _log(LogLevel level, String msg) {
    final logs = [...state.logs, LogEntry(DateTime.now(), level, msg)];
    state = state.copyWith(logs: logs.length > 800 ? logs.sublist(logs.length - 800) : logs);
  }

  @override
  void dispose() {
    _stopTimers();
    _connectTimeout?.cancel();
    _eventSub?.cancel();
    super.dispose();
  }
}

final connectionProvider = StateNotifierProvider<ConnectionNotifier, NikoConnectionState>(
  (ref) => ConnectionNotifier(ref),
);
