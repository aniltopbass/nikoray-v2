import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/theme/app_theme.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final Map<String, bool> _values = {
    'killSwitch': false,
    'autoReconnect': false,
    'dnsLeak': false,
    'webRtc': false,
    'antiDpi': false,
    'tlsObfuscation': false,
    'pinLock': false,
    'splitTunneling': false,
    'hotspot': false,
    'minimal': false,
    'gameMode': false,
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      for (final key in _values.keys) {
        _values[key] = prefs.getBool(key) ?? false;
      }
    });
  }

  Future<void> _set(String key, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);
    setState(() => _values[key] = value);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ayarlar')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const _Header('BAĞLANTI:'),
          _switch('killSwitch', 'Kill Switch', 'VPN kesilince internet bağlantısını kes'),
          _switch('autoReconnect', 'Otomatik Yeniden Bağlan', null),
          const _Header('GÜVENLİK:'),
          _switch('dnsLeak', 'DNS Leak Koruması', null),
          _switch('webRtc', 'WebRTC Koruması', null),
          _switch('antiDpi', 'Anti-DPI', null),
          _switch('tlsObfuscation', 'TLS Obfuscation', null),
          _switch('pinLock', 'PIN Kilidi', null),
          const _Header('AĞ:'),
          _switch('splitTunneling', 'Split Tunneling', null),
          _switch('hotspot', 'Hotspot VPN Paylaşımı', null),
          const _Header('GÖRÜNÜM:'),
          _switch('minimal', 'Minimal Mod', null),
          _switch('gameMode', 'Oyun Modu', null),
          const _Header('HAKKINDA:'),
          const ListTile(title: Text('Uygulama Sürümü'), trailing: Text('1.0.0')),
          const ListTile(title: Text('Geliştirici'), trailing: Text('Nikoray Team')),
        ],
      ),
    );
  }

  Widget _switch(String key, String title, String? subtitle) {
    return SwitchListTile(
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle),
      value: _values[key] ?? false,
      onChanged: (value) => _set(key, value),
    );
  }
}

class _Header extends StatelessWidget {
  final String text;

  const _Header(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
      child: Text(
        text,
        style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w900, letterSpacing: 0),
      ),
    );
  }
}
