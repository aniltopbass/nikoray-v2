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
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../shared/ui/components.dart';
import 'connection_bar.dart';

/// Connection details behind the bottom bar: speeds, totals and quick settings.
Future<void> showStatusSheet(BuildContext context) =>
    nkSheet(context, scroll: true, builder: (_) => const _StatusSheet());

class _StatusSheet extends ConsumerStatefulWidget {
  const _StatusSheet();

  @override
  ConsumerState<_StatusSheet> createState() => _StatusSheetState();
}

class _StatusSheetState extends ConsumerState<_StatusSheet> {
  /// A quick setting was changed while connected.
  bool _stale = false;

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(connectionProvider);
    final cfg = (st.isConnected ? st.activeConfig : null) ?? ref.watch(selectedConfigProvider);
    final error = st.lastError;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(NkSpace.lg, 0, NkSpace.lg, NkSpace.xl),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(connectionLabel(st), style: NkText.title.copyWith(color: connectionColor(st.status))),
                Text(
                  [cfg?.name ?? 'Profil seçilmedi', if (st.isConnected) Fmt.duration(st.uptime)].join(' · '),
                  style: NkText.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ]),
            ),
            TextButton.icon(
              onPressed: () {
                Navigator.pop(context);
                context.push('/logs');
              },
              icon: const Icon(Icons.receipt_long_outlined, size: 18),
              label: const Text('Günlük'),
            ),
          ]),
          if (st.status == ConnectionStatus.error && error != null)
            Padding(
              padding: const EdgeInsets.only(top: NkSpace.sm),
              child: Text(error, style: NkText.label.copyWith(color: NkColors.dangerHi)),
            ),
          const SizedBox(height: NkSpace.lg),
          _StatsPanel(state: st),
          const SizedBox(height: NkSpace.xl),
          _QuickSettings(onChanged: () => setState(() => _stale = true)),
          if (_stale && st.isConnected) ...[
            const SizedBox(height: NkSpace.md),
            Row(children: [
              Expanded(child: Text('Değişiklik yeniden bağlanınca uygulanır.', style: NkText.caption)),
              TextButton(
                onPressed: () {
                  setState(() => _stale = false);
                  ref.read(connectionProvider.notifier).reconnect();
                },
                child: const Text('Yeniden bağlan'),
              ),
            ]),
          ],
        ]),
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
  const _QuickSettings({required this.onChanged});
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);

    Widget chip(String label, bool value, ValueChanged<bool> set, IconData icon) => FilterChip(
          avatar: Icon(icon, size: 16, color: value ? NkColors.accent : NkColors.text2),
          showCheckmark: false,
          label: Text(label),
          selected: value,
          onSelected: (v) {
            set(v);
            onChanged();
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
              onPressed: () {
                Navigator.pop(context);
                context.push('/settings/apps');
              },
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
                  onChanged();
                }
              },
            ),
          ],
        ),
      ],
    );
  }
}
