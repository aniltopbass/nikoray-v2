import 'package:flutter/material.dart';

import '../../core/models/vpn_config.dart';
import '../../core/services/locked_profiles.dart';
import '../../core/utils/format.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/ui/components.dart';

class LatencyLabel extends StatelessWidget {
  const LatencyLabel({super.key, required this.ms, this.testing = false});
  final int? ms;
  final bool testing;

  @override
  Widget build(BuildContext context) {
    if (testing) {
      return const SizedBox(
        width: 14,
        height: 14,
        child: CircularProgressIndicator(strokeWidth: 1.8),
      );
    }
    return Text(
      ms == null ? '—' : (ms! < 0 ? 'hata' : '$ms ms'),
      style: NkText.label.copyWith(
        color: NkColors.latency(ms),
        fontWeight: FontWeight.w600,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}

/// One profile card of the profile list.
class ProfileTile extends StatelessWidget {
  const ProfileTile({
    super.key,
    required this.config,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
    required this.onTest,
    required this.onShare,
    required this.onEdit,
    required this.onDelete,
    this.connected = false,
    this.testing = false,
    this.multiSelect = false,
    this.checked = false,
  });

  final VpnConfig config;
  final bool selected;
  final bool connected;
  final bool testing;
  final bool multiSelect;
  final bool checked;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onTest;
  final VoidCallback onShare;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  String get _address {
    final parts = [
      if (config.host.isNotEmpty) '${Fmt.maskHost(config.host)}:${config.port}',
      if (config.transportSummary.isNotEmpty)
        config.info.hasTransport ? config.transportSummary.toUpperCase() : config.transportSummary,
    ];
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final ready = config.info.ready;
    final locked = LockedProfiles.isLocked(config);
    final expire = LockedProfiles.expiry(config);
    final expired = LockedProfiles.isExpired(config);
    final sub = locked
        ? [
            'Kilitli profil',
            if (expire != null) (expired ? 'süresi doldu' : 'bitiş ${Fmt.date(expire)}'),
          ].join(' · ')
        : _address;

    Widget action(IconData icon, String tip, VoidCallback onPressed) => IconButton(
          tooltip: tip,
          onPressed: onPressed,
          icon: Icon(icon, size: 19, color: NkColors.text2),
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 40, height: 40),
          style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
        );

    return NkGlass(
      margin: const EdgeInsets.only(bottom: NkSpace.sm),
      tint: selected ? NkColors.accent : null,
      borderColor: selected ? NkColors.accent : null,
      onTap: onTap,
      onLongPress: onLongPress,
      padding: const EdgeInsets.fromLTRB(14, 4, 6, 10),
      child: Opacity(
        opacity: ready ? 1 : .55,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            height: 40,
            child: Row(children: [
              if (multiSelect)
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Icon(
                    checked ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                    color: checked ? NkColors.accent : NkColors.text3,
                    size: 22,
                  ),
                ),
              if (connected)
                const Padding(
                  padding: EdgeInsets.only(right: 8),
                  child: Icon(Icons.circle, size: 9, color: NkColors.success, semanticLabel: 'Bağlı'),
                ),
              if (locked)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Icon(Icons.lock_rounded, size: 14, color: expired ? NkColors.danger : NkColors.accent),
                ),
              Expanded(
                child: Text(config.name, style: NkText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              if (!multiSelect) ...[
                if (!locked) ...[
                  action(Icons.share_outlined, 'Paylaş', onShare),
                  action(Icons.edit_outlined, 'Düzenle', onEdit),
                ],
                action(Icons.delete_outline_rounded, 'Sil', onDelete),
              ],
            ]),
          ),
          Text(
            sub,
            style: NkText.caption.copyWith(color: expired ? NkColors.danger : NkColors.text2),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 8),
          Row(children: [
            NkBadge(config.info.label, color: selected ? NkColors.accent : NkColors.text2),
            const Spacer(),
            if (!ready)
              const NkBadge('YAKINDA', color: NkColors.text3)
            else
              InkWell(
                onTap: multiSelect || testing ? null : onTest,
                borderRadius: BorderRadius.circular(NkRadius.sm),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: !config.pingable && config.lastPing == null && !testing
                      ? Text(config.protocol == 'slowdns' ? 'DNS' : 'UDP', style: NkText.label)
                      : LatencyLabel(ms: config.lastPing, testing: testing),
                ),
              ),
          ]),
        ]),
      ),
    );
  }
}

/// "Otomatik · en hızlı" entry shown above the profiles of a group.
class AutoTile extends StatelessWidget {
  const AutoTile({super.key, required this.selected, required this.onTap});
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return NkGlass(
      margin: const EdgeInsets.only(bottom: NkSpace.sm),
      tint: selected ? NkColors.accent : null,
      borderColor: selected ? NkColors.accent : null,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(children: [
        const Icon(Icons.bolt_rounded, size: 20, color: NkColors.accent),
        const SizedBox(width: 10),
        Expanded(child: Text('Otomatik · en hızlı sunucu', style: NkText.bodyStrong)),
        if (selected) const Icon(Icons.check_rounded, size: 20, color: NkColors.accent),
      ]),
    );
  }
}
