import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/demo.dart';
import '../../core/models/vpn_config.dart';
import '../../core/providers/config_list_provider.dart';
import '../../core/providers/connection_provider.dart';
import '../../core/providers/settings_provider.dart';
import '../../core/providers/usage_provider.dart';
import '../../core/services/locked_profiles.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../shared/ui/components.dart';
import '../profiles/profile_tile.dart';
import '../profiles/server_picker.dart';
import 'status_ring.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key, this.demoConnect = false, this.demoSheet});

  /// Screenshot builds only: connect on open to render the connected state.
  final bool demoConnect;
  final String? demoSheet;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  @override
  void initState() {
    super.initState();
    if (kShots && widget.demoSheet == 'servers') {
      WidgetsBinding.instance.addPostFrameCallback((_) => showServerPicker(context));
    }
    if (kShots && widget.demoConnect) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final c = ref.read(selectedConfigProvider);
        if (c != null) ref.read(connectionProvider.notifier).connect(c);
      });
    }
  }

  void _toggle() {
    final cfg = ref.read(selectedConfigProvider);
    final st = ref.read(connectionProvider);
    final auto = ref.read(autoGroupProvider);
    if (auto != null && !st.isConnected && !st.isBusy && cfg != null) {
      ref.read(connectionProvider.notifier).connectBest(auto);
      return;
    }
    if (cfg == null && !st.isConnected) {
      nkToast(context, 'Önce bir profil ekleyin', error: true);
      context.go('/profiles');
      return;
    }
    ref.read(connectionProvider.notifier).toggle(cfg);
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(connectionProvider);
    final cfg = st.activeConfig != null && st.status != ConnectionStatus.disconnected
        ? st.activeConfig
        : ref.watch(selectedConfigProvider);

    final (title, subtitle) = switch (st.status) {
      ConnectionStatus.connected => ('Bağlı', Fmt.duration(st.uptime)),
      ConnectionStatus.connecting => ('Bağlanıyor…', 'Tünel kuruluyor'),
      ConnectionStatus.disconnecting => ('Kesiliyor…', 'Lütfen bekleyin'),
      ConnectionStatus.error => ('Bağlantı hatası', 'Tekrar denemek için dokunun'),
      ConnectionStatus.disconnected => ('Bağlı değil', 'Bağlanmak için dokunun'),
    };

    final (btnLabel, btnStyle, btnIcon) = switch (st.status) {
      ConnectionStatus.connected => ('BAĞLANTIYI KES', NkPillStyle.danger, Icons.stop_rounded),
      ConnectionStatus.connecting => ('İPTAL', NkPillStyle.neutral, null),
      ConnectionStatus.disconnecting => ('KESİLİYOR', NkPillStyle.neutral, null),
      _ => ('BAĞLAN', NkPillStyle.primary, Icons.bolt_rounded),
    };

    final (chipLabel, chipColor) = switch (st.status) {
      ConnectionStatus.connected => ('Korunuyor', NkColors.success),
      ConnectionStatus.connecting || ConnectionStatus.disconnecting => ('Bekleniyor', NkColors.accent),
      ConnectionStatus.error => ('Hata', NkColors.danger),
      ConnectionStatus.disconnected => ('Korunmuyor', NkColors.text3),
    };

    return NkScaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        title: const _Wordmark(),
        actions: [
          _StatusChip(label: chipLabel, color: chipColor),
          const SizedBox(width: NkSpace.sm),
          _RoundIcon(
            icon: Icons.receipt_long_outlined,
            badge: st.status == ConnectionStatus.error,
            onTap: () => context.push('/logs'),
          ),
          const SizedBox(width: NkSpace.lg),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(NkSpace.xl, 0, NkSpace.xl, NkSpace.navClearance),
        children: [
          Center(
            child: StatusRing(
              status: st.status,
              title: title,
              subtitle: subtitle,
              onTap: st.status == ConnectionStatus.disconnecting ? null : _toggle,
            ),
          ),
          if (st.status == ConnectionStatus.error && st.lastError != null)
            Padding(
              padding: const EdgeInsets.only(bottom: NkSpace.sm),
              child: Text(st.lastError!,
                  textAlign: TextAlign.center,
                  style: NkText.caption.copyWith(color: NkColors.dangerHi),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis),
            ),
          const SizedBox(height: NkSpace.sm),
          _ServerCard(
            config: cfg,
            auto: ref.watch(autoGroupProvider) != null,
            onTap: () => showServerPicker(context),
          ),
          const SizedBox(height: NkSpace.md),
          _StatsPanel(state: st),
          const SizedBox(height: NkSpace.lg),
          NkPillButton(
            label: btnLabel,
            icon: btnIcon,
            style: btnStyle,
            busy: st.status == ConnectionStatus.disconnecting,
            onPressed: _toggle,
          ),
          const SizedBox(height: NkSpace.xxl),
          const _QuickSettings(),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label, required this.color});
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: NkMotion.normal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(NkRadius.pill),
        border: Border.all(color: color.withValues(alpha: .35)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: color.withValues(alpha: .8), blurRadius: 8)],
          ),
        ),
        const SizedBox(width: 7),
        Text(label,
            style: TextStyle(
                fontFamily: NkText.family,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: Color.lerp(color, Colors.white, .25))),
      ]),
    );
  }
}

class _RoundIcon extends StatelessWidget {
  const _RoundIcon({required this.icon, required this.onTap, this.badge = false});
  final IconData icon;
  final VoidCallback onTap;
  final bool badge;
  @override
  Widget build(BuildContext context) {
    return NkGlass(
      radius: 14,
      shadow: false,
      onTap: onTap,
      child: SizedBox(
        width: 40,
        height: 40,
        child: Badge(
          isLabelVisible: badge,
          backgroundColor: NkColors.danger,
          smallSize: 8,
          child: Icon(icon, size: 20, color: NkColors.text2),
        ),
      ),
    );
  }
}

class _Wordmark extends StatelessWidget {
  const _Wordmark();
  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontFamily: NkText.family, fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: 2);
    return const Text.rich(TextSpan(children: [
      TextSpan(text: 'NIKO', style: TextStyle(color: NkColors.accent)),
      TextSpan(text: 'RAY', style: TextStyle(color: NkColors.text)),
    ]), style: style);
  }
}

class _ServerCard extends StatelessWidget {
  const _ServerCard({required this.config, required this.onTap, this.auto = false});
  final VpnConfig? config;
  final VoidCallback onTap;
  final bool auto;

  String _mask(String host) {
    final m = RegExp(r'^(\d+)\.(\d+)\.(\d+)\.(\d+)$').firstMatch(host);
    return m == null ? host : '${m[1]}.${m[2]}.•••.${m[4]}';
  }

  @override
  Widget build(BuildContext context) {
    final c = config;
    final (code, fb) = c == null ? ('?', NkColors.text3) : NkFlag.forConfig(c);
    final locked = c != null && LockedProfiles.isLocked(c);
    return NkGlass(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 14, 16, 14),
      child: Row(
        children: [
          NkFlag(code, fallback: fb),
          const SizedBox(width: 13),
          Expanded(
            child: c == null
                ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Profil seçilmedi', style: NkText.bodyStrong),
                    const SizedBox(height: 3),
                    Text('Sunucu seçmek için dokunun', style: NkText.caption),
                  ])
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        if (auto) ...[
                          const NkBadge('OTO', color: NkColors.accent),
                          const SizedBox(width: 6),
                        ],
                        ProtocolBadge(c),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(c.name,
                              style: NkText.bodyStrong.copyWith(fontSize: 15.5),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis),
                        ),
                      ]),
                      const SizedBox(height: 5),
                      Text(
                        locked
                            ? 'Kilitli profil'
                            : [
                                if (c.transportSummary.isNotEmpty) c.transportSummary.toUpperCase(),
                                _mask(c.host),
                              ].join('  ·  '),
                        style: NkText.caption.copyWith(color: NkColors.text3, letterSpacing: .2),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
          ),
          if (c != null) ...[
            const SizedBox(width: 10),
            Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
              NkSignal(ms: c.lastPing),
              const SizedBox(height: 6),
              LatencyLabel(ms: c.lastPing),
            ]),
          ],
          const SizedBox(width: 6),
          const Icon(Icons.chevron_right_rounded, color: NkColors.text3),
        ],
      ),
    );
  }
}

class _StatsPanel extends ConsumerWidget {
  const _StatsPanel({required this.state});
  final NikoConnectionState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = state.isConnected;
    String speed(double v) => on ? Fmt.speed(v) : '0 B/s';
    return Column(
      children: [
        Row(children: [
          Expanded(
            child: _SpeedCard(
              label: 'İndirme',
              icon: Icons.south_rounded,
              color: NkColors.success,
              value: speed(state.downSpeed),
              history: state.downHistory,
            ),
          ),
          const SizedBox(width: NkSpace.md),
          Expanded(
            child: _SpeedCard(
              label: 'Yükleme',
              icon: Icons.north_rounded,
              color: NkColors.info,
              value: speed(state.upSpeed),
              history: state.upHistory,
            ),
          ),
        ]),
        const SizedBox(height: NkSpace.md),
        NkGlass(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: IntrinsicHeight(
            child: Row(children: [
              _MiniStat(
                label: 'Gecikme',
                value: on ? Fmt.latency(state.latency) : '—',
                color: on ? NkColors.latency(state.latency) : NkColors.text,
                onTap: on ? () => ref.read(connectionProvider.notifier).measureLatency() : null,
              ),
              const VerticalDivider(width: 1, color: NkColors.divider),
              _MiniStat(label: 'İndirilen', value: on ? Fmt.bytes(state.downTotal) : '—'),
              const VerticalDivider(width: 1, color: NkColors.divider),
              _MiniStat(label: 'Yüklenen', value: on ? Fmt.bytes(state.upTotal) : '—'),
              const VerticalDivider(width: 1, color: NkColors.divider),
              _MiniStat(
                label: 'Toplam',
                value: Fmt.bytes(kShots ? 12.6e9 : ref.watch(usageProvider.select((u) => u.total))),
                onTap: () => _usageSheet(context, ref),
              ),
            ]),
          ),
        ),
      ],
    );
  }
}

class _SpeedCard extends StatelessWidget {
  const _SpeedCard({
    required this.label,
    required this.icon,
    required this.color,
    required this.value,
    required this.history,
  });
  final String label;
  final IconData icon;
  final Color color;
  final String value;
  final List<double> history;

  @override
  Widget build(BuildContext context) {
    final spots = [for (var i = 0; i < history.length; i++) FlSpot(i.toDouble(), history[i])];
    final parts = value.split(' ');
    return NkGlass(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 6),
            Text(label, style: NkText.caption),
          ]),
          const SizedBox(height: 6),
          Text.rich(
            TextSpan(children: [
              TextSpan(text: parts.first, style: NkText.title.copyWith(fontSize: 22, fontFeatures: NkText.tabular)),
              if (parts.length > 1)
                TextSpan(text: ' ${parts.sublist(1).join(' ')}', style: NkText.caption.copyWith(fontWeight: FontWeight.w700)),
            ]),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 36,
            child: spots.length < 2
                ? Align(
                    alignment: Alignment.bottomCenter,
                    child: Container(
                      height: 2,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [color.withValues(alpha: .0), color.withValues(alpha: .35), color.withValues(alpha: .0)]),
                      ),
                    ),
                  )
                : LineChart(
                    LineChartData(
                      minY: 0,
                      gridData: FlGridData(show: false),
                      titlesData: FlTitlesData(show: false),
                      borderData: FlBorderData(show: false),
                      lineTouchData: LineTouchData(enabled: false),
                      lineBarsData: [
                        LineChartBarData(
                          spots: spots,
                          isCurved: true,
                          curveSmoothness: .35,
                          color: color,
                          barWidth: 2,
                          dotData: FlDotData(show: false),
                          belowBarData: BarAreaData(
                            show: true,
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [color.withValues(alpha: .40), color.withValues(alpha: 0)],
                            ),
                          ),
                        ),
                      ],
                    ),
                    duration: Duration.zero,
                  ),
          ),
        ],
      ),
    );
  }
}

/// Lifetime usage (HTTP Custom "Total usage"): down / up since the last reset.
Future<void> _usageSheet(BuildContext context, WidgetRef ref) async {
  final u = ref.read(usageProvider);
  final reset = await nkConfirm(
    context,
    title: 'Toplam kullanım',
    message: 'İndirilen: ${Fmt.bytes(u.down)}\nYüklenen: ${Fmt.bytes(u.up)}'
        '${u.since == null ? '' : '\n${Fmt.date(u.since!)} tarihinden beri'}',
    confirm: 'Sıfırla',
    destructive: true,
  );
  if (reset) ref.read(usageProvider.notifier).reset();
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value, this.color = NkColors.text, this.onTap});
  final String label;
  final String value;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Column(
          children: [
            Text(value, style: NkText.bodyStrong.copyWith(color: color, fontSize: 15, fontFeatures: NkText.tabular)),
            const SizedBox(height: 3),
            Text(label, style: NkText.caption.copyWith(color: NkColors.text3)),
          ],
        ),
      ),
    );
  }
}

/// Frequently changed options, one tap away (HTTP Custom style checkboxes).
class _QuickSettings extends ConsumerWidget {
  const _QuickSettings();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final conn = ref.watch(connectionProvider);
    final notifier = ref.read(settingsProvider.notifier);

    void changed() {
      if (conn.isConnected) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
            content: const Text('Değişiklik yeniden bağlanınca uygulanır'),
            action: SnackBarAction(
              label: 'Şimdi',
              onPressed: () => ref.read(connectionProvider.notifier).reconnect(),
            ),
          ));
      }
    }

    Widget chip(String label, bool value, ValueChanged<bool> onChanged, IconData icon) => FilterChip(
          avatar: Icon(icon, size: 16, color: value ? NkColors.accent : NkColors.text2),
          showCheckmark: false,
          label: Text(label),
          selected: value,
          onSelected: (v) {
            onChanged(v);
            changed();
          },
          labelStyle: TextStyle(
            color: value ? NkColors.accent : NkColors.text,
            fontWeight: value ? FontWeight.w600 : FontWeight.w500,
            fontSize: 13,
          ),
          side: BorderSide(color: value ? NkColors.accent.withValues(alpha: .5) : NkColors.border),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: NkSpace.xs, bottom: NkSpace.sm),
          child: Text('HIZLI AYARLAR', style: NkText.overline),
        ),
        Wrap(
          spacing: NkSpace.sm,
          runSpacing: NkSpace.sm,
          children: [
            chip('TLS Fragment', s.fragment, (v) => notifier.update((x) => x.copyWith(fragment: v)),
                Icons.call_split_rounded),
            chip('Mux', s.mux, (v) => notifier.update((x) => x.copyWith(mux: v)), Icons.merge_type_rounded),
            chip('Hotspot', s.hotspot, (v) => notifier.update((x) => x.copyWith(hotspot: v)),
                Icons.wifi_tethering_rounded),
            chip('Yerel ağı atla', s.bypassLan, (v) => notifier.update((x) => x.copyWith(bypassLan: v)),
                Icons.lan_outlined),
            ActionChip(
              avatar: const Icon(Icons.apps_rounded, size: 16, color: NkColors.text2),
              label: Text(s.appMode == 'all' ? 'Uygulamalar: tümü' : 'Uygulamalar: ${s.apps.length}'),
              onPressed: () => context.push('/settings/apps'),
            ),
            ActionChip(
              avatar: Icon(Icons.badge_outlined,
                  size: 16, color: s.sniOverride.isEmpty ? NkColors.text2 : NkColors.accent),
              label: Text(s.sniOverride.isEmpty ? 'SNI: profilden' : 'SNI: ${s.sniOverride}'),
              onPressed: () async {
                final v = await nkPrompt(context,
                    title: 'Genel SNI',
                    initial: s.sniOverride,
                    hint: 'ör. www.example.com',
                    helper: 'Boş bırakılırsa profildeki SNI kullanılır');
                if (v != null) {
                  notifier.update((x) => x.copyWith(sniOverride: v));
                  changed();
                }
              },
            ),
          ],
        ),
      ],
    );
  }
}
