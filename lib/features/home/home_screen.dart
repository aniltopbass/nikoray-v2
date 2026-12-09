import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/demo.dart';
import '../../core/models/vpn_config.dart';
import '../../core/providers/config_list_provider.dart';
import '../../core/providers/connection_provider.dart';
import '../../core/providers/settings_provider.dart';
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

    return Scaffold(
      appBar: AppBar(
        title: const _Wordmark(),
        actions: [
          IconButton(
            tooltip: 'Günlük',
            onPressed: () => context.push('/logs'),
            icon: Badge(
              isLabelVisible: st.status == ConnectionStatus.error,
              backgroundColor: NkColors.danger,
              smallSize: 8,
              child: const Icon(Icons.receipt_long_outlined),
            ),
          ),
          const SizedBox(width: NkSpace.xs),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(NkSpace.lg, NkSpace.sm, NkSpace.lg, NkSpace.xxl),
        children: [
          Center(
            child: StatusRing(
              status: st.status,
              title: title,
              subtitle: subtitle,
              onTap: st.status == ConnectionStatus.disconnecting ? null : _toggle,
            ),
          ),
          if (st.status == ConnectionStatus.error && st.lastError != null) ...[
            const SizedBox(height: NkSpace.md),
            Text(st.lastError!,
                textAlign: TextAlign.center,
                style: NkText.caption.copyWith(color: NkColors.danger),
                maxLines: 2,
                overflow: TextOverflow.ellipsis),
          ],
          const SizedBox(height: NkSpace.xl),
          _ServerCard(
            config: cfg,
            auto: ref.watch(autoGroupProvider) != null,
            onTap: () => showServerPicker(context),
          ),
          const SizedBox(height: NkSpace.md),
          NkPillButton(
            label: btnLabel,
            icon: btnIcon,
            style: btnStyle,
            busy: st.status == ConnectionStatus.disconnecting,
            onPressed: _toggle,
          ),
          const SizedBox(height: NkSpace.xl),
          _StatsPanel(state: st),
          const SizedBox(height: NkSpace.xl),
          const _QuickSettings(),
        ],
      ),
    );
  }
}

class _Wordmark extends StatelessWidget {
  const _Wordmark();
  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: 1.5);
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

  @override
  Widget build(BuildContext context) {
    final c = config;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(NkSpace.lg),
          child: Row(
            children: [
              NkIconBox(Icons.dns_rounded, color: c?.info.color ?? NkColors.text3, size: 40),
              const SizedBox(width: NkSpace.md + 2),
              Expanded(
                child: c == null
                    ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Profil seçilmedi', style: NkText.bodyStrong),
                        const SizedBox(height: 2),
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
                            const SizedBox(width: NkSpace.sm),
                            Expanded(
                              child: Text(auto ? 'En hızlı · ${c.name}' : c.name,
                                  style: NkText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                            ),
                          ]),
                          const SizedBox(height: 6),
                          Text(
                            LockedProfiles.isLocked(c)
                                ? 'Kilitli profil'
                                : [c.host, if (c.transportSummary.isNotEmpty) c.transportSummary].join('  ·  '),
                            style: NkText.caption.copyWith(color: NkColors.text3),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
              ),
              if (c != null) ...[
                const SizedBox(width: NkSpace.sm),
                LatencyLabel(ms: c.lastPing),
              ],
              const SizedBox(width: NkSpace.xs),
              const Icon(Icons.unfold_more_rounded, color: NkColors.text3),
            ],
          ),
        ),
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
    return Column(
      children: [
        Row(children: [
          Expanded(
            child: _SpeedCard(
              label: 'İndirme',
              icon: Icons.south_rounded,
              color: NkColors.success,
              value: on ? Fmt.speed(state.downSpeed) : '0 B/s',
              history: state.downHistory,
            ),
          ),
          const SizedBox(width: NkSpace.md),
          Expanded(
            child: _SpeedCard(
              label: 'Yükleme',
              icon: Icons.north_rounded,
              color: NkColors.info,
              value: on ? Fmt.speed(state.upSpeed) : '0 B/s',
              history: state.upHistory,
            ),
          ),
        ]),
        const SizedBox(height: NkSpace.md),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: NkSpace.md + 2),
            child: IntrinsicHeight(
              child: Row(children: [
                _MiniStat(
                  label: 'Gecikme',
                  value: on ? Fmt.latency(state.latency) : '—',
                  color: on ? NkColors.latency(state.latency) : NkColors.text,
                  onTap: on ? () => ref.read(connectionProvider.notifier).measureLatency() : null,
                ),
                const VerticalDivider(width: 1),
                _MiniStat(label: 'İndirilen', value: on ? Fmt.bytes(state.downTotal) : '—'),
                const VerticalDivider(width: 1),
                _MiniStat(label: 'Yüklenen', value: on ? Fmt.bytes(state.upTotal) : '—'),
              ]),
            ),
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(NkSpace.md + 2, NkSpace.md, NkSpace.md + 2, NkSpace.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 6),
              Text(label, style: NkText.caption),
            ]),
            const SizedBox(height: 6),
            Text(value, style: NkText.heading.copyWith(fontSize: 18)),
            const SizedBox(height: NkSpace.sm),
            SizedBox(
              height: 34,
              child: spots.length < 2
                  ? Align(
                      alignment: Alignment.bottomCenter,
                      child: Container(height: 1.5, color: NkColors.surface3),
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
                            curveSmoothness: .3,
                            color: color,
                            barWidth: 1.8,
                            dotData: FlDotData(show: false),
                            belowBarData: BarAreaData(show: true, color: color.withValues(alpha: .12)),
                          ),
                        ],
                      ),
                      duration: Duration.zero,
                    ),
            ),
          ],
        ),
      ),
    );
  }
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
            Text(value, style: NkText.bodyStrong.copyWith(color: color, fontSize: 14.5)),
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
