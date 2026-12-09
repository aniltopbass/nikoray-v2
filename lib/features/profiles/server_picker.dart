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
                      for (final g in groups.entries) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(NkSpace.xs, NkSpace.md, 0, NkSpace.sm),
                          child: Text('${groupName(g.key).toUpperCase()}  ·  ${g.value.length}',
                              style: NkText.overline),
                        ),
                        for (final c in g.value)
                          ProfileTile(
                            config: c,
                            selected: c.id == selected?.id,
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
