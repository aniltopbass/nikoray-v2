import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/vpn_config.dart';
import '../../core/providers/config_list_provider.dart';
import '../../core/providers/group_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/ui/components.dart';

/// Create, rename and delete profile groups (the tabs of the profile list).
class GroupsScreen extends ConsumerWidget {
  const GroupsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groups = ref.watch(groupProvider);
    final configs = ref.watch(configListProvider);
    final notifier = ref.read(groupProvider.notifier);
    int count(String id) => configs.where((c) => c.group == id).length;

    Future<void> rename(ProfileGroup g) async {
      final name = await nkPrompt(context, title: 'Grubu yeniden adlandır', initial: g.name);
      if (name != null && name.isNotEmpty) notifier.rename(g.id, name);
    }

    Future<void> remove(ProfileGroup g) async {
      final ok = await nkConfirm(context,
          title: '${g.name} silinsin mi?',
          message: 'İçindeki ${count(g.id)} profil silinmez, Varsayılan grubuna taşınır.',
          confirm: 'Sil',
          destructive: true);
      if (ok) notifier.remove(g.id);
    }

    return NkScaffold(
      appBar: AppBar(title: const Text('Gruplar')),
      floatingActionButton: NkFab(
        icon: Icons.add_rounded,
        label: 'Yeni grup',
        onPressed: () async {
          final name = await nkPrompt(context, title: 'Yeni grup', hint: 'ör. Türkiye', action: 'Ekle');
          if (name != null && name.isNotEmpty) notifier.add(name);
        },
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          NkSection(
            footer: 'Profilleri taşımak için listede bir profile basılı tutun. '
                'Abonelikler kendi sekmesinde görünür.',
            children: [
              NkTile(
                icon: Icons.folder_rounded,
                iconColor: NkColors.accent,
                title: 'Varsayılan',
                subtitle: '${count(kLocalGroup)} profil',
              ),
              for (final g in groups)
                NkTile(
                  icon: Icons.folder_outlined,
                  title: g.name,
                  subtitle: '${count(g.id)} profil',
                  onTap: () => rename(g),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                      tooltip: 'Yeniden adlandır',
                      onPressed: () => rename(g),
                      icon: const Icon(Icons.edit_outlined, size: 20, color: NkColors.text2),
                    ),
                    IconButton(
                      tooltip: 'Sil',
                      onPressed: () => remove(g),
                      icon: const Icon(Icons.delete_outline_rounded, size: 20, color: NkColors.text2),
                    ),
                  ]),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
