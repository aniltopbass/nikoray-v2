import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/vpn_config.dart';

const _prefsKey = 'configs_v1';

class ConfigListNotifier extends StateNotifier<List<VpnConfig>> {
  ConfigListNotifier() : super(_demoConfigs) {
    _load();
  }

  Future<void> _load() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_prefsKey);
      if (raw == null) return;
      state = (jsonDecode(raw) as List)
          .map((e) => VpnConfig.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      // corrupt data: keep the demo list rather than crash on startup
    }
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        _prefsKey, jsonEncode(state.map((c) => c.toJson()).toList()));
  }

  void add(VpnConfig config) {
    state = [...state, config];
    _save();
  }

  void remove(String id) {
    state = state.where((c) => c.id != id).toList();
    _save();
  }

  void update(VpnConfig config) {
    state = state.map((c) => c.id == config.id ? config : c).toList();
    _save();
  }
}

final configListProvider =
    StateNotifierProvider<ConfigListNotifier, List<VpnConfig>>(
  (ref) => ConfigListNotifier(),
);

final _demoConfigs = [
  // NİKADOR-GPT-13temmuz — VMess+TLS, SNI: ios.chat.openai.com
  VpnConfig(
    id: 'nkdr-vmess-1',
    name: 'NİKADOR-GPT-13temmuz',
    host: '31.58.91.45',
    port: 443,
    protocol: 'vmess',
    settings: const {
      'uuid': 'a764b2af-460a-473a-b60f-b2cc2e51d7d2',
      'aid': 0,
      'security': 'auto',
      'network': 'tcp',
      'wsPath': '/',
      'wsHost': '',
      'tls': 'tls',
      'sni': 'ios.chat.openai.com',
      'fp': 'chrome',
      'alpn': '',
    },
    createdAt: DateTime(2025, 7, 13),
  ),
  // NİKADOR-@NİKADOR ADMİN — VMess+TLS, SNI: whatsapp.net, ALPN: h2,http/1.1
  VpnConfig(
    id: 'nkdr-vmess-2',
    name: 'NİKADOR ADMİN',
    host: '46.31.76.62',
    port: 80,
    protocol: 'vmess',
    settings: const {
      'uuid': '35d2eeb6-dc69-4595-bafe-79f73ec5b36b',
      'aid': 0,
      'security': 'auto',
      'network': 'tcp',
      'wsPath': '/',
      'wsHost': '',
      'tls': 'tls',
      'sni': 'whatsapp.net',
      'fp': 'chrome',
      'alpn': 'h2,http/1.1',
    },
    createdAt: DateTime(2025, 7, 15),
  ),
];
