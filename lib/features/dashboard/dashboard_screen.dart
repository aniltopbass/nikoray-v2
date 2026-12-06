import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/vpn_config.dart';
import '../../core/providers/config_list_provider.dart';
import '../../core/providers/connection_provider.dart';
import '../../core/providers/sni_provider.dart';
import '../../core/theme/app_theme.dart';

// ─────────────────────────────────────────────────────────────────────────────
// DASHBOARD SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});
  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  bool _usePayload = false;
  bool _enableDns  = true;
  bool _useSsl     = false;
  bool _useUdp     = false;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  void _connect(NikoConnectionState st, List<VpnConfig> configs) {
    final busy = st.status == ConnectionStatus.connecting ||
        st.status == ConnectionStatus.disconnecting;
    if (busy) return;
    if (st.status == ConnectionStatus.connected) {
      ref.read(connectionProvider.notifier).disconnect();
      return;
    }
    var cfg = st.activeConfig ?? (configs.isNotEmpty ? configs.first : null);
    if (cfg == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Önce bir profil seçin'),
        backgroundColor: AppColors.card,
      ));
      return;
    }
    // Apply global SNI override if set
    final sniOverride = ref.read(sniOverrideProvider).trim();
    if (sniOverride.isNotEmpty) {
      cfg = cfg.copyWith(
        settings: {...cfg.settings, 'sni': sniOverride},
      );
    }
    if (st.activeConfig == null) {
      ref.read(connectionProvider.notifier).selectConfig(cfg);
    }
    ref.read(connectionProvider.notifier).connect(cfg);
  }

  void _showServerPicker(NikoConnectionState st, List<VpnConfig> configs) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF111111),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
      ),
      builder: (_) => _PickerSheet(
        configs: configs,
        activeId: st.activeConfig?.id,
        onSelect: (cfg) {
          ref.read(connectionProvider.notifier).selectConfig(cfg);
          Navigator.pop(context);
        },
      ),
    );
  }

  void _handleOverflow(String value, BuildContext ctx) {
    switch (value) {
      case 'sharenet':
        _showSubMenu(ctx, 'Hotspot Paylaşımı', [
          _SubItem('Tether/Hotspot', false, (v) {}),
          _SubItem('Proxy Socket Server', false, (v) {}),
          _SubItem('Paylaşım Logu', false, (v) {}),
        ]);
        break;
      case 'vpnsettings':
        _showSubMenu(ctx, 'VPN Ayarları', [
          _SubItem('VPN Hizmetini Koru', true, (v) {}),
          _SubItem('Veri Sıkıştırma', false, (v) {}),
        ]);
        break;
      case 'utility':
        _showSubMenu(ctx, 'Yardımcı Araçlar', [
          _SubItem('Veri Ping', false, (v) {}),
          _SubItem('Otomatik Ping', false, (v) {}),
          _SubItem('IP Avcısı', false, (v) {}),
          _SubItem('Direkt Proxy', false, (v) {}),
          _SubItem('TLS v1.2 Zorla', false, (v) {}),
          _SubItem('Uyandırma Kilidi', true, (v) {}),
          _SubItem('Otomatik Yeniden Bağlan', true, (v) {}),
        ]);
        break;
      case 'proxified':
        ctx.go('/settings');
        break;
      case 'clear':
        _showConfirmDialog(ctx, 'Config Sıfırla',
            'Tüm ayarlar sıfırlansın mı?', () {
          ref.read(configListProvider.notifier);
          Navigator.pop(ctx);
        });
        break;
      case 'ping':
        _showInputDialog(ctx, 'Ping Testi', 'Hedef (örn. google.com)',
            'www.google.com', 'BAŞLAT', (_) {});
        break;
      case 'timeout':
        _showInputDialog(ctx, 'Zaman Aşımı', 'Süre (saniye)',
            '30', 'UYGULA', (_) {});
        break;
      case 'exit':
        SystemNavigator.pop();
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final st          = ref.watch(connectionProvider);
    final configs     = ref.watch(configListProvider);
    final sniOverride = ref.watch(sniOverrideProvider);
    final connected  = st.status == ConnectionStatus.connected;
    final connecting = st.status == ConnectionStatus.connecting ||
        st.status == ConnectionStatus.disconnecting;
    final activeCfg  =
        st.activeConfig ?? (configs.isNotEmpty ? configs.first : null);

    return Scaffold(
      backgroundColor: AppColors.background,
      // ── Side Drawer (hamburger menu — HC style) ────────────────────────────
      drawer: const _AppDrawer(),
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        leadingWidth: 48,
        leading: Builder(
          builder: (ctx) => IconButton(
            icon: const Icon(Icons.menu_rounded,
                color: AppColors.textPrimary, size: 22),
            onPressed: () => Scaffold.of(ctx).openDrawer(),
            padding: EdgeInsets.zero,
          ),
        ),
        title: RichText(
          text: const TextSpan(children: [
            TextSpan(
              text: 'NIKO',
              style: TextStyle(
                color: AppColors.primary,
                fontWeight: FontWeight.w900,
                fontSize: 18,
                letterSpacing: 1,
              ),
            ),
            TextSpan(
              text: 'RAY',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w900,
                fontSize: 18,
                letterSpacing: 1,
              ),
            ),
          ]),
        ),
        centerTitle: false,
        actions: [
          // Download / import icon
          IconButton(
            icon: const Icon(Icons.download_rounded,
                color: AppColors.textSecondary, size: 20),
            onPressed: () => context.go('/config'),
            tooltip: 'Import',
          ),
          // 3-dot overflow menu (HC style)
          Builder(
            builder: (ctx) => PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert_rounded,
                  color: AppColors.textSecondary, size: 20),
              color: const Color(0xFF1C1C1C),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(4),
              ),
              onSelected: (v) => _handleOverflow(v, ctx),
              itemBuilder: (_) => [
                _popItem('sharenet',  'Hotspot Paylaşımı',   Icons.share_rounded,          arrow: true),
                _popItem('vpnsettings','VPN Ayarları',       Icons.vpn_lock_rounded,        arrow: true),
                _popItem('utility',   'Yardımcı Araçlar',    Icons.build_rounded,           arrow: true),
                const PopupMenuDivider(),
                _popItem('proxified', 'Uygulama Seçimi',     Icons.apps_rounded),
                _popItem('clear',     'Config Sıfırla',      Icons.restart_alt_rounded),
                _popItem('ping',      'Ping Testi',          Icons.network_ping_rounded),
                _popItem('timeout',   'Zaman Aşımı',         Icons.timer_rounded),
                const PopupMenuDivider(),
                _popItem('exit',      'Çıkış',               Icons.exit_to_app_rounded),
              ],
            ),
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          tabs: const [Tab(text: 'VPN'), Tab(text: 'LOG')],
          indicatorColor: AppColors.primary,
          indicatorWeight: 2,
          indicatorSize: TabBarIndicatorSize.tab,
          labelColor: AppColors.primary,
          unselectedLabelColor: AppColors.textHint,
          labelStyle: const TextStyle(
              fontWeight: FontWeight.w700, fontSize: 13, letterSpacing: 1.2),
          unselectedLabelStyle:
              const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
          dividerColor: const Color(0xFF222222),
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _VpnTab(
            st: st,
            configs: configs,
            connected: connected,
            connecting: connecting,
            activeCfg: activeCfg,
            sniOverride: sniOverride,
            usePayload: _usePayload,
            enableDns:  _enableDns,
            useSsl:     _useSsl,
            useUdp:     _useUdp,
            onPayload: (v) => setState(() => _usePayload = v),
            onDns:     (v) => setState(() => _enableDns = v),
            onSsl:     (v) => setState(() => _useSsl = v),
            onUdp:     (v) => setState(() => _useUdp = v),
            onConnect:      () => _connect(st, configs),
            onPickServer:   () => _showServerPicker(st, configs),
            onSelectConfig: (cfg) =>
                ref.read(connectionProvider.notifier).selectConfig(cfg),
            onDeleteConfig: (id) =>
                ref.read(configListProvider.notifier).remove(id),
          ),
          _LogTab(logs: st.logs),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.go('/config'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.black,
        elevation: 2,
        child: const Icon(Icons.add_rounded, size: 26),
      ),
    );
  }

  PopupMenuItem<String> _popItem(String value, String label, IconData icon,
      {bool arrow = false}) {
    return PopupMenuItem<String>(
      value: value,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 17, color: AppColors.textSecondary),
          const SizedBox(width: 12),
          Expanded(
            child: Text(label,
                style: const TextStyle(
                    color: AppColors.textPrimary, fontSize: 14)),
          ),
          if (arrow)
            const Icon(Icons.arrow_right_rounded,
                size: 18, color: AppColors.textHint),
        ],
      ),
    );
  }

  void _showSubMenu(BuildContext ctx, String title, List<_SubItem> items) {
    showDialog(
      context: ctx,
      builder: (_) => _SubMenuDialog(title: title, items: items),
    );
  }

  void _showConfirmDialog(
      BuildContext ctx, String title, String msg, VoidCallback onOk) {
    showDialog(
      context: ctx,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A1A),
        title: Text(title,
            style: const TextStyle(
                color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
        content: Text(msg,
            style: const TextStyle(color: AppColors.textSecondary)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('İPTAL',
                style: TextStyle(color: AppColors.textHint)),
          ),
          TextButton(
            onPressed: onOk,
            child: const Text('TAMAM',
                style: TextStyle(color: AppColors.primary)),
          ),
        ],
      ),
    );
  }

  void _showInputDialog(BuildContext ctx, String title, String hint,
      String defaultVal, String btnLabel, void Function(String) onApply) {
    final ctrl = TextEditingController(text: defaultVal);
    showDialog(
      context: ctx,
      builder: (_) => _InputDialog(
        title: title,
        hint: hint,
        controller: ctrl,
        btnLabel: btnLabel,
        onApply: () {
          onApply(ctrl.text);
          Navigator.pop(ctx);
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// APP DRAWER  (HC side-menu style)
// ─────────────────────────────────────────────────────────────────────────────

class _AppDrawer extends ConsumerWidget {
  const _AppDrawer();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Drawer(
      backgroundColor: const Color(0xFF0D0D0D),
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          // ── Header (logo + name + version) ────────────────────────────────
          Container(
            color: const Color(0xFF111111),
            padding: EdgeInsets.only(
              top: MediaQuery.of(context).padding.top + 16,
              left: 16,
              right: 16,
              bottom: 16,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Hexagonal-ish logo (N)
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Center(
                    child: Text('N',
                        style: TextStyle(
                            color: Colors.black,
                            fontSize: 32,
                            fontWeight: FontWeight.w900)),
                  ),
                ),
                const SizedBox(height: 12),
                const Text('NikoRay',
                    style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                const Text('2025 © NikoRay Team',
                    style: TextStyle(
                        color: AppColors.textHint, fontSize: 12)),
                const Text('v1.0.0 (build 1)',
                    style: TextStyle(
                        color: AppColors.textHint, fontSize: 12)),
              ],
            ),
          ),

          // ── Quick Setup ────────────────────────────────────────────────────
          _DrawerItem(
            icon: Icons.settings_applications_rounded,
            label: 'Hızlı Kurulum',
            onTap: () {
              Navigator.pop(context);
              context.go('/config');
            },
          ),

          // ── ARAÇLAR ───────────────────────────────────────────────────────
          const _DrawerSection('Araçlar'),
          _DrawerItem(
            icon: Icons.code_rounded,
            label: 'Payload Düzenleyici',
            onTap: () {
              Navigator.pop(context);
              context.go('/payload');
            },
          ),
          _DrawerItem(
            icon: Icons.security_rounded,
            label: 'SNI Ayarları',
            onTap: () {
              Navigator.pop(context);
              _showSniDialog(context, ref);
            },
          ),

          // ── BAĞLANTI ──────────────────────────────────────────────────────
          const _DrawerSection('Bağlantı'),
          _DrawerItem(
            icon: Icons.vpn_key_rounded,
            label: 'V2Ray / VLESS Ayarları',
            onTap: () {
              Navigator.pop(context);
              context.go('/protocols');
            },
          ),
          _DrawerItem(
            icon: Icons.router_rounded,
            label: 'VPN Ayarları',
            onTap: () {
              Navigator.pop(context);
              context.go('/settings');
            },
          ),

          // ── YARDIMCI ──────────────────────────────────────────────────────
          const _DrawerSection('Yardımcı'),
          _DrawerItem(
            icon: Icons.dns_rounded,
            label: 'DNS Custom',
            onTap: () {
              Navigator.pop(context);
              context.go('/dns');
            },
          ),
          _DrawerItem(
            icon: Icons.network_check_rounded,
            label: 'Bağlantı Testi',
            onTap: () {
              Navigator.pop(context);
              context.go('/checker');
            },
          ),
          _DrawerItem(
            icon: Icons.search_rounded,
            label: 'Mobil IP',
            onTap: () {
              Navigator.pop(context);
              context.go('/iphunter');
            },
          ),
          _DrawerItem(
            icon: Icons.fingerprint_rounded,
            label: 'HWID',
            onTap: () {
              Navigator.pop(context);
              _showHwidDialog(context);
            },
          ),
          _DrawerItem(
            icon: Icons.battery_saver_rounded,
            label: 'Pil Optimizasyonu',
            onTap: () => Navigator.pop(context),
          ),
          _DrawerItem(
            icon: Icons.info_outline_rounded,
            label: 'Hakkında',
            onTap: () {
              Navigator.pop(context);
              context.go('/about');
            },
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  void _showSniDialog(BuildContext context, WidgetRef ref) {
    final current = ref.read(sniOverrideProvider);
    final ctrl = TextEditingController(text: current);
    showDialog(
      context: context,
      builder: (ctx) => _SniDialog(
        controller: ctrl,
        onApply: (value) {
          ref.read(sniOverrideProvider.notifier).state = value.trim();
          Navigator.pop(ctx);
          if (value.trim().isNotEmpty) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text('SNI ayarlandı: ${value.trim()}'),
              backgroundColor: AppColors.card,
              duration: const Duration(seconds: 2),
            ));
          }
        },
        onClear: () {
          ref.read(sniOverrideProvider.notifier).state = '';
          Navigator.pop(ctx);
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('SNI override temizlendi — config SNI kullanılacak'),
            backgroundColor: AppColors.card,
            duration: const Duration(seconds: 2),
          ));
        },
      ),
    );
  }

  void _showHwidDialog(BuildContext context) {
    const hwid = '83588442607f117ae0e5e2ca71f9204c';
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A1A),
        title: const Text('HWID',
            style: TextStyle(
                color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
        content: SelectableText(hwid,
            style: const TextStyle(
                color: AppColors.textSecondary,
                fontFamily: 'monospace',
                fontSize: 13)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('KAPAT',
                style: TextStyle(color: AppColors.textHint)),
          ),
          TextButton(
            onPressed: () {
              Clipboard.setData(const ClipboardData(text: hwid));
              Navigator.pop(context);
            },
            child: const Text('KOPYALA',
                style: TextStyle(color: AppColors.primary)),
          ),
        ],
      ),
    );
  }

}

class _DrawerSection extends StatelessWidget {
  final String label;
  const _DrawerSection(this.label);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      child: Text(
        label,
        style: const TextStyle(
          color: AppColors.textHint,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 1,
        ),
      ),
    );
  }
}

class _DrawerItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _DrawerItem(
      {required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      horizontalTitleGap: 12,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      leading: Icon(icon, size: 20, color: AppColors.textSecondary),
      title: Text(label,
          style: const TextStyle(color: AppColors.textPrimary, fontSize: 14)),
      onTap: onTap,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// VPN TAB
// ─────────────────────────────────────────────────────────────────────────────

class _VpnTab extends StatelessWidget {
  final NikoConnectionState st;
  final List<VpnConfig> configs;
  final bool connected;
  final bool connecting;
  final VpnConfig? activeCfg;
  final String sniOverride;
  final bool usePayload;
  final bool enableDns;
  final bool useSsl;
  final bool useUdp;
  final ValueChanged<bool> onPayload;
  final ValueChanged<bool> onDns;
  final ValueChanged<bool> onSsl;
  final ValueChanged<bool> onUdp;
  final VoidCallback onConnect;
  final VoidCallback onPickServer;
  final void Function(VpnConfig) onSelectConfig;
  final void Function(String) onDeleteConfig;

  const _VpnTab({
    required this.st,
    required this.configs,
    required this.connected,
    required this.connecting,
    required this.activeCfg,
    required this.sniOverride,
    required this.usePayload,
    required this.enableDns,
    required this.useSsl,
    required this.useUdp,
    required this.onPayload,
    required this.onDns,
    required this.onSsl,
    required this.onUdp,
    required this.onConnect,
    required this.onPickServer,
    required this.onSelectConfig,
    required this.onDeleteConfig,
  });

  static String _fmtTime(Duration d) {
    final h = d.inHours.toString().padLeft(2, '0');
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  static String _fmtSpeed(double kbs) {
    if (kbs >= 1024) return '${(kbs / 1024).toStringAsFixed(1)} Mbps';
    return '${kbs.toStringAsFixed(0)} KB/s';
  }

  @override
  Widget build(BuildContext context) {
    final btnColor = connected ? AppColors.connected : AppColors.primary;
    final statusText = connected
        ? 'Bağlantı kuruldu'
        : connecting
            ? (st.status == ConnectionStatus.disconnecting
                ? 'Kesiliyor...'
                : 'Bağlanıyor...')
            : 'No process running';
    final statusColor = connected
        ? AppColors.connected
        : connecting
            ? AppColors.primary
            : AppColors.textHint;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Server field (HC-style underline input) ──────────────────────
          GestureDetector(
            onTap: connected ? null : onPickServer,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        activeCfg != null
                            ? '${activeCfg!.host}:${activeCfg!.port} — ${activeCfg!.name}'
                            : 'host:port@sunucu_adi',
                        style: TextStyle(
                          color: activeCfg != null
                              ? AppColors.textPrimary
                              : AppColors.textHint,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    if (!connected)
                      const Icon(Icons.unfold_more_rounded,
                          size: 16, color: AppColors.textHint),
                  ],
                ),
                const SizedBox(height: 6),
                Container(height: 1, color: const Color(0xFF303030)),
              ],
            ),
          ),

          // ── SNI override göstergesi ──────────────────────────────────────
          if (sniOverride.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  const Icon(Icons.security_rounded,
                      size: 12, color: AppColors.primary),
                  const SizedBox(width: 6),
                  const Text('SNI: ',
                      style: TextStyle(
                          color: AppColors.textHint,
                          fontSize: 11,
                          fontWeight: FontWeight.w600)),
                  Expanded(
                    child: Text(sniOverride,
                        style: const TextStyle(
                            color: AppColors.primary,
                            fontSize: 11,
                            fontFamily: 'monospace'),
                        overflow: TextOverflow.ellipsis),
                  ),
                ],
              ),
            ),

          const SizedBox(height: 18),

          // ── Checkboxes (exactly HC layout) ──────────────────────────────
          _CheckRow(
            left:  _CheckItem(label: 'Use Payload', value: usePayload, onChange: onPayload),
            right: _CheckItem(label: 'SSL',         value: useSsl,     onChange: onSsl),
          ),
          _CheckRow(
            left:  _CheckItem(label: 'Enable DNS',  value: enableDns,  onChange: onDns),
            right: _CheckItem(label: 'UDP Custom',  value: useUdp,     onChange: onUdp),
          ),

          const SizedBox(height: 18),

          // ── CONNECT / KES button ─────────────────────────────────────────
          SizedBox(
            width: double.infinity,
            height: 50,
            child: OutlinedButton(
              onPressed: connecting ? null : onConnect,
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: btnColor, width: 1.5),
                backgroundColor: Colors.transparent,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(2)),
                padding: EdgeInsets.zero,
              ),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: connecting
                    ? Row(
                        key: const ValueKey('busy'),
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 13,
                            height: 13,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.primary.withAlpha(180),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            connected ? 'KESİLİYOR' : 'BAĞLANIYOR',
                            style: TextStyle(
                              color: AppColors.primary.withAlpha(180),
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 2,
                            ),
                          ),
                        ],
                      )
                    : Text(
                        connected ? 'KES' : 'BAĞLAN',
                        key: ValueKey(connected),
                        style: TextStyle(
                          color: btnColor,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 3,
                        ),
                      ),
              ),
            ),
          ),

          const SizedBox(height: 16),

          // ── STATUS CONNECTION ────────────────────────────────────────────
          const Text('STATUS CONNECTION:',
              style: TextStyle(
                  color: AppColors.textHint,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.5)),
          const SizedBox(height: 4),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: Text(statusText,
                key: ValueKey(st.status),
                style: TextStyle(color: statusColor, fontSize: 13)),
          ),
          if (connected) ...[
            const SizedBox(height: 8),
            Row(children: [
              Text(_fmtTime(st.uptime),
                  style: const TextStyle(
                      color: AppColors.primary,
                      fontSize: 13,
                      fontFamily: 'monospace',
                      letterSpacing: 1.5)),
              const SizedBox(width: 16),
              Text('↑ ${_fmtSpeed(st.uploadSpeed)}',
                  style: const TextStyle(
                      color: AppColors.textSecondary, fontSize: 12)),
              const SizedBox(width: 10),
              Text('↓ ${_fmtSpeed(st.downloadSpeed)}',
                  style: const TextStyle(
                      color: AppColors.textSecondary, fontSize: 12)),
            ]),
          ],

          const SizedBox(height: 20),
          const Divider(color: Color(0xFF222222), height: 1),
          const SizedBox(height: 10),

          // ── KAYITLI PROFİLLER ────────────────────────────────────────────
          Row(children: [
            const Text('KAYITLI PROFİLLER',
                style: TextStyle(
                    color: AppColors.textHint,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.5)),
            const SizedBox(width: 8),
            Expanded(
                child: Container(height: 1, color: const Color(0xFF222222))),
          ]),
          const SizedBox(height: 8),

          ...configs.map((cfg) => _ProfileRow(
                config: cfg,
                isActive: cfg.id == st.activeConfig?.id,
                isConnected: connected && cfg.id == st.activeConfig?.id,
                ping: (connected && cfg.id == st.activeConfig?.id)
                    ? st.ping
                    : 0,
                onTap: () {
                  if (!connected) onSelectConfig(cfg);
                },
                onDelete: () => onDeleteConfig(cfg.id),
              )),

          if (configs.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('Profil yok — + ile ekleyin',
                  style: TextStyle(color: AppColors.textHint, fontSize: 13)),
            ),

          const SizedBox(height: 100),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// LOG TAB
// ─────────────────────────────────────────────────────────────────────────────

class _LogTab extends StatelessWidget {
  final List<String> logs;
  const _LogTab({required this.logs});

  @override
  Widget build(BuildContext context) {
    if (logs.isEmpty) {
      return const Center(
        child: Text('Henüz log yok',
            style: TextStyle(color: AppColors.textHint, fontSize: 13)),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: logs.length,
      itemBuilder: (_, i) => Text(logs[i],
          style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 11,
              fontFamily: 'monospace',
              height: 1.6)),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// CHECKBOXES (HC layout)
// ─────────────────────────────────────────────────────────────────────────────

class _CheckRow extends StatelessWidget {
  final _CheckItem left;
  final _CheckItem right;
  const _CheckRow({required this.left, required this.right});
  @override
  Widget build(BuildContext context) =>
      Row(children: [Expanded(child: left), Expanded(child: right)]);
}

class _CheckItem extends StatelessWidget {
  final String label;
  final bool value;
  final ValueChanged<bool> onChange;
  const _CheckItem(
      {required this.label, required this.value, required this.onChange});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => onChange(!value),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 24,
            height: 28,
            child: Checkbox(
              value: value,
              onChanged: (v) => onChange(v ?? false),
              activeColor: AppColors.primary,
              checkColor: Colors.black,
              side: const BorderSide(color: Color(0xFF444444), width: 1.5),
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
            ),
          ),
          const SizedBox(width: 6),
          Text(label,
              style: const TextStyle(
                  color: AppColors.textPrimary, fontSize: 13)),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SERVER PICKER SHEET
// ─────────────────────────────────────────────────────────────────────────────

class _PickerSheet extends StatelessWidget {
  final List<VpnConfig> configs;
  final String? activeId;
  final void Function(VpnConfig) onSelect;
  const _PickerSheet(
      {required this.configs, required this.activeId, required this.onSelect});

  static Color _pc(String p) {
    switch (p.toLowerCase()) {
      case 'vmess':       return const Color(0xFF4FC3F7);
      case 'vless':       return const Color(0xFFCE93D8);
      case 'trojan':      return const Color(0xFFEF9A9A);
      case 'shadowsocks': return const Color(0xFF80CBC4);
      case 'ss':          return const Color(0xFF80CBC4);
      case 'wireguard':   return const Color(0xFFA5D6A7);
      case 'ssh':         return const Color(0xFFFFCC80);
      case 'hysteria2':   return AppColors.primary;
      default:            return AppColors.textSecondary;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 10),
        Container(
            width: 32,
            height: 3,
            decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2))),
        const SizedBox(height: 12),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text('SUNUCU SEÇ',
                style: TextStyle(
                    color: AppColors.textHint,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 2)),
          ),
        ),
        ...configs.map((cfg) {
          final active = cfg.id == activeId;
          final pc = _pc(cfg.protocol);
          return InkWell(
            onTap: () => onSelect(cfg),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(cfg.name,
                            style: TextStyle(
                                color: active
                                    ? AppColors.primary
                                    : AppColors.textPrimary,
                                fontSize: 14,
                                fontWeight: active
                                    ? FontWeight.w700
                                    : FontWeight.w400)),
                        Text('${cfg.host}:${cfg.port}',
                            style: const TextStyle(
                                color: AppColors.textHint, fontSize: 11)),
                      ],
                    ),
                  ),
                  Text(cfg.protocol.toUpperCase(),
                      style: TextStyle(
                          color: pc,
                          fontSize: 11,
                          fontWeight: FontWeight.w700)),
                  if (active) ...[
                    const SizedBox(width: 8),
                    const Icon(Icons.check_rounded,
                        size: 16, color: AppColors.primary),
                  ],
                ],
              ),
            ),
          );
        }),
        const SizedBox(height: 16),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PROFILE ROW
// ─────────────────────────────────────────────────────────────────────────────

class _ProfileRow extends StatelessWidget {
  final VpnConfig config;
  final bool isActive;
  final bool isConnected;
  final int ping;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _ProfileRow({
    required this.config,
    required this.isActive,
    required this.isConnected,
    required this.ping,
    required this.onTap,
    required this.onDelete,
  });

  static const _colors = {
    'vmess':        Color(0xFF4FC3F7),
    'vless':        Color(0xFFCE93D8),
    'trojan':       Color(0xFFEF9A9A),
    'shadowsocks':  Color(0xFF80CBC4),
    'ss':           Color(0xFF80CBC4),
    'wireguard':    Color(0xFFA5D6A7),
    'ssh':          Color(0xFFFFCC80),
    'hysteria2':    AppColors.primary,
  };

  Color get _c =>
      _colors[config.protocol.toLowerCase()] ?? AppColors.textSecondary;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            onLongPress: isConnected ? null : onDelete,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 11),
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 3,
                    height: 30,
                    margin: const EdgeInsets.only(right: 10),
                    decoration: BoxDecoration(
                      color:
                          isActive ? AppColors.primary : Colors.transparent,
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(config.name,
                            style: TextStyle(
                                color: isActive
                                    ? AppColors.primary
                                    : AppColors.textPrimary,
                                fontSize: 13,
                                fontWeight: isActive
                                    ? FontWeight.w700
                                    : FontWeight.w400),
                            overflow: TextOverflow.ellipsis),
                        Text('${config.host}:${config.port}',
                            style: const TextStyle(
                                color: AppColors.textHint, fontSize: 11),
                            overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                  Text(config.protocol.toUpperCase(),
                      style: TextStyle(
                          color: _c,
                          fontSize: 11,
                          fontWeight: FontWeight.w600)),
                  if (isConnected && ping > 0) ...[
                    const SizedBox(width: 10),
                    Text('${ping}ms',
                        style: const TextStyle(
                            color: AppColors.connected, fontSize: 11)),
                  ],
                ],
              ),
            ),
          ),
        ),
        const Divider(height: 1, color: Color(0xFF1E1E1E)),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SHARED DIALOGS (HC style)
// ─────────────────────────────────────────────────────────────────────────────

class _InputDialog extends StatelessWidget {
  final String title;
  final String hint;
  final TextEditingController controller;
  final String btnLabel;
  final VoidCallback onApply;

  const _InputDialog({
    required this.title,
    required this.hint,
    required this.controller,
    required this.btnLabel,
    required this.onApply,
  });

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFF1A1A1A),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(title,
                      style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700)),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded,
                      color: AppColors.textHint, size: 20),
                  onPressed: () => Navigator.pop(context),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
            const Divider(color: Color(0xFF333333), height: 20),
            TextField(
              controller: controller,
              style: const TextStyle(
                  color: AppColors.textPrimary, fontSize: 14),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: const TextStyle(
                    color: AppColors.textHint, fontSize: 13),
                enabledBorder: const UnderlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF444444))),
                focusedBorder: const UnderlineInputBorder(
                    borderSide:
                        BorderSide(color: AppColors.primary, width: 1.5)),
                contentPadding:
                    const EdgeInsets.symmetric(vertical: 8),
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: OutlinedButton(
                onPressed: onApply,
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: AppColors.primary, width: 1.5),
                  backgroundColor: AppColors.primary,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(2)),
                ),
                child: Text(btnLabel,
                    style: const TextStyle(
                        color: Colors.black,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SNI DIALOG  — reads current override, saves on apply, clear resets to config SNI
// ─────────────────────────────────────────────────────────────────────────────

class _SniDialog extends StatelessWidget {
  final TextEditingController controller;
  final void Function(String) onApply;
  final VoidCallback onClear;
  const _SniDialog(
      {required this.controller,
      required this.onApply,
      required this.onClear});

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFF1A1A1A),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header ──────────────────────────────────────────────────
            Row(
              children: [
                const Icon(Icons.security_rounded,
                    color: AppColors.primary, size: 18),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text('SNI Ayarları',
                      style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700)),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded,
                      color: AppColors.textHint, size: 20),
                  onPressed: () => Navigator.pop(context),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
            const Divider(color: Color(0xFF333333), height: 20),

            // ── Input ────────────────────────────────────────────────────
            const Text('Server Name Indication',
                style: TextStyle(
                    color: AppColors.textHint,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1)),
            const SizedBox(height: 8),
            TextField(
              controller: controller,
              style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 14,
                  fontFamily: 'monospace'),
              autofocus: true,
              decoration: InputDecoration(
                hintText: 'örn: ios.chat.openai.com',
                hintStyle: const TextStyle(
                    color: AppColors.textHint, fontSize: 13),
                enabledBorder: const UnderlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF444444))),
                focusedBorder: const UnderlineInputBorder(
                    borderSide:
                        BorderSide(color: AppColors.primary, width: 1.5)),
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.clear_rounded,
                      size: 16, color: AppColors.textHint),
                  onPressed: () => controller.clear(),
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Bu değer, seçili config\'in SNI ayarını geçersiz kılar.',
              style: TextStyle(color: AppColors.textHint, fontSize: 11),
            ),
            const SizedBox(height: 20),

            // ── Buttons ──────────────────────────────────────────────────
            Row(
              children: [
                // TEMİZLE — config SNI'sine geri dön
                Expanded(
                  child: OutlinedButton(
                    onPressed: onClear,
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(
                          color: Color(0xFF444444), width: 1),
                      backgroundColor: Colors.transparent,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(2)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    child: const Text('TEMİZLE',
                        style: TextStyle(
                            color: AppColors.textHint,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1)),
                  ),
                ),
                const SizedBox(width: 10),
                // UYGULA — save SNI
                Expanded(
                  flex: 2,
                  child: OutlinedButton(
                    onPressed: () => onApply(controller.text),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(
                          color: AppColors.primary, width: 1.5),
                      backgroundColor: AppColors.primary,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(2)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    child: const Text('UYGULA',
                        style: TextStyle(
                            color: Colors.black,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Submenu helper types ─────────────────────────────────────────────────────

class _SubItem {
  final String label;
  final bool value;
  final ValueChanged<bool> onChange;
  _SubItem(this.label, this.value, this.onChange);
}

class _SubMenuDialog extends StatefulWidget {
  final String title;
  final List<_SubItem> items;
  const _SubMenuDialog({required this.title, required this.items});
  @override
  State<_SubMenuDialog> createState() => _SubMenuDialogState();
}

class _SubMenuDialogState extends State<_SubMenuDialog> {
  late final List<bool> _vals;

  @override
  void initState() {
    super.initState();
    _vals = widget.items.map((i) => i.value).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFF1A1A1A),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(widget.title,
                      style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700)),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded,
                      color: AppColors.textHint, size: 20),
                  onPressed: () => Navigator.pop(context),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
            const Divider(color: Color(0xFF333333), height: 20),
            ...List.generate(widget.items.length, (i) {
              return GestureDetector(
                onTap: () {
                  setState(() => _vals[i] = !_vals[i]);
                  widget.items[i].onChange(_vals[i]);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 24,
                        height: 24,
                        child: Checkbox(
                          value: _vals[i],
                          onChanged: (v) {
                            setState(() => _vals[i] = v ?? false);
                            widget.items[i].onChange(_vals[i]);
                          },
                          activeColor: AppColors.primary,
                          checkColor: Colors.black,
                          side: const BorderSide(
                              color: Color(0xFF444444), width: 1.5),
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(widget.items[i].label,
                          style: const TextStyle(
                              color: AppColors.textPrimary, fontSize: 14)),
                    ],
                  ),
                ),
              );
            }),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
