import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/vpn_config.dart';
import '../services/net_tools.dart';
import '../services/vpn_channel.dart';
import 'config_list_provider.dart';
import 'connection_provider.dart';
import 'settings_provider.dart';

/// Ids of profiles whose TCP latency test is running.
class LatencyTester extends StateNotifier<Set<String>> {
  LatencyTester(this._ref) : super(const {});
  final Ref _ref;

  bool get running => state.isNotEmpty;

  /// Real delay (Xray URL test) for Xray profiles when enabled, TCP connect time
  /// otherwise; UDP / DNS tunnels cannot be probed without connecting.
  Future<int?> _probe(VpnConfig c) async {
    final s = _ref.read(settingsProvider);
    if (s.latencyMode == 'real' && VpnChannel.isSupported && c.info.engine == 'xray') {
      return VpnChannel.measureDelay(c, nativeOptionsFor(s, _ref.read(configListProvider), c), s.testUrl);
    }
    if (!c.info.pingable) return null;
    return NetTools.tcpPing(c.host, c.port);
  }

  Future<void> test(List<VpnConfig> configs, {int? concurrency}) async {
    concurrency ??= _ref.read(settingsProvider).latencyMode == 'real' ? 4 : 8;
    final todo = configs.where((c) => !state.contains(c.id) && c.info.ready).toList();
    if (todo.isEmpty) return;
    final list = _ref.read(configListProvider.notifier);
    list.clearPings(todo.map((c) => c.id));
    state = {...state, ...todo.map((c) => c.id)};
    var next = 0;
    Future<void> worker() async {
      while (next < todo.length) {
        final c = todo[next++];
        final ms = await _probe(c);
        if (!mounted) return;
        list.setPing(c.id, ms);
        state = {...state}..remove(c.id);
      }
    }

    final workers = concurrency < 1 ? 1 : (concurrency > todo.length ? todo.length : concurrency);
    await Future.wait(List.generate(workers, (_) => worker()));
  }
}

final latencyTesterProvider = StateNotifierProvider<LatencyTester, Set<String>>(
  (ref) => LatencyTester(ref),
);
