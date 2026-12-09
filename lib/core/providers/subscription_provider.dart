import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../demo.dart';
import '../models/subscription.dart';
import '../parsers/share_link.dart';
import '../services/net_tools.dart';
import 'config_list_provider.dart';
import 'prefs.dart';

const _key = 'subscriptions_v2';

class SubUpdateResult {
  SubUpdateResult(this.count, [this.error]);
  final int count;
  final String? error;
}

class SubscriptionNotifier extends StateNotifier<List<Subscription>> {
  SubscriptionNotifier(this._ref, this._prefs) : super(_read(_prefs));

  final Ref _ref;
  final SharedPreferences _prefs;
  final Set<String> _busy = {};

  bool isBusy(String id) => _busy.contains(id);

  static List<Subscription> _read(SharedPreferences p) {
    if (kShots) return [Demo.subscription];
    try {
      final raw = p.getString(_key);
      if (raw == null) return const [];
      return (jsonDecode(raw) as List)
          .map((e) => Subscription.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  void _save() {
    if (kShots) return;
    _prefs.setString(_key, jsonEncode(state.map((s) => s.toJson()).toList()));
  }

  Subscription? byId(String id) {
    for (final s in state) {
      if (s.id == id) return s;
    }
    return null;
  }

  Future<SubUpdateResult> add(String name, String url) async {
    final sub = Subscription(id: const Uuid().v4(), name: name.isEmpty ? 'Abonelik' : name, url: url.trim());
    state = [...state, sub];
    _save();
    return refresh(sub.id, nameFromHeader: name.isEmpty);
  }

  void edit(String id, {String? name, String? url}) {
    state = [for (final s in state) s.id == id ? s.copyWith(name: name, url: url) : s];
    _save();
  }

  void remove(String id) {
    state = state.where((s) => s.id != id).toList();
    _ref.read(configListProvider.notifier).removeGroup(id);
    _save();
  }

  Future<SubUpdateResult> refresh(String id, {bool nameFromHeader = false}) async {
    final sub = byId(id);
    if (sub == null) return SubUpdateResult(0, 'Abonelik bulunamadı');
    _busy.add(id);
    state = [...state]; // notify listeners about busy flag
    try {
      final client = NetTools.client();
      final res = await client
          .get(Uri.parse(sub.url), headers: const {'User-Agent': 'v2rayNG/1.10.5'})
          .timeout(const Duration(seconds: 20));
      client.close();
      if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
      final parsed = ShareLink.parseMany(utf8.decode(res.bodyBytes, allowMalformed: true), group: id);
      if (parsed.configs.isEmpty) throw Exception('Yanıtta profil bulunamadı');
      _ref.read(configListProvider.notifier).replaceGroup(id, parsed.configs);

      var name = sub.name;
      final title = res.headers['profile-title'];
      if (nameFromHeader && title != null && title.isNotEmpty) {
        name = title.startsWith('base64:') ? (ShareLink.tryDecodeB64(title.substring(7)) ?? title) : title;
      }
      state = [
        for (final s in state)
          s.id == id
              ? s.copyWith(
                  name: name,
                  updatedAt: DateTime.now(),
                  usage: SubUsage.parse(res.headers['subscription-userinfo']),
                  clearError: true,
                )
              : s
      ];
      _save();
      return SubUpdateResult(parsed.configs.length);
    } catch (e) {
      final msg = e.toString().replaceFirst('Exception: ', '');
      state = [for (final s in state) s.id == id ? s.copyWith(lastError: msg) : s];
      _save();
      return SubUpdateResult(0, msg);
    } finally {
      _busy.remove(id);
      state = [...state];
    }
  }

  Future<(int ok, int failed)> refreshAll() async {
    var ok = 0;
    var failed = 0;
    for (final s in [...state]) {
      final r = await refresh(s.id);
      if (r.error == null) {
        ok++;
      } else {
        failed++;
      }
    }
    return (ok, failed);
  }

  void replaceAll(List<Subscription> subs) {
    state = subs;
    _save();
  }
}

final subscriptionProvider = StateNotifierProvider<SubscriptionNotifier, List<Subscription>>(
  (ref) => SubscriptionNotifier(ref, ref.watch(prefsProvider)),
);
