import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/vpn_config.dart';
import '../../core/providers/config_list_provider.dart';
import '../../core/providers/connection_provider.dart';
import '../../core/providers/latency_provider.dart';
import '../../core/providers/subscription_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/ui/components.dart';
import 'profile_tile.dart';

/// Bottom sheet to switch server from the home screen. Switching while
/// connected reconnects to the new server automatically.
Future<void> showServerPicker(BuildContext context) {
  return nkSheet(context, scroll: true, builder: (_) => const _ServerPicker());
}

class _ServerPicker extends ConsumerWidget {
  const _ServerPicker();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final configs = ref.watch(configListProvider).where((c) => c.info.ready).toList();
    final subs = ref.watch(subscriptionProvider);
    final selected = ref.watch(selectedConfigProvider);
    final auto = ref.watch(autoGroupProvider);
    final testing = ref.watch(latencyTesterProvider);

    final groups = <String, List<VpnConfig>>{};
    for (final c in configs) {
      groups.putIfAbsent(c.group, () => []).add(c);
    }
    String groupName(String g) {
      if (g == kLocalGroup) return 'Yerel profiller';
      for (final s in subs) {
        if (s.id == g) return s.name;
      }
      return 'Diğer';
    }

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: .7,
      maxChildSize: .95,
      minChildSize: .4,
      builder: (context, scroll) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(NkSpace.xl, 0, NkSpace.sm, NkSpace.sm),
            child: Row(children: [
              Expanded(child: Text('Sunucu seç', style: NkText.title)),
              TextButton.icon(
                onPressed: testing.isNotEmpty
                    ? null
                    : () => ref.read(latencyTesterProvider.notifier).test(configs),
                icon: const Icon(Icons.speed_rounded, size: 18),
                label: const Text('Tümünü test et'),
              ),
            ]),
          ),
          Expanded(
            child: configs.isEmpty
                ? const NkEmptyState(
                    icon: Icons.dns_outlined,
                    title: 'Profil yok',
                    message: 'Profiller sekmesinden profil veya abonelik ekleyin.',
                  )
                : ListView(
                    controller: scroll,
                    padding: const EdgeInsets.fromLTRB(NkSpace.lg, 0, NkSpace.lg, NkSpace.xxl),
                    children: [
                      _AutoTile(
                        title: 'Otomatik · en hızlı sunucu',
                        subtitle: 'Bağlanırken tüm profiller test edilir',
                        selected: auto == '*',
                        onTap: () {
                          ref.read(selectedIdProvider.notifier).select('auto:*');
                          Navigator.pop(context);
                        },
                      ),
                      for (final g in groups.entries) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(NkSpace.xs, NkSpace.md, 0, NkSpace.sm),
                          child: Text('${groupName(g.key).toUpperCase()}  ·  ${g.value.length}',
                              style: NkText.overline),
                        ),
                        if (g.value.length > 1)
                          _AutoTile(
                            title: 'Otomatik · ${groupName(g.key)}',
                            subtitle: 'Bu gruptaki en hızlı sunucu',
                            selected: auto == g.key,
                            onTap: () {
                              ref.read(selectedIdProvider.notifier).select('auto:${g.key}');
                              Navigator.pop(context);
                            },
                          ),
                        for (final c in g.value)
                          ProfileTile(
                            config: c,
                            selected: auto == null && c.id == selected?.id,
                            testing: testing.contains(c.id),
                            onTap: () {
                              ref.read(selectedIdProvider.notifier).select(c.id);
                              Navigator.pop(context);
                              final conn = ref.read(connectionProvider);
                              if (conn.isConnected && conn.activeConfig?.id != c.id) {
                                final n = ref.read(connectionProvider.notifier);
                                n.disconnect().then((_) => Future<void>.delayed(
                                    const Duration(milliseconds: 500), () => n.connect(c)));
                              }
                            },
                          ),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _AutoTile extends StatelessWidget {
  const _AutoTile({required this.title, required this.subtitle, required this.selected, required this.onTap});
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: NkSpace.sm),
      child: Material(
        color: selected ? NkColors.accentSoft(.07) : NkColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(NkRadius.lg),
          side: BorderSide(
              color: selected ? NkColors.accent.withValues(alpha: .65) : NkColors.border, width: selected ? 1.4 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(NkRadius.lg),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(NkSpace.md + 2),
            child: Row(children: [
              const NkIconBox(Icons.bolt_rounded, color: NkColors.accent, size: 32),
              const SizedBox(width: NkSpace.md),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: NkText.bodyStrong),
                  const SizedBox(height: 2),
                  Text(subtitle, style: NkText.caption),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
