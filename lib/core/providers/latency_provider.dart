import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/vpn_config.dart';
import '../services/net_tools.dart';
import 'config_list_provider.dart';

/// Ids of profiles whose TCP latency test is running.
class LatencyTester extends StateNotifier<Set<String>> {
  LatencyTester(this._ref) : super(const {});
  final Ref _ref;

  bool get running => state.isNotEmpty;

  Future<void> test(List<VpnConfig> configs, {int concurrency = 8}) async {
    final todo = configs.where((c) => !state.contains(c.id)).toList();
    if (todo.isEmpty) return;
    final list = _ref.read(configListProvider.notifier);
    list.clearPings(todo.map((c) => c.id));
    state = {...state, ...todo.map((c) => c.id)};
    var next = 0;
    Future<void> worker() async {
      while (next < todo.length) {
        final c = todo[next++];
        final ms = await NetTools.tcpPing(c.host, c.port);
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
