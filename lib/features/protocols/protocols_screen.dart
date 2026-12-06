import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/vpn_config.dart';
import '../../core/providers/config_list_provider.dart';
import '../../core/providers/connection_provider.dart';
import '../../core/theme/app_theme.dart';

class ProtocolsScreen extends ConsumerStatefulWidget {
  const ProtocolsScreen({super.key});
  @override
  ConsumerState<ProtocolsScreen> createState() => _ProtocolsScreenState();
}

class _ProtocolsScreenState extends ConsumerState<ProtocolsScreen> {
  final Map<String, TextEditingController> _ctrl = {};
  String _vmessNetwork = 'tcp';
  String _ssMethod     = 'aes-256-gcm';

  TextEditingController _c(String key, [String def = '']) =>
      _ctrl.putIfAbsent(key, () => TextEditingController(text: def));

  @override
  void dispose() {
    for (final c in _ctrl.values) { c.dispose(); }
    super.dispose();
  }

  // ── Build a VpnConfig from form fields and save+connect ─────────────────

  void _saveAndConnect(String protocol) {
    VpnConfig? cfg;
    try {
      cfg = _buildConfig(protocol);
    } catch (e) {
      _snack('Hata: $e');
      return;
    }
    if (cfg == null) return;

    ref.read(configListProvider.notifier).add(cfg);
    ref.read(connectionProvider.notifier).selectConfig(cfg);
    ref.read(connectionProvider.notifier).connect(cfg);

    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('${protocol.toUpperCase()} eklendi, bağlanılıyor…'),
      backgroundColor: AppColors.card,
      duration: const Duration(seconds: 2),
    ));
    context.go('/');
  }

  VpnConfig? _buildConfig(String protocol) {
    final id = 'manual-${protocol.toLowerCase()}-${DateTime.now().millisecondsSinceEpoch}';
    final now = DateTime.now();

    switch (protocol.toLowerCase()) {
      case 'ssh':
        final host = _c('ssh_host').text.trim();
        final port = int.tryParse(_c('ssh_port', '22').text) ?? 22;
        final user = _c('ssh_user').text.trim();
        final pass = _c('ssh_pass').text;
        if (host.isEmpty) throw 'SSH Host boş olamaz';
        return VpnConfig(
          id: id, name: 'SSH $host:$port', host: host, port: port,
          protocol: 'ssh',
          settings: {'user': user, 'password': pass, 'sni': _c('ssh_sni').text.trim()},
          createdAt: now,
        );

      case 'vmess':
        final host = _c('vmess_host').text.trim();
        final port = int.tryParse(_c('vmess_port', '443').text) ?? 443;
        final uuid = _c('vmess_uuid').text.trim();
        if (host.isEmpty) throw 'VMess Host boş olamaz';
        if (uuid.isEmpty) throw 'UUID boş olamaz';
        return VpnConfig(
          id: id, name: 'VMess $host:$port', host: host, port: port,
          protocol: 'vmess',
          settings: {
            'uuid': uuid, 'aid': 0, 'security': 'auto',
            'network': _vmessNetwork,
            'wsPath': _c('vmess_path', '/').text.trim(),
            'wsHost': '', 'tls': 'none', 'sni': '', 'fp': '', 'alpn': '',
          },
          createdAt: now,
        );

      case 'vless':
        final host = _c('vless_host').text.trim();
        final port = int.tryParse(_c('vless_port', '443').text) ?? 443;
        final uuid = _c('vless_uuid').text.trim();
        if (host.isEmpty) throw 'VLESS Host boş olamaz';
        if (uuid.isEmpty) throw 'UUID boş olamaz';
        return VpnConfig(
          id: id, name: 'VLESS $host:$port', host: host, port: port,
          protocol: 'vless',
          settings: {
            'uuid': uuid,
            'flow': _c('vless_flow', 'xtls-rprx-vision').text.trim(),
            'security': 'reality',
            'network': 'tcp',
            'sni': '',
            'publicKey': _c('vless_reality_key').text.trim(),
            'shortId': _c('vless_short_id').text.trim(),
            'fp': 'chrome', 'wsPath': '/', 'wsHost': '',
          },
          createdAt: now,
        );

      case 'trojan':
        final host = _c('trojan_host').text.trim();
        final port = int.tryParse(_c('trojan_port', '443').text) ?? 443;
        final pass = _c('trojan_pass').text;
        if (host.isEmpty) throw 'Trojan Host boş olamaz';
        if (pass.isEmpty) throw 'Şifre boş olamaz';
        return VpnConfig(
          id: id, name: 'Trojan $host:$port', host: host, port: port,
          protocol: 'trojan',
          settings: {'password': pass, 'sni': _c('trojan_sni').text.trim()},
          createdAt: now,
        );

      case 'shadowsocks':
        final host = _c('ss_host').text.trim();
        final port = int.tryParse(_c('ss_port', '8388').text) ?? 8388;
        final pass = _c('ss_pass').text;
        if (host.isEmpty) throw 'SS Host boş olamaz';
        if (pass.isEmpty) throw 'Şifre boş olamaz';
        return VpnConfig(
          id: id, name: 'SS $host:$port', host: host, port: port,
          protocol: 'shadowsocks',
          settings: {'method': _ssMethod, 'password': pass},
          createdAt: now,
        );

      case 'wireguard':
        final endpoint = _c('wg_endpoint').text.trim();
        if (endpoint.isEmpty) throw 'WireGuard Endpoint boş olamaz';
        final parts = endpoint.split(':');
        final host = parts[0];
        final port = parts.length > 1 ? int.tryParse(parts[1]) ?? 51820 : 51820;
        return VpnConfig(
          id: id, name: 'WG $endpoint', host: host, port: port,
          protocol: 'wireguard',
          settings: {
            'privateKey': _c('wg_private').text.trim(),
            'publicKey':  _c('wg_public').text.trim(),
            'allowedIPs': _c('wg_allowed', '0.0.0.0/0').text.trim(),
            'dns': _c('wg_dns', '1.1.1.1').text.trim(),
          },
          createdAt: now,
        );

      case 'http':
        final host = _c('http_host').text.trim();
        final port = int.tryParse(_c('http_port', '8080').text) ?? 8080;
        if (host.isEmpty) throw 'HTTP Host boş olamaz';
        return VpnConfig(
          id: id, name: 'HTTP $host:$port', host: host, port: port,
          protocol: 'http',
          settings: {
            'user': _c('http_user').text.trim(),
            'password': _c('http_pass').text,
          },
          createdAt: now,
        );

      case 'socks5':
        final host = _c('socks_host').text.trim();
        final port = int.tryParse(_c('socks_port', '1080').text) ?? 1080;
        if (host.isEmpty) throw 'SOCKS5 Host boş olamaz';
        return VpnConfig(
          id: id, name: 'SOCKS5 $host:$port', host: host, port: port,
          protocol: 'socks5',
          settings: {
            'user': _c('socks_user').text.trim(),
            'password': _c('socks_pass').text,
          },
          createdAt: now,
        );

      case 'hysteria2':
        final host = _c('hy_host').text.trim();
        final port = int.tryParse(_c('hy_port', '443').text) ?? 443;
        if (host.isEmpty) throw 'Hysteria2 Host boş olamaz';
        return VpnConfig(
          id: id, name: 'HY2 $host:$port', host: host, port: port,
          protocol: 'hysteria2',
          settings: {
            'password': _c('hy_pass').text,
            'sni': _c('hy_sni').text.trim(),
            'upMbps': _c('hy_up', '10').text,
            'downMbps': _c('hy_down', '100').text,
          },
          createdAt: now,
        );

      default:
        return null;
    }
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: AppColors.card,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: BackButton(color: AppColors.textSecondary),
        title: const Text('Protokol Ayarları',
            style: TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 16)),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          _section('SSH',         Icons.terminal_rounded,       'ssh',         [
            _f('ssh_host', 'Host'),
            _f('ssh_port', 'Port', def: '22', kb: TextInputType.number),
            _f('ssh_user', 'Username'),
            _f('ssh_pass', 'Password', obs: true),
            _f('ssh_sni',  'SNI (isteğe bağlı)'),
          ]),
          _section('VMess',       Icons.hub_rounded,            'vmess',       [
            _f('vmess_host', 'Host'),
            _f('vmess_port', 'Port', def: '443', kb: TextInputType.number),
            _f('vmess_uuid', 'UUID'),
            _dropdown('Network', _vmessNetwork, ['tcp', 'ws', 'grpc'],
                (v) => setState(() => _vmessNetwork = v!)),
            _f('vmess_path', 'WS Path', def: '/'),
          ]),
          _section('VLESS',       Icons.flash_on_rounded,       'vless',       [
            _f('vless_host', 'Host'),
            _f('vless_port', 'Port', def: '443', kb: TextInputType.number),
            _f('vless_uuid', 'UUID'),
            _f('vless_flow', 'Flow', def: 'xtls-rprx-vision'),
            _f('vless_reality_key', 'Reality Public Key'),
            _f('vless_short_id',    'Short ID'),
          ]),
          _section('Trojan',      Icons.shield_rounded,         'trojan',      [
            _f('trojan_host', 'Host'),
            _f('trojan_port', 'Port', def: '443', kb: TextInputType.number),
            _f('trojan_pass', 'Password', obs: true),
            _f('trojan_sni',  'SNI'),
          ]),
          _section('Shadowsocks', Icons.visibility_off_rounded, 'shadowsocks', [
            _f('ss_host', 'Host'),
            _f('ss_port', 'Port', def: '8388', kb: TextInputType.number),
            _f('ss_pass', 'Password', obs: true),
            _dropdown('Method', _ssMethod,
                ['aes-256-gcm', 'chacha20-ietf-poly1305', '2022-blake3-aes-256-gcm'],
                (v) => setState(() => _ssMethod = v!)),
          ]),
          _section('WireGuard',   Icons.vpn_lock_rounded,       'wireguard',   [
            _f('wg_endpoint', 'Endpoint (host:port)'),
            _f('wg_private',  'Private Key'),
            _f('wg_public',   'Public Key (Peer)'),
            _f('wg_allowed',  'Allowed IPs', def: '0.0.0.0/0'),
            _f('wg_dns',      'DNS', def: '1.1.1.1'),
          ]),
          _section('HTTP Proxy',  Icons.language_rounded,       'http',        [
            _f('http_host', 'Host'),
            _f('http_port', 'Port', def: '8080', kb: TextInputType.number),
            _f('http_user', 'Username (isteğe bağlı)'),
            _f('http_pass', 'Password (isteğe bağlı)', obs: true),
          ]),
          _section('SOCKS5',      Icons.route_rounded,          'socks5',      [
            _f('socks_host', 'Host'),
            _f('socks_port', 'Port', def: '1080', kb: TextInputType.number),
            _f('socks_user', 'Username'),
            _f('socks_pass', 'Password', obs: true),
          ]),
          _section('Hysteria2',   Icons.bolt_rounded,           'hysteria2',   [
            _f('hy_host', 'Host'),
            _f('hy_port', 'Port', def: '443', kb: TextInputType.number),
            _f('hy_pass', 'Password', obs: true),
            _f('hy_sni',  'SNI'),
            _f('hy_up',   'Up Mbps',   def: '10',  kb: TextInputType.number),
            _f('hy_down', 'Down Mbps', def: '100', kb: TextInputType.number),
          ]),
          const SizedBox(height: 80),
        ],
      ),
    );
  }

  Widget _section(String title, IconData icon, String protocol,
      List<Widget> children) {
    return Card(
      color: AppColors.card,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: const BorderSide(color: Color(0xFF2A2A2A)),
      ),
      child: ExpansionTile(
        leading: Icon(icon, color: AppColors.primary, size: 20),
        title: Text(title,
            style: const TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 14)),
        collapsedIconColor: AppColors.textHint,
        iconColor: AppColors.primary,
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          ...children.map((c) => Padding(
              padding: const EdgeInsets.only(bottom: 10), child: c)),
          const SizedBox(height: 4),
          SizedBox(
            width: double.infinity,
            height: 44,
            child: OutlinedButton(
              onPressed: () => _saveAndConnect(protocol),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: AppColors.primary, width: 1.5),
                backgroundColor: AppColors.primary,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(2)),
              ),
              child: const Text('KAYDET VE BAĞLAN',
                  style: TextStyle(
                      color: Colors.black,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _f(String key, String label,
      {String def = '',
      TextInputType kb = TextInputType.text,
      bool obs = false}) {
    return TextField(
      controller: _c(key, def),
      keyboardType: kb,
      obscureText: obs,
      style: const TextStyle(color: AppColors.textPrimary, fontSize: 13),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: AppColors.textHint, fontSize: 12),
        enabledBorder: const UnderlineInputBorder(
            borderSide: BorderSide(color: Color(0xFF303030))),
        focusedBorder: const UnderlineInputBorder(
            borderSide: BorderSide(color: AppColors.primary, width: 1.5)),
      ),
    );
  }

  Widget _dropdown(String label, String value, List<String> items,
      ValueChanged<String?> onChanged) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      decoration: InputDecoration(
        labelText: label,
        labelStyle:
            const TextStyle(color: AppColors.textHint, fontSize: 12),
        enabledBorder: const UnderlineInputBorder(
            borderSide: BorderSide(color: Color(0xFF303030))),
        focusedBorder: const UnderlineInputBorder(
            borderSide: BorderSide(color: AppColors.primary, width: 1.5)),
      ),
      dropdownColor: AppColors.card,
      style: const TextStyle(color: AppColors.textPrimary, fontSize: 13),
      items: items
          .map((i) => DropdownMenuItem(value: i, child: Text(i)))
          .toList(),
      onChanged: onChanged,
    );
  }
}
