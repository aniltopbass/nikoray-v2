import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../demo.dart';
import '../models/vpn_config.dart';
import 'config_list_provider.dart';
import 'prefs.dart';
import 'subscription_provider.dart';

const _key = 'groups_v1';

/// Tab id that shows every profile; also the `auto:*` pool.
const kAllGroups = '*';

/// A user-made profile group. Subscriptions are groups of their own and are not listed here.
class ProfileGroup {
  const ProfileGroup({required this.id, required this.name});

  final String id;
  final String name;

  Map<String, dynamic> toJson() => {'id': id, 'name': name};

  factory ProfileGroup.fromJson(Map<String, dynamic> j) =>
      ProfileGroup(id: j['id'] as String, name: j['name'] as String);
}

class GroupNotifier extends StateNotifier<List<ProfileGroup>> {
  GroupNotifier(this._ref, this._prefs) : super(_read(_prefs));

  final Ref _ref;
  final SharedPreferences _prefs;

  static List<ProfileGroup> _read(SharedPreferences p) {
    if (kShots) return Demo.groups;
    final raw = p.getString(_key);
    if (raw == null) return const [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => ProfileGroup.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  void _save() {
    if (kShots) return;
    _prefs.setString(_key, jsonEncode(state.map((g) => g.toJson()).toList()));
  }

  ProfileGroup add(String name) {
    final g = ProfileGroup(id: const Uuid().v4(), name: name);
    state = [...state, g];
    _save();
    return g;
  }

  void rename(String id, String name) {
    state = [for (final g in state) g.id == id ? ProfileGroup(id: id, name: name) : g];
    _save();
  }

  /// Deletes the group only; its profiles move to the default group.
  void remove(String id) {
    _ref.read(configListProvider.notifier).moveGroup(id, kLocalGroup);
    if (_ref.read(selectedIdProvider) == 'auto:$id') {
      _ref.read(selectedIdProvider.notifier).select('auto:$kLocalGroup');
    }
    state = state.where((g) => g.id != id).toList();
    _save();
  }

  void replaceAll(List<ProfileGroup> groups) {
    state = groups;
    _save();
  }
}

final groupProvider = StateNotifierProvider<GroupNotifier, List<ProfileGroup>>(
  (ref) => GroupNotifier(ref, ref.watch(prefsProvider)),
);

/// Group tabs in display order: default, own groups, subscriptions, then "all" when there is
/// more than the default group.
final groupTabsProvider = Provider<List<(String id, String name)>>((ref) {
  final groups = ref.watch(groupProvider);
  final subs = ref.watch(subscriptionProvider);
  return [
    (kLocalGroup, 'Varsayılan'),
    for (final g in groups) (g.id, g.name),
    for (final s in subs) (s.id, s.name),
    if (groups.isNotEmpty || subs.isNotEmpty) (kAllGroups, 'Tümü'),
  ];
});
