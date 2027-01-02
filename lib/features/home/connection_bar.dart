import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/demo.dart';
import '../../core/models/vpn_config.dart';
import '../../core/providers/config_list_provider.dart';
import '../../core/providers/connection_provider.dart';
import '../../core/providers/usage_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../shared/ui/components.dart';
import 'status_sheet.dart';

/// Short status text, e.g. "Bağlı · 96 ms".
String connectionLabel(NikoConnectionState st) => switch (st.status) {
      ConnectionStatus.connected => st.latency == null ? 'Bağlı' : 'Bağlı · ${Fmt.latency(st.latency)}',
      ConnectionStatus.connecting => 'Bağlanıyor…',
      ConnectionStatus.disconnecting => 'Kesiliyor…',
      ConnectionStatus.error => 'Bağlantı hatası',
      ConnectionStatus.disconnected => 'Bağlı değil',
    };

Color connectionColor(ConnectionStatus s) => switch (s) {
      ConnectionStatus.connected => NkColors.successHi,
      ConnectionStatus.connecting || ConnectionStatus.disconnecting => NkColors.accent,
      ConnectionStatus.error => NkColors.dangerHi,
      ConnectionStatus.disconnected => NkColors.text2,
    };

/// Connects the selection (or the fastest server of an automatic group), or disconnects.
void toggleConnection(BuildContext context, WidgetRef ref) {
  final cfg = ref.read(selectedConfigProvider);
  final st = ref.read(connectionProvider);
  final auto = ref.read(autoGroupProvider);
  final n = ref.read(connectionProvider.notifier);
  final idle = !st.isConnected && !st.isBusy;
  if (cfg == null && idle) {
    nkToast(context, 'Önce bir profil ekleyin', error: true);
    return;
  }
  if (auto != null && idle) {
    n.connectBest(auto);
    return;
  }
  n.toggle(cfg);
}

/// Round start / stop button docked on the bottom bar.
class ConnectButton extends ConsumerWidget {
  const ConnectButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(connectionProvider.select((s) => s.status));
    final busy = status == ConnectionStatus.connecting || status == ConnectionStatus.disconnecting;
    final on = status == ConnectionStatus.connected;
    return Badge(
      isLabelVisible: on || status == ConnectionStatus.error,
      backgroundColor: connectionColor(status),
      smallSize: 14,
      child: SizedBox(
        width: 64,
        height: 64,
        child: Stack(fit: StackFit.expand, children: [
          FloatingActionButton(
            heroTag: 'connect',
            tooltip: on ? 'Bağlantıyı kes' : (busy ? 'İptal' : 'Bağlan'),
            onPressed: status == ConnectionStatus.disconnecting
                ? null
                : () {
                    HapticFeedback.mediumImpact();
                    toggleConnection(context, ref);
                  },
            child: Icon(on || busy ? Icons.stop_rounded : Icons.play_arrow_rounded, size: 34),
          ),
          if (busy)
            const IgnorePointer(
              child: Padding(
                padding: EdgeInsets.all(5),
                child: CircularProgressIndicator(strokeWidth: 3, color: NkColors.onAccent),
              ),
            ),
        ]),
      ),
    );
  }
}

/// Bottom bar: speeds on the left, status on the right. Tap for details.
class ConnectionBar extends ConsumerWidget {
  const ConnectionBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(connectionProvider);
    final total = kShots ? 12.6e9 : ref.watch(usageProvider.select((u) => u.total));
    final on = st.isConnected;
    final speed = NkText.caption.copyWith(color: NkColors.text, fontFeatures: NkText.tabular);
    Widget line(String s, TextStyle style) => Text(s, style: style, maxLines: 1, overflow: TextOverflow.ellipsis);

    return Material(
      color: NkColors.surface,
      shape: const Border(top: BorderSide(color: NkColors.border)),
      child: InkWell(
        onTap: () => showStatusSheet(context),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: NkSpace.lg, vertical: NkSpace.sm + 2),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  line('↑ ${Fmt.speed(on ? st.upSpeed : 0)}', speed),
                  line('↓ ${Fmt.speed(on ? st.downSpeed : 0)}', speed),
                  line('Toplam: ${Fmt.bytes(total)}', NkText.caption.copyWith(fontSize: 11)),
                ]),
              ),
              const SizedBox(width: 76), // room for the docked connect button
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
                  line(connectionLabel(st),
                      NkText.label.copyWith(color: connectionColor(st.status), fontWeight: FontWeight.w700)),
                  if (on) line(Fmt.duration(st.uptime), NkText.caption.copyWith(fontFeatures: NkText.tabular)),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
