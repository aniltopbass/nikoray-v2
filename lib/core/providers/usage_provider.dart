import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'prefs.dart';

const _key = 'usage_total_v1';

/// Data used through the VPN across every connection (HTTP Custom "Total usage").
class UsageTotals {
  const UsageTotals({this.down = 0, this.up = 0, this.since});

  final double down;
  final double up;

  /// When counting started (first use or last reset).
  final DateTime? since;

  double get total => down + up;

  Map<String, dynamic> toJson() => {'down': down, 'up': up, 'since': since?.toIso8601String()};

  factory UsageTotals.fromJson(Map<String, dynamic> j) => UsageTotals(
        down: (j['down'] as num?)?.toDouble() ?? 0,
        up: (j['up'] as num?)?.toDouble() ?? 0,
        since: DateTime.tryParse(j['since'] as String? ?? ''),
      );
}

class UsageNotifier extends StateNotifier<UsageTotals> {
  UsageNotifier(this._prefs) : super(_read(_prefs));

  final SharedPreferences _prefs;
  DateTime _lastSave = DateTime.fromMillisecondsSinceEpoch(0);

  static UsageTotals _read(SharedPreferences p) {
    try {
      final raw = p.getString(_key);
      if (raw != null) return UsageTotals.fromJson(Map<String, dynamic>.from(jsonDecode(raw) as Map));
    } catch (_) {}
    return const UsageTotals();
  }

  /// Adds bytes used since the last call. Saved at most every 15 s; [flush] saves now.
  void add(double down, double up) {
    if (down <= 0 && up <= 0) return;
    state = UsageTotals(
      down: state.down + (down > 0 ? down : 0),
      up: state.up + (up > 0 ? up : 0),
      since: state.since ?? DateTime.now(),
    );
    if (DateTime.now().difference(_lastSave) > const Duration(seconds: 15)) flush();
  }

  void flush() {
    _lastSave = DateTime.now();
    _prefs.setString(_key, jsonEncode(state.toJson()));
  }

  void reset() {
    state = UsageTotals(since: DateTime.now());
    flush();
  }
}

final usageProvider = StateNotifierProvider<UsageNotifier, UsageTotals>(
  (ref) => UsageNotifier(ref.watch(prefsProvider)),
);
