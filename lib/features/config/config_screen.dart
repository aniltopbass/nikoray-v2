import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/vpn_config.dart';
import '../../core/providers/config_list_provider.dart';
import '../../core/theme/app_theme.dart';

class ConfigScreen extends ConsumerStatefulWidget {
  const ConfigScreen({super.key});
  @override
  ConsumerState<ConfigScreen> createState() => _ConfigScreenState();
}

class _ConfigScreenState extends ConsumerState<ConfigScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final _uriCtrl  = TextEditingController();
  final Set<String> _selected = {};

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    _uriCtrl.dispose();
    super.dispose();
  }

  // ── URI parser ───────────────────────────────────────────────────────────

  VpnConfig? _parseUri(String raw) {
    final uri = raw.trim();
    try {
      if (uri.startsWith('vmess://'))  return _parseVmess(uri);
      if (uri.startsWith('vless://'))  return _parseVless(uri);
      if (uri.startsWith('ss://'))     return _parseSs(uri);
      if (uri.startsWith('trojan://')) return _parseTrojan(uri);
    } catch (e) {
      _snack('Parse hatası: $e');
    }
    return null;
  }

  // Safe field extractor — handles JSON null, missing keys, non-String types
  static String _s(Map<String, dynamic> m, String key, [String def = '']) {
    final v = m[key];
    if (v == null || v is! String) return def;
    return v.isEmpty ? def : v;
  }

  VpnConfig _parseVmess(String uri) {
    final b64 = uri.substring('vmess://'.length).trim();
    final normalized = base64.normalize(b64);
    final json = utf8.decode(base64.decode(normalized));
    final m = jsonDecode(json) as Map<String, dynamic>;

    final psRaw = _s(m, 'ps');
    final add   = _s(m, 'add');
    final name  = psRaw.isNotEmpty ? psRaw : '$add:${m['port']}';
    final host  = add;
    final port  = int.tryParse(m['port']?.toString() ?? '') ?? 443;
    final uuid  = _s(m, 'id');
    final aid   = int.tryParse(m['aid']?.toString() ?? '') ?? 0;
    final scy   = _s(m, 'scy', 'auto');
    final network = _s(m, 'net', 'tcp');
    final wsPath  = _s(m, 'path', '/');
    final wsHost  = _s(m, 'host');
    final tls     = _s(m, 'tls');
    final sni     = _s(m, 'sni');
    final fp      = _s(m, 'fp');
    final alpn    = _s(m, 'alpn');

    return VpnConfig(
      id: 'vmess-${DateTime.now().millisecondsSinceEpoch}',
      name: name,
      host: host,
      port: port,
      protocol: 'vmess',
      settings: {
        'uuid': uuid,
        'aid': aid,
        'security': scy,
        'network': network,
        'wsPath': wsPath,
        'wsHost': wsHost,
        'tls': tls,
        'sni': sni,
        'fp': fp,
        'alpn': alpn,
      },
      createdAt: DateTime.now(),
    );
  }

  VpnConfig _parseVless(String uri) {
    // vless://uuid@host:port?params#name
    final u = Uri.parse(uri.replaceFirst('vless://', 'https://'));
    final uuid     = u.userInfo;
    final host     = u.host;
    final port     = u.port == 0 ? 443 : u.port;
    final name     = Uri.decodeComponent(u.fragment.isNotEmpty ? u.fragment : '$host:$port');
    final q        = u.queryParameters;
    final security = q['security'] ?? 'none';
    final network  = q['type'] ?? 'tcp';
    final sni      = q['sni'] ?? q['serverName'] ?? '';
    final pbk      = q['pbk'] ?? '';
    final sid      = q['sid'] ?? '';
    final fp       = q['fp'] ?? '';
    final flow     = q['flow'] ?? '';
    final wsPath   = q['path'] ?? '/';
    final wsHost   = q['host'] ?? '';

    return VpnConfig(
      id: 'vless-${DateTime.now().millisecondsSinceEpoch}',
      name: name,
      host: host,
      port: port,
      protocol: 'vless',
      settings: {
        'uuid': uuid,
        'flow': flow,
        'security': security,
        'network': network,
        'sni': sni,
        'publicKey': pbk,
        'shortId': sid,
        'fp': fp,
        'wsPath': wsPath,
        'wsHost': wsHost,
      },
      createdAt: DateTime.now(),
    );
  }

  VpnConfig _parseSs(String uri) {
    // ss://base64(method:password)@host:port#name
    // or ss://base64(method:password@host:port)#name
    String work = uri.substring('ss://'.length);
    String name = '';
    if (work.contains('#')) {
      final parts = work.split('#');
      name = Uri.decodeComponent(parts.last);
      work = parts.first;
    }
    String host = '';
    int port = 8388;
    String method = 'aes-256-gcm';
    String password = '';

    if (work.contains('@')) {
      final atIdx = work.lastIndexOf('@');
      final credB64 = work.substring(0, atIdx);
      final addr    = work.substring(atIdx + 1);
      final cred    = utf8.decode(base64.decode(base64.normalize(credB64)));
      final colonIdx = cred.indexOf(':');
      method   = cred.substring(0, colonIdx);
      password = cred.substring(colonIdx + 1);
      final addrParts = addr.split(':');
      host = addrParts[0];
      port = int.tryParse(addrParts.elementAtOrNull(1) ?? '8388') ?? 8388;
    } else {
      final decoded = utf8.decode(base64.decode(base64.normalize(work)));
      // method:password@host:port
      final atIdx = decoded.lastIndexOf('@');
      final cred  = decoded.substring(0, atIdx);
      final addr  = decoded.substring(atIdx + 1);
      final colonIdx = cred.indexOf(':');
      method   = cred.substring(0, colonIdx);
      password = cred.substring(colonIdx + 1);
      final addrParts = addr.split(':');
      host = addrParts[0];
      port = int.tryParse(addrParts.elementAtOrNull(1) ?? '8388') ?? 8388;
    }

    return VpnConfig(
      id: 'ss-${DateTime.now().millisecondsSinceEpoch}',
      name: name.isNotEmpty ? name : '$host:$port',
      host: host,
      port: port,
      protocol: 'shadowsocks',
      settings: {'method': method, 'password': password},
      createdAt: DateTime.now(),
    );
  }

  VpnConfig _parseTrojan(String uri) {
    // trojan://password@host:port?params#name
    final u    = Uri.parse(uri.replaceFirst('trojan://', 'https://'));
    final pass = u.userInfo;
    final host = u.host;
    final port = u.port == 0 ? 443 : u.port;
    final name = Uri.decodeComponent(u.fragment.isNotEmpty ? u.fragment : '$host:$port');
    final q    = u.queryParameters;
    final sni  = q['sni'] ?? q['serverName'] ?? host;

    return VpnConfig(
      id: 'trojan-${DateTime.now().millisecondsSinceEpoch}',
      name: name,
      host: host,
      port: port,
      protocol: 'trojan',
      settings: {'password': pass, 'sni': sni},
      createdAt: DateTime.now(),
    );
  }

  void _import() {
    final text = _uriCtrl.text.trim();
    if (text.isEmpty) { _snack('URI girin'); return; }

    // Support multiple lines
    final lines = text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty);
    int added = 0;
    for (final line in lines) {
      final cfg = _parseUri(line);
      if (cfg != null) {
        ref.read(configListProvider.notifier).add(cfg);
        added++;
      }
    }
    if (added > 0) {
      _uriCtrl.clear();
      _snack('$added config eklendi');
      _tabs.animateTo(0);
    } else {
      _snack('Geçersiz URI — vmess:// vless:// ss:// trojan:// desteklenir');
    }
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: AppColors.card,
      duration: const Duration(seconds: 2),
    ));
  }

  // ── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final configs = ref.watch(configListProvider);
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: BackButton(color: AppColors.textSecondary),
        title: const Text('Configler',
            style: TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 16)),
        centerTitle: true,
        bottom: TabBar(
          controller: _tabs,
          tabs: const [Tab(text: 'KAYITLI'), Tab(text: 'EKLE')],
          indicatorColor: AppColors.primary,
          indicatorWeight: 2,
          labelColor: AppColors.primary,
          unselectedLabelColor: AppColors.textHint,
          labelStyle: const TextStyle(
              fontWeight: FontWeight.w700, fontSize: 13, letterSpacing: 1),
          dividerColor: const Color(0xFF222222),
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _SavedTab(configs: configs, selected: _selected,
              onDelete: (id) =>
                  ref.read(configListProvider.notifier).remove(id)),
          _AddTab(ctrl: _uriCtrl, onImport: _import),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SAVED TAB
// ─────────────────────────────────────────────────────────────────────────────

class _SavedTab extends ConsumerWidget {
  final List<VpnConfig> configs;
  final Set<String> selected;
  final void Function(String) onDelete;
  const _SavedTab(
      {required this.configs,
      required this.selected,
      required this.onDelete});

  static const _pc = {
    'vmess':        Color(0xFF4FC3F7),
    'vless':        Color(0xFFCE93D8),
    'trojan':       Color(0xFFEF9A9A),
    'shadowsocks':  Color(0xFF80CBC4),
    'ss':           Color(0xFF80CBC4),
    'wireguard':    Color(0xFFA5D6A7),
    'ssh':          Color(0xFFFFCC80),
    'hysteria2':    AppColors.primary,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (configs.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.folder_off_outlined,
                size: 52, color: AppColors.textHint),
            SizedBox(height: 12),
            Text('Henüz config yok',
                style: TextStyle(
                    color: AppColors.textHint, fontSize: 14)),
            SizedBox(height: 6),
            Text('EKLE sekmesine vmess/vless/ss URI yapıştır',
                style: TextStyle(
                    color: AppColors.textHint, fontSize: 12)),
          ],
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: configs.length,
      separatorBuilder: (_, __) =>
          const Divider(height: 1, color: Color(0xFF1A1A1A)),
      itemBuilder: (ctx, i) {
        final cfg = configs[i];
        final pc = _pc[cfg.protocol.toLowerCase()] ?? AppColors.textSecondary;
        return Dismissible(
          key: Key(cfg.id),
          direction: DismissDirection.endToStart,
          onDismissed: (_) => onDelete(cfg.id),
          background: Container(
            color: Colors.red.withAlpha(40),
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 20),
            child: const Icon(Icons.delete_rounded,
                color: Colors.red, size: 20),
          ),
          child: ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            leading: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: pc.withAlpha(20),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Center(
                child: Text(
                  cfg.protocol.length > 4
                      ? cfg.protocol.substring(0, 4).toUpperCase()
                      : cfg.protocol.toUpperCase(),
                  style: TextStyle(
                      color: pc,
                      fontSize: 11,
                      fontWeight: FontWeight.w800),
                ),
              ),
            ),
            title: Text(cfg.name,
                style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w500),
                overflow: TextOverflow.ellipsis),
            subtitle: Text('${cfg.host}:${cfg.port}',
                style: const TextStyle(
                    color: AppColors.textHint, fontSize: 11)),
            trailing: IconButton(
              icon: Icon(
                cfg.isFavorite
                    ? Icons.star_rounded
                    : Icons.star_border_rounded,
                color: cfg.isFavorite
                    ? AppColors.primary
                    : AppColors.textHint,
                size: 20,
              ),
              onPressed: () => ref
                  .read(configListProvider.notifier)
                  .update(cfg.copyWith(isFavorite: !cfg.isFavorite)),
            ),
          ),
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// ADD TAB
// ─────────────────────────────────────────────────────────────────────────────

class _AddTab extends StatelessWidget {
  final TextEditingController ctrl;
  final VoidCallback onImport;
  const _AddTab({required this.ctrl, required this.onImport});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('URI / LINK',
              style: TextStyle(
                  color: AppColors.textHint,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.5)),
          const SizedBox(height: 8),
          TextField(
            controller: ctrl,
            style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 13,
                fontFamily: 'monospace'),
            maxLines: 8,
            minLines: 4,
            decoration: InputDecoration(
              hintText:
                  'vmess://...\nvless://...\nss://...\ntrojan://...',
              hintStyle: const TextStyle(
                  color: AppColors.textHint, fontSize: 12),
              filled: true,
              fillColor: AppColors.card,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(4),
                borderSide: const BorderSide(color: Color(0xFF2A2A2A)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(4),
                borderSide: const BorderSide(color: Color(0xFF2A2A2A)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(4),
                borderSide: const BorderSide(
                    color: AppColors.primary, width: 1.5),
              ),
              contentPadding: const EdgeInsets.all(12),
              suffixIcon: IconButton(
                icon: const Icon(Icons.paste_rounded,
                    color: AppColors.textHint, size: 18),
                onPressed: () async {
                  final data =
                      await Clipboard.getData(Clipboard.kTextPlain);
                  if (data?.text != null) {
                    ctrl.text = data!.text!;
                  }
                },
                tooltip: 'Yapıştır',
              ),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: OutlinedButton.icon(
              onPressed: onImport,
              icon: const Icon(Icons.add_rounded,
                  color: AppColors.primary, size: 18),
              label: const Text('EKLE',
                  style: TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 2)),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(
                    color: AppColors.primary, width: 1.5),
                backgroundColor: Colors.transparent,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(2)),
              ),
            ),
          ),
          const SizedBox(height: 32),
          const Divider(color: Color(0xFF222222)),
          const SizedBox(height: 16),
          const Text('DESTEKLENEN FORMATLAR',
              style: TextStyle(
                  color: AppColors.textHint,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.5)),
          const SizedBox(height: 12),
          _FormatRow('vmess://', 'VMess (Base64 JSON)', const Color(0xFF4FC3F7)),
          _FormatRow('vless://', 'VLESS + Reality / TLS', const Color(0xFFCE93D8)),
          _FormatRow('ss://', 'Shadowsocks', const Color(0xFF80CBC4)),
          _FormatRow('trojan://', 'Trojan', const Color(0xFFEF9A9A)),
          const SizedBox(height: 8),
          const Text(
            'Birden fazla URI ekleyebilirsiniz — her satıra bir tane yazın.',
            style: TextStyle(color: AppColors.textHint, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _FormatRow extends StatelessWidget {
  final String prefix;
  final String desc;
  final Color color;
  const _FormatRow(this.prefix, this.desc, this.color);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: color.withAlpha(20),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(prefix,
                style: TextStyle(
                    color: color,
                    fontSize: 11,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 10),
          Text(desc,
              style: const TextStyle(
                  color: AppColors.textSecondary, fontSize: 12)),
        ],
      ),
    );
  }
}
