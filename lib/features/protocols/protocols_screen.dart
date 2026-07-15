import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';

class ProtocolsScreen extends StatefulWidget {
  const ProtocolsScreen({super.key});

  @override
  State<ProtocolsScreen> createState() => _ProtocolsScreenState();
}

class _ProtocolsScreenState extends State<ProtocolsScreen> {
  final Map<String, TextEditingController> _controllers = {};
  String _vmessNetwork = 'ws';
  String _ssMethod = 'aes-256-gcm';

  TextEditingController _controller(String key, [String text = '']) {
    return _controllers.putIfAbsent(key, () => TextEditingController(text: text));
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _saved() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Kaydedildi! Bağlanılıyor...')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Protokol Seç')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          _section('SSH', Icons.terminal_rounded, [
            _field('ssh_host', 'Host'),
            _field('ssh_port', 'Port', defaultValue: '22', keyboard: TextInputType.number),
            _field('ssh_user', 'Username'),
            _field('ssh_pass', 'Password', obscure: true),
            _field('ssh_sni', 'SNI (optional)'),
          ]),
          _section('VMess', Icons.hub_rounded, [
            _field('vmess_host', 'Host'),
            _field('vmess_port', 'Port', defaultValue: '443', keyboard: TextInputType.number),
            _field('vmess_uuid', 'UUID'),
            _dropdown('Network', _vmessNetwork, ['ws', 'tcp'], (v) => setState(() => _vmessNetwork = v!)),
            _field('vmess_path', 'WS Path'),
          ]),
          _section('VLESS', Icons.flash_on_rounded, [
            _field('vless_host', 'Host'),
            _field('vless_port', 'Port', defaultValue: '443', keyboard: TextInputType.number),
            _field('vless_uuid', 'UUID'),
            _field('vless_flow', 'Flow', defaultValue: 'xtls-rprx-vision'),
            _field('vless_reality_key', 'Reality Public Key'),
            _field('vless_short_id', 'Short ID'),
          ]),
          _section('Trojan', Icons.shield_rounded, [
            _field('trojan_host', 'Host'),
            _field('trojan_port', 'Port', defaultValue: '443', keyboard: TextInputType.number),
            _field('trojan_pass', 'Password', obscure: true),
            _field('trojan_sni', 'SNI'),
          ]),
          _section('Shadowsocks', Icons.visibility_off_rounded, [
            _field('ss_host', 'Host'),
            _field('ss_port', 'Port', defaultValue: '8388', keyboard: TextInputType.number),
            _field('ss_pass', 'Password', obscure: true),
            _dropdown('Method', _ssMethod, ['aes-256-gcm', 'chacha20-ietf-poly1305'], (v) => setState(() => _ssMethod = v!)),
          ]),
          _section('WireGuard', Icons.vpn_lock_rounded, [
            _field('wg_endpoint', 'Endpoint'),
            _field('wg_private', 'Private Key'),
            _field('wg_public', 'Public Key'),
            _field('wg_allowed', 'Allowed IPs', defaultValue: '0.0.0.0/0'),
            _field('wg_dns', 'DNS'),
          ]),
          _section('HTTP Proxy', Icons.language_rounded, [
            _field('http_host', 'Host'),
            _field('http_port', 'Port', keyboard: TextInputType.number),
            _field('http_user', 'Username (optional)'),
            _field('http_pass', 'Password (optional)', obscure: true),
          ]),
          _section('SOCKS5', Icons.route_rounded, [
            _field('socks_host', 'Host'),
            _field('socks_port', 'Port', defaultValue: '1080', keyboard: TextInputType.number),
            _field('socks_user', 'Username'),
            _field('socks_pass', 'Password', obscure: true),
          ]),
          _section('Hysteria2', Icons.bolt_rounded, [
            _field('hy_host', 'Host'),
            _field('hy_port', 'Port', defaultValue: '443', keyboard: TextInputType.number),
            _field('hy_pass', 'Password', obscure: true),
            _field('hy_sni', 'SNI'),
            _field('hy_up', 'Up Mbps', keyboard: TextInputType.number),
            _field('hy_down', 'Down Mbps', keyboard: TextInputType.number),
          ]),
        ],
      ),
    );
  }

  Widget _section(String title, IconData icon, List<Widget> children) {
    return Card(
      child: ExpansionTile(
        leading: Icon(icon, color: AppColors.primary),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          ...children.map((child) => Padding(padding: const EdgeInsets.only(bottom: 12), child: child)),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _saved,
              child: const Text('Kaydet ve Bağlan'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _field(
    String key,
    String label, {
    String defaultValue = '',
    TextInputType keyboard = TextInputType.text,
    bool obscure = false,
  }) {
    return TextField(
      controller: _controller(key, defaultValue),
      keyboardType: keyboard,
      obscureText: obscure,
      decoration: InputDecoration(labelText: label),
    );
  }

  Widget _dropdown(String label, String value, List<String> items, ValueChanged<String?> onChanged) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      decoration: InputDecoration(labelText: label),
      dropdownColor: AppColors.surfaceVariant,
      items: items.map((item) => DropdownMenuItem(value: item, child: Text(item))).toList(),
      onChanged: onChanged,
    );
  }
}
