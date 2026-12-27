import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../demo.dart';
import '../models/vpn_config.dart';
import 'prefs.dart';

const _key = 'configs_v2';
const _legacyKey = 'configs_v1';
const _selectedKey = 'selected_v2';

class ConfigListNotifier extends StateNotifier<List<VpnConfig>> {
  ConfigListNotifier(this._prefs) : super(_read(_prefs));

  final SharedPreferences _prefs;

  static List<VpnConfig> _read(SharedPreferences p) {
    if (kShots) return Demo.configs();
    final raw = p.getString(_key) ?? p.getString(_legacyKey);
    if (raw == null) return const [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => VpnConfig.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  void _save() {
    if (kShots) return;
    _prefs.setString(_key, jsonEncode(state.map((c) => c.toJson()).toList()));
  }

  VpnConfig? byId(String? id) {
    if (id == null) return null;
    for (final c in state) {
      if (c.id == id) return c;
    }
    return null;
  }

  /// Adds configs, skipping exact duplicates already in the same group.
  /// Returns how many were actually added.
  int addAll(List<VpnConfig> configs) {
    final seen = state.map((c) => '${c.group}|${c.fingerprint}').toSet();
    final fresh = <VpnConfig>[];
    for (final c in configs) {
      if (seen.add('${c.group}|${c.fingerprint}')) fresh.add(c);
    }
    if (fresh.isEmpty) return 0;
    state = [...state, ...fresh];
    _save();
    return fresh.length;
  }

  void add(VpnConfig c) => addAll([c]);

  void upsert(VpnConfig c) {
    final exists = state.any((e) => e.id == c.id);
    state = exists ? [for (final e in state) e.id == c.id ? c : e] : [...state, c];
    _save();
  }

  VpnConfig duplicate(String id) {
    final src = byId(id)!;
    final copy = src.copyWith(
      id: const Uuid().v4(),
      name: '${src.name} (kopya)',
      group: kLocalGroup,
      createdAt: DateTime.now(),
      clearPing: true,
    );
    final i = state.indexWhere((e) => e.id == id);
    state = [...state.sublist(0, i + 1), copy, ...state.sublist(i + 1)];
    _save();
    return copy;
  }

  void removeMany(Set<String> ids) {
    state = state.where((c) => !ids.contains(c.id)).toList();
    _save();
  }

  void setGroup(Set<String> ids, String group) {
    state = [for (final c in state) ids.contains(c.id) ? c.copyWith(group: group) : c];
    _save();
  }

  void moveGroup(String from, String to) =>
      setGroup({for (final c in state) if (c.group == from) c.id}, to);

  void removeGroup(String group) {
    state = state.where((c) => c.group != group).toList();
    _save();
  }

  /// Replaces the contents of a subscription group, keeping ids (and so the
  /// current selection) for servers that are still present.
  void replaceGroup(String group, List<VpnConfig> incoming) {
    final old = {for (final c in state.where((c) => c.group == group)) c.fingerprint: c};
    final merged = incoming.map((n) {
      final prev = old[n.fingerprint];
      return prev == null ? n : n.copyWith(id: prev.id, lastPing: prev.lastPing);
    }).toList();
    final firstIndex = state.indexWhere((c) => c.group == group);
    final others = state.where((c) => c.group != group).toList();
    final at = (firstIndex < 0 || firstIndex > others.length) ? others.length : firstIndex;
    state = [...others.sublist(0, at), ...merged, ...others.sublist(at)];
    _save();
  }

  void setPing(String id, int? ms) {
    state = [for (final c in state) c.id == id ? c.copyWith(lastPing: ms, clearPing: ms == null) : c];
    _save();
  }

  void clearPings(Iterable<String> ids) {
    final s = ids.toSet();
    state = [for (final c in state) s.contains(c.id) ? c.copyWith(clearPing: true) : c];
  }

  void replaceAll(List<VpnConfig> configs) {
    state = configs;
    _save();
  }
}

final configListProvider = StateNotifierProvider<ConfigListNotifier, List<VpnConfig>>(
  (ref) => ConfigListNotifier(ref.watch(prefsProvider)),
);

/// Currently selected profile id (persisted).
class SelectedNotifier extends StateNotifier<String?> {
  SelectedNotifier(this._prefs) : super(kShots ? 'd1' : _prefs.getString(_selectedKey));
  final SharedPreferences _prefs;

  void select(String? id) {
    state = id;
    if (kShots) return;
    if (id == null) {
      _prefs.remove(_selectedKey);
    } else {
      _prefs.setString(_selectedKey, id);
    }
  }
}

final selectedIdProvider = StateNotifierProvider<SelectedNotifier, String?>(
  (ref) => SelectedNotifier(ref.watch(prefsProvider)),
);

/// `auto:<group>` selection ("Otomatik — en hızlı"); null when a profile is chosen.
final autoGroupProvider = Provider<String?>((ref) {
  final id = ref.watch(selectedIdProvider);
  return (id != null && id.startsWith('auto:')) ? id.substring(5) : null;
});

/// The selected profile, falling back to the first usable one. With automatic
/// selection this is the fastest tested profile of the group.
final selectedConfigProvider = Provider<VpnConfig?>((ref) {
  final list = ref.watch(configListProvider);
  final id = ref.watch(selectedIdProvider);
  final auto = ref.watch(autoGroupProvider);
  if (auto != null) {
    final pool = list.where((c) => c.info.ready && (auto == '*' || c.group == auto)).toList();
    final tested = pool.where((c) => (c.lastPing ?? -1) >= 0).toList()
      ..sort((a, b) => a.lastPing!.compareTo(b.lastPing!));
    if (tested.isNotEmpty) return tested.first;
    if (pool.isNotEmpty) return pool.first;
  }
  for (final c in list) {
    if (c.id == id) return c;
  }
  for (final c in list) {
    if (c.info.ready) return c;
  }
  return null;
});
