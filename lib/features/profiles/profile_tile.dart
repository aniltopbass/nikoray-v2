import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import '../../core/models/vpn_config.dart';
import '../../core/services/locked_profiles.dart';
import '../../core/utils/format.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/ui/components.dart';

/// Protocol badge in the protocol's own colour.
class ProtocolBadge extends StatelessWidget {
  const ProtocolBadge(this.config, {super.key});
  final VpnConfig config;
  @override
  Widget build(BuildContext context) => NkBadge(config.info.short, color: config.info.color);
}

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

/// One profile row (used by the profiles list and the server picker).
class ProfileTile extends StatelessWidget {
  const ProfileTile({
    super.key,
    required this.config,
    required this.selected,
    required this.onTap,
    this.onLongPress,
    this.testing = false,
    this.multiSelect = false,
    this.checked = false,
    this.trailing,
  });

  final VpnConfig config;
  final bool selected;
  final bool testing;
  final bool multiSelect;
  final bool checked;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final Widget? trailing;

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
          ].join('  ·  ')
        : [
            '${config.host}:${config.port}',
            if (config.transportSummary.isNotEmpty) config.transportSummary,
          ].join('  ·  ');

    return AnimatedContainer(
      duration: NkMotion.fast,
      margin: const EdgeInsets.only(bottom: NkSpace.sm),
      decoration: BoxDecoration(
        color: selected ? NkColors.accentSoft(.07) : NkColors.surface,
        borderRadius: BorderRadius.circular(NkRadius.lg),
        border: Border.all(
          color: selected ? NkColors.accent.withValues(alpha: .65) : NkColors.border,
          width: selected ? 1.4 : 1,
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(NkRadius.lg),
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(NkSpace.md + 2, NkSpace.md, NkSpace.xs, NkSpace.md),
            child: Row(
              children: [
                if (multiSelect)
                  Padding(
                    padding: const EdgeInsets.only(right: NkSpace.sm),
                    child: Icon(
                      checked ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                      color: checked ? NkColors.accent : NkColors.text3,
                      size: 22,
                    ),
                  ),
                Expanded(
                  child: Opacity(
                    opacity: ready ? 1 : .55,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          ProtocolBadge(config),
                          const SizedBox(width: NkSpace.sm),
                          if (locked) ...[
                            Icon(Icons.lock_rounded, size: 14, color: expired ? NkColors.danger : NkColors.accent),
                            const SizedBox(width: 4),
                          ],
                          Expanded(
                            child: Text(config.name,
                                style: NkText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                          ),
                        ]),
                        const SizedBox(height: 6),
                        Text(sub,
                            style: NkText.caption.copyWith(color: expired ? NkColors.danger : NkColors.text3),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: NkSpace.sm),
                if (!ready)
                  const NkBadge('YAKINDA', color: NkColors.text3)
                else if (!config.info.pingable && config.lastPing == null && !testing)
                  NkBadge(config.protocol == 'slowdns' ? 'DNS' : 'UDP', color: NkColors.text3)
                else
                  LatencyLabel(ms: config.lastPing, testing: testing),
                if (trailing != null) trailing! else const SizedBox(width: NkSpace.md),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
