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
      ConnectionStatus.connected => ('Korunuyorsun', Fmt.duration(st.uptime)),
      ConnectionStatus.connecting => ('Bağlanıyor…', 'Tünel kuruluyor'),
      ConnectionStatus.disconnecting => ('Kesiliyor…', 'Lütfen bekleyin'),
      ConnectionStatus.error => ('Bağlanamadı', st.lastError ?? 'Tekrar denemek için dokun'),
      ConnectionStatus.disconnected => ('Bağlı değil', 'Gerçek IP adresin görünüyor'),
    };

    final (chipLabel, chipColor) = switch (st.status) {
      ConnectionStatus.connected => ('Güvenli bağlantı', NkColors.success),
      ConnectionStatus.connecting || ConnectionStatus.disconnecting => ('Bekleniyor', NkColors.accent),
      ConnectionStatus.error => ('Hata', NkColors.danger),
      ConnectionStatus.disconnected => ('Korunmuyor', NkColors.text3),
    };

    return NkScaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        title: const _Wordmark(),
        actions: [
          _RoundIcon(
            icon: Icons.receipt_long_rounded,
            badge: st.status == ConnectionStatus.error,
            onTap: () => context.push('/logs'),
          ),
          const SizedBox(width: NkSpace.sm),
          _RoundIcon(
            icon: Icons.info_outline_rounded,
            onTap: () => context.push('/about'),
          ),
          const SizedBox(width: NkSpace.lg),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(NkSpace.lg, NkSpace.sm, NkSpace.lg, NkSpace.navClearance),
        children: [
          Center(child: _StatusChip(label: chipLabel, color: chipColor)),
          const SizedBox(height: NkSpace.md),
          AnimatedSwitcher(
            duration: NkMotion.normal,
            child: Text(title, key: ValueKey(title), textAlign: TextAlign.center, style: NkText.display),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: st.isConnected
                ? NkText.body
                    .copyWith(fontSize: 17, color: NkColors.successHi, fontFeatures: NkText.tabular, letterSpacing: 1)
                : NkText.label.copyWith(
                    fontSize: 14.5, color: st.status == ConnectionStatus.error ? NkColors.dangerHi : NkColors.text2),
          ),
          Center(
            child: StatusRing(
              status: st.status,
              title: title,
              subtitle: subtitle,
              onTap: st.status == ConnectionStatus.disconnecting ? null : _toggle,
            ),
          ),
          _ServerCard(
            config: cfg,
            auto: ref.watch(autoGroupProvider) != null,
            onTap: () => showServerPicker(context),
          ),
          const SizedBox(height: NkSpace.md),
          _StatsPanel(state: st),
          const SizedBox(height: NkSpace.xl),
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
      radius: NkRadius.pill,
      shadow: false,
      onTap: onTap,
      child: SizedBox(
        width: 42,
        height: 42,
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
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: 34,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: NkColors.accent, borderRadius: BorderRadius.circular(11)),
        child: const Text('N',
            style: TextStyle(
                fontFamily: NkText.family,
                fontSize: 20,
                fontWeight: FontWeight.w900,
                color: NkColors.onAccent,
                height: 1)),
      ),
      const SizedBox(width: 10),
      const Text.rich(
        TextSpan(children: [
          TextSpan(text: 'Niko', style: TextStyle(color: NkColors.text)),
          TextSpan(text: 'Ray', style: TextStyle(color: NkColors.accent)),
        ]),
        style: TextStyle(fontFamily: NkText.family, fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -.6),
      ),
    ]);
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
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: Row(
        children: [
          NkFlag(code, fallback: fb, size: 44),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Flexible(
                    child: Text(auto ? 'Otomatik · en hızlı' : 'Seçili konum',
                        style: NkText.caption.copyWith(color: NkColors.text3),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                  ),
                  if (c != null) ...[
                    const SizedBox(width: 8),
                    ProtocolBadge(c),
                  ],
                ]),
                const SizedBox(height: 4),
                Text(c?.name ?? 'Profil seçilmedi',
                    style: NkText.bodyStrong.copyWith(fontSize: 16, letterSpacing: -.2),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                const SizedBox(height: 3),
                Text(
                  c == null
                      ? 'Sunucu seçmek için dokun'
                      : locked
                          ? 'Kilitli profil'
                          : [
                              if (c.transportSummary.isNotEmpty) c.transportSummary,
                              _mask(c.host),
                            ].join('  ·  '),
                  style: NkText.caption.copyWith(color: NkColors.text3),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
            if (c != null) ...[
              Row(mainAxisSize: MainAxisSize.min, children: [
                NkSignal(ms: c.lastPing),
                const SizedBox(width: 6),
                LatencyLabel(ms: c.lastPing),
              ]),
              const SizedBox(height: 8),
            ],
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: NkColors.surface3,
                borderRadius: BorderRadius.circular(NkRadius.pill),
              ),
              child:
                  Text('Değiştir', style: NkText.caption.copyWith(color: NkColors.text, fontWeight: FontWeight.w700)),
            ),
          ]),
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
        Row(children: [
          _MiniStat(
            icon: Icons.speed_rounded,
            label: 'Gecikme',
            value: on ? Fmt.latency(state.latency) : '—',
            color: on ? NkColors.latency(state.latency) : NkColors.text,
            onTap: on ? () => ref.read(connectionProvider.notifier).measureLatency() : null,
          ),
          const SizedBox(width: NkSpace.md),
          _MiniStat(icon: Icons.download_rounded, label: 'İndirilen', value: on ? Fmt.bytes(state.downTotal) : '—'),
          const SizedBox(width: NkSpace.md),
          _MiniStat(icon: Icons.upload_rounded, label: 'Yüklenen', value: on ? Fmt.bytes(state.upTotal) : '—'),
        ]),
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
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(color: color.withValues(alpha: .16), shape: BoxShape.circle),
              child: Icon(icon, size: 15, color: color),
            ),
            const SizedBox(width: 8),
            Text(label, style: NkText.caption.copyWith(fontWeight: FontWeight.w600)),
          ]),
          const SizedBox(height: 10),
          Text.rich(
            TextSpan(children: [
              TextSpan(text: parts.first, style: NkText.title.copyWith(fontSize: 22, fontFeatures: NkText.tabular)),
              if (parts.length > 1)
                TextSpan(
                    text: ' ${parts.sublist(1).join(' ')}',
                    style: NkText.caption.copyWith(fontWeight: FontWeight.w700)),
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
                        gradient: LinearGradient(colors: [
                          color.withValues(alpha: .0),
                          color.withValues(alpha: .35),
                          color.withValues(alpha: .0)
                        ]),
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

class _MiniStat extends StatelessWidget {
  const _MiniStat(
      {required this.icon, required this.label, required this.value, this.color = NkColors.text, this.onTap});
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: NkGlass(
        onTap: onTap,
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 17, color: NkColors.text3),
            const SizedBox(height: 10),
            Text(value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: NkText.bodyStrong.copyWith(color: color, fontSize: 16, fontFeatures: NkText.tabular)),
            const SizedBox(height: 2),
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

    Widget toggle(String label, bool value, ValueChanged<bool> onChanged, IconData icon) => _QuickTile(
          icon: icon,
          label: label,
          state: value ? 'Açık' : 'Kapalı',
          on: value,
          onTap: () {
            onChanged(!value);
            changed();
          },
        );

    final tiles = <Widget>[
      toggle(
          'TLS Fragment', s.fragment, (v) => notifier.update((x) => x.copyWith(fragment: v)), Icons.call_split_rounded),
      toggle('Mux', s.mux, (v) => notifier.update((x) => x.copyWith(mux: v)), Icons.merge_type_rounded),
      toggle('Hotspot', s.hotspot, (v) => notifier.update((x) => x.copyWith(hotspot: v)), Icons.wifi_tethering_rounded),
      toggle(
          'Yerel ağı atla', s.bypassLan, (v) => notifier.update((x) => x.copyWith(bypassLan: v)), Icons.lan_outlined),
      _QuickTile(
        icon: Icons.apps_rounded,
        label: 'Uygulamalar',
        state: s.appMode == 'all' ? 'Tümü' : '${s.apps.length} seçili',
        on: s.appMode != 'all',
        onTap: () => context.push('/settings/apps'),
      ),
      _QuickTile(
        icon: Icons.badge_outlined,
        label: 'Genel SNI',
        state: s.sniOverride.isEmpty ? 'Profilden' : s.sniOverride,
        on: s.sniOverride.isNotEmpty,
        onTap: () async {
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
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: NkSpace.xs, bottom: NkSpace.sm + 2),
          child: Row(children: [
            Expanded(child: Text('Hızlı ayarlar', style: NkText.heading)),
            GestureDetector(
              onTap: () => context.go('/settings'),
              child: Text('Tümü', style: NkText.label.copyWith(color: NkColors.accent, fontWeight: FontWeight.w600)),
            ),
          ]),
        ),
        for (var i = 0; i < tiles.length; i += 2) ...[
          Row(children: [
            Expanded(child: tiles[i]),
            const SizedBox(width: NkSpace.md),
            Expanded(child: i + 1 < tiles.length ? tiles[i + 1] : const SizedBox()),
          ]),
          if (i + 2 < tiles.length) const SizedBox(height: NkSpace.md),
        ],
      ],
    );
  }
}

/// Control-centre style toggle tile.
class _QuickTile extends StatelessWidget {
  const _QuickTile(
      {required this.icon, required this.label, required this.state, required this.on, required this.onTap});
  final IconData icon;
  final String label;
  final String state;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return NkGlass(
      onTap: onTap,
      tint: on ? NkColors.accent : null,
      borderColor: on ? NkColors.accent.withValues(alpha: .45) : null,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      child: Row(children: [
        AnimatedContainer(
          duration: NkMotion.fast,
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: on ? NkColors.accent : NkColors.surface3,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, size: 20, color: on ? NkColors.onAccent : NkColors.text2),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: NkText.body.copyWith(fontSize: 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: 1),
            Text(state,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: NkText.caption.copyWith(color: on ? NkColors.accentHi : NkColors.text3)),
          ]),
        ),
      ]),
    );
  }
}
