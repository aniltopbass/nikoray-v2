import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/subscription.dart';
import '../../core/providers/config_list_provider.dart';
import '../../core/providers/subscription_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../shared/ui/components.dart';
import 'profile_actions.dart';

class SubscriptionsScreen extends ConsumerWidget {
  const SubscriptionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final subs = ref.watch(subscriptionProvider);
    final configs = ref.watch(configListProvider);
    final notifier = ref.read(subscriptionProvider.notifier);

    Future<void> edit(Subscription s) async {
      final name = TextEditingController(text: s.name);
      final url = TextEditingController(text: s.url);
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Aboneliği düzenle'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            NkField(label: 'Ad', controller: name),
            NkField(label: 'Adres', controller: url, keyboard: TextInputType.url),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                style: TextButton.styleFrom(foregroundColor: NkColors.text2),
                child: const Text('Vazgeç')),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Kaydet')),
          ],
        ),
      );
      if (ok == true) notifier.edit(s.id, name: name.text.trim(), url: url.text.trim());
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Abonelikler'),
        actions: [
          IconButton(
            tooltip: 'Tümünü güncelle',
            onPressed: subs.isEmpty
                ? null
                : () async {
                    final (ok, failed) = await notifier.refreshAll();
                    if (context.mounted) {
                      nkToast(context, '$ok güncellendi${failed > 0 ? ' · $failed hata' : ''}', error: failed > 0);
                    }
                  },
            icon: const Icon(Icons.sync_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => addSubscriptionFlow(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Abonelik', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: subs.isEmpty
          ? const NkEmptyState(
              icon: Icons.cloud_outlined,
              title: 'Abonelik yok',
              message: 'Panelinizdeki abonelik adresini ekleyin; sunucular otomatik güncellenir, '
                  'kalan kota ve bitiş tarihi gösterilir.',
            )
          : ListView(
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                for (final s in subs)
                  NkSection(children: [
                    NkTile(
                      icon: Icons.cloud_rounded,
                      iconColor: s.lastError == null ? NkColors.accent : NkColors.danger,
                      title: s.name,
                      subtitle: [
                        '${configs.where((c) => c.group == s.id).length} sunucu',
                        'güncellendi ${Fmt.ago(s.updatedAt)}',
                        if (s.usage?.total case final total? when total > 0)
                          '${Fmt.bytes(s.usage!.used)} / ${Fmt.bytes(total)}',
                        if (s.usage?.expire case final exp?) Fmt.daysLeft(exp),
                        if (s.lastError != null) 'hata: ${s.lastError}',
                      ].join(' · '),
                      trailing: notifier.isBusy(s.id)
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : PopupMenuButton<String>(
                              icon: const Icon(Icons.more_vert_rounded, color: NkColors.text3),
                              onSelected: (v) async {
                                switch (v) {
                                  case 'refresh':
                                    final r = await notifier.refresh(s.id);
                                    if (context.mounted) {
                                      nkToast(context, r.error ?? '${r.count} sunucu alındı', error: r.error != null);
                                    }
                                  case 'copy':
                                    nkCopy(context, s.url, label: 'Adres');
                                  case 'edit':
                                    await edit(s);
                                  case 'delete':
                                    final ok = await nkConfirm(context,
                                        title: 'Abonelik silinsin mi?',
                                        message: '${s.name} ve ona ait tüm sunucular silinir.',
                                        confirm: 'Sil',
                                        destructive: true);
                                    if (ok) notifier.remove(s.id);
                                }
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(value: 'refresh', child: Text('Güncelle')),
                                PopupMenuItem(value: 'edit', child: Text('Düzenle')),
                                PopupMenuItem(value: 'copy', child: Text('Adresi kopyala')),
                                PopupMenuItem(
                                    value: 'delete',
                                    child: Text('Sil', style: TextStyle(color: NkColors.danger))),
                              ],
                            ),
                    ),
                  ]),
              ],
            ),
    );
  }
}
