import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/demo.dart';
import '../../core/models/subscription.dart';
import '../../core/models/vpn_config.dart';
import '../../core/providers/config_list_provider.dart';
import '../../core/providers/connection_provider.dart';
import '../../core/providers/latency_provider.dart';
import '../../core/providers/subscription_provider.dart';
import '../../core/services/backup.dart';
import '../../core/services/locked_profiles.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../shared/ui/components.dart';
import 'profile_actions.dart';
import 'profile_tile.dart';

enum _Sort { manual, name, latency, protocol }

class ProfilesScreen extends ConsumerStatefulWidget {
  const ProfilesScreen({super.key, this.demoSheet});

  /// Screenshot builds only: open a sheet on load ('add' | 'protocol').
  final String? demoSheet;

  @override
  ConsumerState<ProfilesScreen> createState() => _ProfilesScreenState();
}

class _ProfilesScreenState extends ConsumerState<ProfilesScreen> {
  String _group = '*';
  _Sort _sort = _Sort.manual;
  final Set<String> _checked = {};
  bool _searching = false;
  final _search = TextEditingController();

  bool get _multi => _checked.isNotEmpty;

  @override
  void initState() {
    super.initState();
    if (kShots && widget.demoSheet != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (widget.demoSheet == 'add') showAddSheet(context, ref);
        if (widget.demoSheet == 'protocol') showProtocolPicker(context);
        if (widget.demoSheet == 'share') showShareSheet(context, ref.read(configListProvider).first);
      });
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<VpnConfig> _visible(List<VpnConfig> all) {
    var list = _group == '*' ? all : all.where((c) => c.group == _group).toList();
    final q = _search.text.trim().toLowerCase();
    if (q.isNotEmpty) {
      list = list
          .where((c) =>
              c.name.toLowerCase().contains(q) ||
              c.host.toLowerCase().contains(q) ||
              c.protocol.contains(q))
          .toList();
    }
    final sorted = [...list];
    switch (_sort) {
      case _Sort.manual:
        break;
      case _Sort.name:
        sorted.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      case _Sort.latency:
        int key(VpnConfig c) => c.lastPing == null ? 1 << 30 : (c.lastPing! < 0 ? 1 << 29 : c.lastPing!);
        sorted.sort((a, b) => key(a).compareTo(key(b)));
      case _Sort.protocol:
        sorted.sort((a, b) => a.protocol.compareTo(b.protocol));
    }
    return sorted;
  }

  Future<void> _menu(String v) async {
    switch (v) {
      case 'sort-manual':
      case 'sort-name':
      case 'sort-latency':
      case 'sort-protocol':
        setState(() => _sort = _Sort.values.byName(v.substring(5)));
      case 'update-subs':
        nkToast(context, 'Abonelikler güncelleniyor…');
        final (ok, failed) = await ref.read(subscriptionProvider.notifier).refreshAll();
        if (mounted) nkToast(context, '$ok güncellendi${failed > 0 ? ' · $failed hata' : ''}', error: failed > 0);
      case 'subs':
        context.push('/subscriptions');
      case 'export':
        final links = linksFor(ref.read(configListProvider));
        if (links.isEmpty) return;
        await Share.share(links, subject: 'NikoRay profilleri');
      case 'backup':
        await Backup.share(ref);
      case 'restore':
        try {
          final r = await Backup.pickAndRestore(ref);
          if (r != null && mounted) nkToast(context, '${r.$1} profil, ${r.$2} abonelik geri yüklendi');
        } catch (e) {
          if (mounted) nkToast(context, '$e'.replaceFirst('FormatException: ', ''), error: true);
        }
    }
  }

  void _onTap(VpnConfig c) {
    if (_multi) {
      setState(() => _checked.contains(c.id) ? _checked.remove(c.id) : _checked.add(c.id));
      return;
    }
    HapticFeedback.selectionClick();
    ref.read(selectedIdProvider.notifier).select(c.id);
  }

  Future<void> _deleteChecked() async {
    final n = _checked.length;
    final ok = await nkConfirm(context,
        title: '$n profil silinsin mi?',
        message: 'Bu işlem geri alınamaz. Abonelik profilleri bir sonraki güncellemede geri gelir.',
        confirm: 'Sil',
        destructive: true);
    if (!ok) return;
    ref.read(configListProvider.notifier).removeMany({..._checked});
    setState(_checked.clear);
    if (mounted) nkToast(context, '$n profil silindi');
  }

  Future<void> _rowMenu(VpnConfig c, String v) async {
    switch (v) {
      case 'edit':
        context.push('/profile/${c.id}');
      case 'share':
        showShareSheet(context, c);
      case 'copy':
        final l = linksFor([c]);
        if (l.isNotEmpty) nkCopy(context, l, label: 'Bağlantı');
      case 'dup':
        ref.read(configListProvider.notifier).duplicate(c.id);
        nkToast(context, 'Kopya oluşturuldu');
      case 'test':
        ref.read(latencyTesterProvider.notifier).test([c]);
      case 'delete':
        final ok = await nkConfirm(context,
            title: 'Profil silinsin mi?', message: c.name, confirm: 'Sil', destructive: true);
        if (ok) ref.read(configListProvider.notifier).removeMany({c.id});
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(configListProvider);
    final subs = ref.watch(subscriptionProvider);
    final selected = ref.watch(selectedConfigProvider);
    final testing = ref.watch(latencyTesterProvider);
    final activeId = ref.watch(connectionProvider.select((s) => s.isConnected ? s.activeConfig?.id : null));
    final visible = _visible(all);

    if (_group != '*' && _group != kLocalGroup && !subs.any((s) => s.id == _group)) {
      _group = '*';
    }
    final currentSub = subs.where((s) => s.id == _group).firstOrNull;

    return PopScope(
      canPop: !_multi && !_searching,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        setState(() {
          _checked.clear();
          _searching = false;
          _search.clear();
        });
      },
      child: NkScaffold(
        appBar: _multi ? _multiBar(visible) : _normalBar(visible, testing),
        floatingActionButton: _multi
            ? null
            : Padding(
                // keep clear of the floating navigation bar
                padding: const EdgeInsets.only(bottom: 84),
                child: NkFab(icon: Icons.add_rounded, label: 'Ekle', onPressed: () => showAddSheet(context, ref)),
              ),
        body: Column(
          children: [
            _GroupBar(
              group: _group,
              all: all,
              subs: subs,
              onChanged: (g) => setState(() => _group = g),
            ),
            Expanded(
              child: all.isEmpty
                  ? NkEmptyState(
                      icon: Icons.dns_outlined,
                      title: 'Henüz profil yok',
                      message: 'Panodan bağlantı yapıştırın, abonelik ekleyin ya da elle oluşturun.',
                      action: SizedBox(
                        width: 220,
                        child: NkPillButton(
                          label: 'PROFİL EKLE',
                          icon: Icons.add_rounded,
                          height: 48,
                          onPressed: () => showAddSheet(context, ref),
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      color: NkColors.accent,
                      backgroundColor: NkColors.surface2,
                      onRefresh: () async {
                        if (currentSub != null) {
                          await ref.read(subscriptionProvider.notifier).refresh(currentSub.id);
                        } else {
                          await ref.read(latencyTesterProvider.notifier).test(visible.where((c) => c.info.ready).toList());
                        }
                      },
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(NkSpace.lg, NkSpace.xs, NkSpace.lg, NkSpace.navClearance + 40),
                        children: [
                          if (currentSub != null) _SubscriptionCard(sub: currentSub, count: visible.length),
                          if (visible.isEmpty)
                            const Padding(
                              padding: EdgeInsets.only(top: 48),
                              child: NkEmptyState(icon: Icons.search_off_rounded, title: 'Eşleşen profil yok'),
                            ),
                          for (final c in visible)
                            ProfileTile(
                              config: c,
                              selected: !_multi && c.id == selected?.id,
                              testing: testing.contains(c.id),
                              multiSelect: _multi,
                              checked: _checked.contains(c.id),
                              onTap: () => _onTap(c),
                              onLongPress: () {
                                HapticFeedback.mediumImpact();
                                setState(() => _checked.add(c.id));
                              },
                              trailing: _multi
                                  ? null
                                  : PopupMenuButton<String>(
                                      icon: Icon(
                                        c.id == activeId ? Icons.bolt_rounded : Icons.more_vert_rounded,
                                        color: c.id == activeId ? NkColors.success : NkColors.text3,
                                        size: 20,
                                      ),
                                      onSelected: (v) => _rowMenu(c, v),
                                      itemBuilder: (_) => LockedProfiles.isLocked(c)
                                          ? [
                                              _item('test', Icons.speed_rounded, 'Gecikme testi'),
                                              const PopupMenuDivider(),
                                              _item('delete', Icons.delete_outline_rounded, 'Sil', danger: true),
                                            ]
                                          : [
                                        _item('edit', Icons.edit_outlined, 'Düzenle'),
                                        _item('share', Icons.qr_code_rounded, 'QR ile paylaş'),
                                        _item('copy', Icons.link_rounded, 'Bağlantıyı kopyala'),
                                        _item('test', Icons.speed_rounded, 'Gecikme testi'),
                                        _item('dup', Icons.copy_all_rounded, 'Çoğalt'),
                                        const PopupMenuDivider(),
                                        _item('delete', Icons.delete_outline_rounded, 'Sil', danger: true),
                                      ],
                                    ),
                            ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  PreferredSizeWidget _normalBar(List<VpnConfig> visible, Set<String> testing) {
    return AppBar(
      title: _searching
          ? TextField(
              controller: _search,
              autofocus: true,
              onChanged: (_) => setState(() {}),
              style: NkText.body,
              decoration: const InputDecoration(
                hintText: 'Ad, adres veya protokol ara',
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                contentPadding: EdgeInsets.zero,
              ),
            )
          : const Text('Profiller'),
      actions: [
        IconButton(
          tooltip: _searching ? 'Aramayı kapat' : 'Ara',
          onPressed: () => setState(() {
            _searching = !_searching;
            if (!_searching) _search.clear();
          }),
          icon: Icon(_searching ? Icons.close_rounded : Icons.search_rounded),
        ),
        IconButton(
          tooltip: 'Tümünü test et',
          onPressed: testing.isNotEmpty
              ? null
              : () => ref.read(latencyTesterProvider.notifier).test(visible.where((c) => c.info.ready).toList()),
          icon: testing.isNotEmpty
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.speed_rounded),
        ),
        PopupMenuButton<String>(
          onSelected: _menu,
          itemBuilder: (_) => [
            _check('sort-manual', 'Ekleme sırası', _sort == _Sort.manual),
            _check('sort-name', 'Ada göre', _sort == _Sort.name),
            _check('sort-latency', 'Gecikmeye göre', _sort == _Sort.latency),
            _check('sort-protocol', 'Protokole göre', _sort == _Sort.protocol),
            const PopupMenuDivider(),
            _item('update-subs', Icons.sync_rounded, 'Abonelikleri güncelle'),
            _item('subs', Icons.cloud_outlined, 'Abonelikleri yönet'),
            const PopupMenuDivider(),
            _item('export', Icons.ios_share_rounded, 'Tüm bağlantıları paylaş'),
            _item('backup', Icons.save_alt_rounded, 'Yedekle'),
            _item('restore', Icons.settings_backup_restore_rounded, 'Yedekten geri yükle'),
          ],
        ),
      ],
    );
  }

  PreferredSizeWidget _multiBar(List<VpnConfig> visible) {
    return AppBar(
      backgroundColor: NkColors.surface,
      leading: IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => setState(_checked.clear)),
      title: Text('${_checked.length} seçildi'),
      actions: [
        IconButton(
          tooltip: 'Tümünü seç',
          icon: const Icon(Icons.select_all_rounded),
          onPressed: () => setState(() => _checked.addAll(visible.map((c) => c.id))),
        ),
        IconButton(
          tooltip: 'Test et',
          icon: const Icon(Icons.speed_rounded),
          onPressed: () {
            final list = ref.read(configListProvider).where((c) => _checked.contains(c.id) && c.info.ready).toList();
            ref.read(latencyTesterProvider.notifier).test(list);
            setState(_checked.clear);
          },
        ),
        IconButton(
          tooltip: 'Kilitli dosya oluştur',
          icon: const Icon(Icons.lock_outline_rounded),
          onPressed: () {
            final list = ref.read(configListProvider).where((c) => _checked.contains(c.id)).toList();
            exportLockedFlow(context, list);
          },
        ),
        IconButton(
          tooltip: 'JSON dosyası olarak paylaş',
          icon: const Icon(Icons.data_object_rounded),
          onPressed: () => shareProfileFile(ref.read(configListProvider).where((c) => _checked.contains(c.id)).toList()),
        ),
        IconButton(
          tooltip: 'Paylaş',
          icon: const Icon(Icons.ios_share_rounded),
          onPressed: () {
            final links = linksFor(ref.read(configListProvider).where((c) => _checked.contains(c.id)));
            if (links.isNotEmpty) Share.share(links);
          },
        ),
        IconButton(
          tooltip: 'Sil',
          icon: const Icon(Icons.delete_outline_rounded, color: NkColors.danger),
          onPressed: _deleteChecked,
        ),
      ],
    );
  }

  PopupMenuItem<String> _item(String v, IconData icon, String label, {bool danger = false}) => PopupMenuItem(
        value: v,
        child: Row(children: [
          Icon(icon, size: 20, color: danger ? NkColors.danger : NkColors.text2),
          const SizedBox(width: NkSpace.md),
          Text(label, style: TextStyle(color: danger ? NkColors.danger : NkColors.text)),
        ]),
      );

  PopupMenuItem<String> _check(String v, String label, bool on) => PopupMenuItem(
        value: v,
        child: Row(children: [
          Icon(on ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
              size: 20, color: on ? NkColors.accent : NkColors.text3),
          const SizedBox(width: NkSpace.md),
          Text(label),
        ]),
      );
}

class _GroupBar extends StatelessWidget {
  const _GroupBar({required this.group, required this.all, required this.subs, required this.onChanged});
  final String group;
  final List<VpnConfig> all;
  final List<Subscription> subs;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    int count(String g) => all.where((c) => c.group == g).length;
    final groups = <(String, String, int)>[
      ('*', 'Tümü', all.length),
      if (count(kLocalGroup) > 0 || subs.isEmpty) (kLocalGroup, 'Yerel', count(kLocalGroup)),
      for (final s in subs) (s.id, s.name, count(s.id)),
    ];
    return SizedBox(
      height: 54,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(NkSpace.lg, NkSpace.sm, NkSpace.lg, 10),
        itemCount: groups.length,
        separatorBuilder: (_, __) => const SizedBox(width: NkSpace.sm),
        itemBuilder: (_, i) {
          final g = groups[i];
          final sel = g.$1 == group;
          return GestureDetector(
            onTap: () => onChanged(g.$1),
            child: AnimatedContainer(
              duration: NkMotion.normal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: sel
                    ? NkColors.accentGradient
                    : const LinearGradient(colors: [NkColors.glassTop, NkColors.glassBottom]),
                borderRadius: BorderRadius.circular(NkRadius.pill),
                border: sel ? null : Border.all(color: NkColors.border),
                boxShadow: sel ? NkShadow.glow(NkColors.accent, .3, 14) : null,
              ),
              child: Text(
                '${g.$2}  ${g.$3}',
                style: TextStyle(
                  fontFamily: NkText.family,
                  color: sel ? NkColors.onAccent : NkColors.text2,
                  fontWeight: sel ? FontWeight.w800 : FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SubscriptionCard extends ConsumerWidget {
  const _SubscriptionCard({required this.sub, required this.count});
  final Subscription sub;
  final int count;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final busy = ref.watch(subscriptionProvider.notifier).isBusy(sub.id);
    final u = sub.usage;
    final ratio = u?.ratio;
    final barColor = ratio == null
        ? NkColors.accent
        : ratio > .9
            ? NkColors.danger
            : ratio > .7
                ? NkColors.warning
                : NkColors.accent;
    return Padding(
      padding: const EdgeInsets.only(bottom: NkSpace.md),
      child: NkGlass(
        child: Padding(
          padding: const EdgeInsets.all(NkSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                const NkIconBox(Icons.cloud_rounded, color: NkColors.accent, size: 36),
                const SizedBox(width: NkSpace.md),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(sub.name, style: NkText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 2),
                    Text(
                      sub.lastError != null
                          ? 'Hata: ${sub.lastError}'
                          : '$count sunucu · güncellendi ${Fmt.ago(sub.updatedAt)}',
                      style: NkText.caption.copyWith(color: sub.lastError != null ? NkColors.danger : NkColors.text2),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ]),
                ),
                IconButton(
                  tooltip: 'Güncelle',
                  onPressed: busy
                      ? null
                      : () async {
                          final r = await ref.read(subscriptionProvider.notifier).refresh(sub.id);
                          if (context.mounted) {
                            nkToast(context, r.error ?? '${r.count} sunucu güncellendi', error: r.error != null);
                          }
                        },
                  icon: busy
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.sync_rounded),
                ),
              ]),
              if (u != null && (u.total > 0 || u.expire != null)) ...[
                const SizedBox(height: NkSpace.md),
                if (ratio != null) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(value: ratio, minHeight: 6, color: barColor),
                  ),
                  const SizedBox(height: NkSpace.sm),
                ],
                Row(children: [
                  Text(
                    u.total > 0 ? '${Fmt.bytes(u.used)} / ${Fmt.bytes(u.total)}' : '${Fmt.bytes(u.used)} kullanıldı',
                    style: NkText.caption,
                  ),
                  const Spacer(),
                  if (u.expire != null)
                    Text(
                      '${Fmt.date(u.expire!)} · ${Fmt.daysLeft(u.expire!)}',
                      style: NkText.caption.copyWith(
                        color: u.expire!.difference(DateTime.now()).inDays < 3 ? NkColors.warning : NkColors.text2,
                      ),
                    ),
                ]),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
