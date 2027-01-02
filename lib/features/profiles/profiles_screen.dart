import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/demo.dart';
import '../../core/models/subscription.dart';
import '../../core/models/vpn_config.dart';
import '../../core/parsers/darktunnel.dart';
import '../../core/providers/config_list_provider.dart';
import '../../core/providers/connection_provider.dart';
import '../../core/providers/group_provider.dart';
import '../../core/providers/latency_provider.dart';
import '../../core/providers/subscription_provider.dart';
import '../../core/services/backup.dart';
import '../../core/services/locked_profiles.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../shared/ui/components.dart';
import '../home/connection_bar.dart';
import '../home/status_sheet.dart';
import '../shell/app_drawer.dart';
import 'profile_actions.dart';
import 'profile_tile.dart';

enum _Sort { manual, name, latency, protocol }

/// Start page: profiles in group tabs, with the connection bar at the bottom.
class ProfilesScreen extends ConsumerStatefulWidget {
  const ProfilesScreen({super.key, this.demoConnect = false, this.demoSheet});

  /// Screenshot builds only: connect on open to render the connected state.
  final bool demoConnect;

  /// Screenshot builds only: open on load ('add' | 'share' | 'menu' | 'status').
  final String? demoSheet;

  @override
  ConsumerState<ProfilesScreen> createState() => _ProfilesScreenState();
}

class _ProfilesScreenState extends ConsumerState<ProfilesScreen> with TickerProviderStateMixin {
  final _scaffold = GlobalKey<ScaffoldState>();
  final _search = TextEditingController();
  final Set<String> _checked = {};
  List<String> _tabIds = const [];
  TabController? _tabs;
  String? _group;
  _Sort _sort = _Sort.manual;
  bool _searching = false;

  bool get _multi => _checked.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _group = ref.read(autoGroupProvider) ?? ref.read(selectedConfigProvider)?.group;
    if (!kShots) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = ref.read(selectedConfigProvider);
      if (widget.demoConnect && c != null) ref.read(connectionProvider.notifier).connect(c);
      switch (widget.demoSheet) {
        case 'add':
          showAddSheet(context, ref);
        case 'share':
          showShareSheet(context, ref.read(configListProvider).first);
        case 'menu':
          _scaffold.currentState?.openDrawer();
        case 'status':
          showStatusSheet(context);
      }
    });
  }

  @override
  void dispose() {
    _tabs?.dispose();
    _search.dispose();
    super.dispose();
  }

  /// Rebuilds the controller when groups change, keeping the open group.
  TabController _controllerFor(List<String> ids) {
    final current = _tabs;
    if (current != null && listEquals(ids, _tabIds)) return current;
    final index = ids.indexOf(_group ?? '');
    final next = TabController(length: ids.length, vsync: this, initialIndex: index < 0 ? 0 : index);
    next.addListener(() {
      final g = ids[next.index];
      if (g != _group) setState(() => _group = g);
    });
    if (current != null) WidgetsBinding.instance.addPostFrameCallback((_) => current.dispose());
    _tabIds = ids;
    _group = ids[next.index];
    return _tabs = next;
  }

  List<VpnConfig> _sorted(Iterable<VpnConfig> list) {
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

  List<VpnConfig> _inGroup(List<VpnConfig> all, String? group) =>
      _sorted(group == kAllGroups ? all : all.where((c) => c.group == group));

  /// Search looks through every group. Locked profiles are matched by name only.
  List<VpnConfig> _matches(List<VpnConfig> all) {
    final q = _search.text.trim().toLowerCase();
    return _sorted(all.where((c) =>
        c.name.toLowerCase().contains(q) ||
        c.protocol.contains(q) ||
        (!LockedProfiles.isLocked(c) && c.host.toLowerCase().contains(q))));
  }

  void _test(List<VpnConfig> list) =>
      ref.read(latencyTesterProvider.notifier).test(list.where((c) => c.info.ready).toList());

  /// New profiles go to the open group; subscriptions and "all" cannot hold them.
  void _add() {
    final own = ref.read(groupProvider).any((g) => g.id == _group);
    if (!own && _group != kAllGroups) _tabs?.animateTo(0);
    showAddSheet(context, ref, group: own ? _group! : kLocalGroup);
  }

  Future<void> _menu(String v) async {
    switch (v) {
      case 'search':
        setState(() => _searching = true);
      case 'sort-manual':
      case 'sort-name':
      case 'sort-latency':
      case 'sort-protocol':
        setState(() => _sort = _Sort.values.byName(v.substring(5)));
      case 'update-subs':
        nkToast(context, 'Abonelikler güncelleniyor…');
        final (ok, failed) = await ref.read(subscriptionProvider.notifier).refreshAll();
        if (mounted) nkToast(context, '$ok güncellendi${failed > 0 ? ' · $failed hata' : ''}', error: failed > 0);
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
    // Choosing another server while connected switches to it.
    final conn = ref.read(connectionProvider);
    if (!conn.isConnected || conn.activeConfig?.id == c.id) return;
    final n = ref.read(connectionProvider.notifier);
    n.disconnect().then((_) => Future<void>.delayed(const Duration(milliseconds: 500), () => n.connect(c)));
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

  Future<void> _delete(VpnConfig c) async {
    final ok = await nkConfirm(context,
        title: 'Profil silinsin mi?', message: c.name, confirm: 'Sil', destructive: true);
    if (ok) ref.read(configListProvider.notifier).removeMany({c.id});
  }

  /// Subscription profiles stay with their subscription, which rewrites them on update.
  Future<void> _moveChecked(List<VpnConfig> checked) async {
    final subs = ref.read(subscriptionProvider).map((s) => s.id).toSet();
    final movable = {for (final c in checked) if (!subs.contains(c.group)) c.id};
    if (movable.isEmpty) {
      nkToast(context, 'Abonelik profilleri başka gruba taşınamaz', error: true);
      return;
    }
    final target = await nkSheet<String>(context, scroll: true, builder: (ctx) {
      return SafeArea(
        child: ListView(shrinkWrap: true, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(NkSpace.lg, 0, NkSpace.lg, NkSpace.sm),
            child: Text('${movable.length} profili taşı', style: NkText.title),
          ),
          for (final (id, name) in [
            (kLocalGroup, 'Varsayılan'),
            for (final g in ref.read(groupProvider)) (g.id, g.name),
          ])
            ListTile(
              leading: const Icon(Icons.folder_outlined),
              title: Text(name),
              onTap: () => Navigator.pop(ctx, id),
            ),
          ListTile(
            leading: const Icon(Icons.add_rounded, color: NkColors.accent),
            title: const Text('Yeni grup'),
            onTap: () async {
              final name = await nkPrompt(ctx, title: 'Yeni grup', hint: 'ör. Türkiye', action: 'Ekle');
              if (name == null || name.isEmpty || !ctx.mounted) return;
              Navigator.pop(ctx, ref.read(groupProvider.notifier).add(name).id);
            },
          ),
        ]),
      );
    });
    if (target == null || !mounted) return;
    ref.read(configListProvider.notifier).setGroup(movable, target);
    setState(_checked.clear);
    nkToast(context, '${movable.length} profil taşındı');
  }

  Future<void> _multiMenu(String v) async {
    final checked = ref.read(configListProvider).where((c) => _checked.contains(c.id)).toList();
    switch (v) {
      case 'move':
        await _moveChecked(checked);
      case 'dup':
        for (final c in checked) {
          if (LockedProfiles.isLocked(c)) continue;
          final n = ref.read(configListProvider.notifier);
          final copy = n.duplicate(c.id);
          if (ref.read(groupProvider).any((g) => g.id == c.group)) n.setGroup({copy.id}, c.group);
        }
        setState(_checked.clear);
      case 'share':
        final links = linksFor(checked);
        if (links.isNotEmpty) await Share.share(links);
      case 'json':
        await shareProfileFile(checked);
      case 'dark':
        final exportable = checked.where((c) => !LockedProfiles.isLocked(c) && DarkTunnel.encodeConfig(c) != null).toList();
        if (exportable.isEmpty) {
          nkToast(context, 'DarkTunnel biçiminde paylaşılabilir profil yok', error: true);
          return;
        }
        await shareDarkTunnelFile(exportable);
      case 'lock':
        await exportLockedFlow(context, checked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(configListProvider);
    final tabs = ref.watch(groupTabsProvider);
    final testing = ref.watch(latencyTesterProvider);
    final controller = _controllerFor([for (final t in tabs) t.$1]);
    final visible = _searching ? _matches(all) : _inGroup(all, _group);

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
      child: Scaffold(
        key: _scaffold,
        drawer: const AppDrawer(),
        appBar: _multi
            ? _multiBar(visible)
            : _searching
                ? _searchBar()
                : _normalBar(visible, testing.isNotEmpty, controller, tabs),
        floatingActionButton: const ConnectButton(),
        floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
        bottomNavigationBar: const ConnectionBar(),
        body: _searching
            ? _list(visible, testing)
            : TabBarView(
                controller: controller,
                children: [for (final (id, _) in tabs) _groupPage(id, all, testing)],
              ),
      ),
    );
  }

  Widget _groupPage(String group, List<VpnConfig> all, Set<String> testing) {
    final list = _inGroup(all, group);
    final sub = ref.watch(subscriptionProvider).where((s) => s.id == group).firstOrNull;
    if (list.isEmpty && sub == null) {
      return NkEmptyState(
        icon: Icons.dns_outlined,
        title: all.isEmpty ? 'Henüz profil yok' : 'Bu grupta profil yok',
        message: 'Panodan bağlantı yapıştırın, abonelik ekleyin ya da elle oluşturun.',
        action: SizedBox(
          width: 220,
          child: NkPillButton(label: 'Profil ekle', icon: Icons.add_rounded, onPressed: _add),
        ),
      );
    }
    return RefreshIndicator(
      color: NkColors.accent,
      backgroundColor: NkColors.surface2,
      onRefresh: () async {
        if (sub != null) {
          await ref.read(subscriptionProvider.notifier).refresh(sub.id);
        } else {
          await ref.read(latencyTesterProvider.notifier).test(list.where((c) => c.info.ready).toList());
        }
      },
      child: _list(list, testing, header: [
        if (sub != null) _SubscriptionCard(sub: sub, count: list.length),
        if (!_multi && list.where((c) => c.info.ready).length > 1)
          AutoTile(
            selected: ref.watch(autoGroupProvider) == group,
            onTap: () => ref.read(selectedIdProvider.notifier).select('auto:$group'),
          ),
      ]),
    );
  }

  Widget _list(List<VpnConfig> list, Set<String> testing, {List<Widget> header = const []}) {
    final auto = ref.watch(autoGroupProvider);
    final selectedId = auto == null ? ref.watch(selectedConfigProvider)?.id : null;
    final activeId = ref.watch(connectionProvider.select((s) => s.isConnected ? s.activeConfig?.id : null));
    if (list.isEmpty && header.isEmpty) {
      return const NkEmptyState(icon: Icons.search_off_rounded, title: 'Eşleşen profil yok');
    }
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(NkSpace.md, NkSpace.md, NkSpace.md, 56),
      itemCount: header.length + list.length,
      itemBuilder: (context, i) {
        if (i < header.length) return header[i];
        final c = list[i - header.length];
        return ProfileTile(
          config: c,
          selected: !_multi && c.id == selectedId,
          connected: c.id == activeId,
          testing: testing.contains(c.id),
          multiSelect: _multi,
          checked: _checked.contains(c.id),
          onTap: () => _onTap(c),
          onLongPress: () {
            HapticFeedback.mediumImpact();
            setState(() => _checked.add(c.id));
          },
          onTest: () => _test([c]),
          onShare: () => showShareSheet(context, c),
          onEdit: () => context.push('/profile/${c.id}'),
          onDelete: () => _delete(c),
        );
      },
    );
  }

  PreferredSizeWidget _normalBar(
      List<VpnConfig> visible, bool testing, TabController controller, List<(String, String)> tabs) {
    return AppBar(
      titleSpacing: 0,
      leading: IconButton(
        tooltip: 'Menü',
        icon: const Icon(Icons.menu_rounded),
        onPressed: () => _scaffold.currentState?.openDrawer(),
      ),
      title: const NkWordmark(),
      actions: [
        IconButton(
          tooltip: 'Gecikmeleri test et',
          onPressed: testing ? null : () => _test(visible),
          icon: testing
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.bolt_outlined),
        ),
        IconButton(tooltip: 'Profil ekle', onPressed: _add, icon: const Icon(Icons.add_rounded)),
        PopupMenuButton<String>(
          tooltip: 'Diğer',
          onSelected: _menu,
          itemBuilder: (_) => [
            _item('search', Icons.search_rounded, 'Ara'),
            const PopupMenuDivider(),
            _check('sort-manual', 'Ekleme sırası', _sort == _Sort.manual),
            _check('sort-name', 'Ada göre', _sort == _Sort.name),
            _check('sort-latency', 'Gecikmeye göre', _sort == _Sort.latency),
            _check('sort-protocol', 'Protokole göre', _sort == _Sort.protocol),
            const PopupMenuDivider(),
            _item('update-subs', Icons.sync_rounded, 'Abonelikleri güncelle'),
            _item('export', Icons.ios_share_rounded, 'Tüm bağlantıları paylaş'),
            _item('backup', Icons.save_alt_rounded, 'Yedekle'),
            _item('restore', Icons.settings_backup_restore_rounded, 'Yedekten geri yükle'),
          ],
        ),
      ],
      bottom: TabBar(
        controller: controller,
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        labelColor: NkColors.accent,
        unselectedLabelColor: NkColors.text2,
        labelStyle: NkText.label.copyWith(fontWeight: FontWeight.w700),
        unselectedLabelStyle: NkText.label,
        tabs: [for (final (_, name) in tabs) Tab(text: name, height: 42)],
      ),
    );
  }

  PreferredSizeWidget _searchBar() {
    return AppBar(
      leading: IconButton(
        tooltip: 'Aramayı kapat',
        icon: const Icon(Icons.arrow_back_rounded),
        onPressed: () => setState(() {
          _searching = false;
          _search.clear();
        }),
      ),
      titleSpacing: 0,
      title: TextField(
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
      ),
    );
  }

  PreferredSizeWidget _multiBar(List<VpnConfig> visible) {
    return AppBar(
      backgroundColor: NkColors.surface,
      leading: IconButton(
        tooltip: 'Seçimi bırak',
        icon: const Icon(Icons.close_rounded),
        onPressed: () => setState(_checked.clear),
      ),
      title: Text('${_checked.length} seçildi'),
      actions: [
        IconButton(
          tooltip: 'Tümünü seç',
          icon: const Icon(Icons.select_all_rounded),
          onPressed: () => setState(() => _checked.addAll(visible.map((c) => c.id))),
        ),
        IconButton(
          tooltip: 'Test et',
          icon: const Icon(Icons.bolt_outlined),
          onPressed: () {
            _test(ref.read(configListProvider).where((c) => _checked.contains(c.id)).toList());
            setState(_checked.clear);
          },
        ),
        IconButton(
          tooltip: 'Sil',
          icon: const Icon(Icons.delete_outline_rounded, color: NkColors.danger),
          onPressed: _deleteChecked,
        ),
        PopupMenuButton<String>(
          tooltip: 'Diğer',
          onSelected: _multiMenu,
          itemBuilder: (_) => [
            _item('move', Icons.drive_file_move_outline, 'Gruba taşı'),
            _item('dup', Icons.copy_all_rounded, 'Çoğalt'),
            _item('share', Icons.ios_share_rounded, 'Bağlantıları paylaş'),
            _item('json', Icons.data_object_rounded, 'JSON dosyası olarak paylaş'),
            _item('dark', Icons.file_upload_outlined, 'DarkTunnel (.dark) olarak paylaş'),
            _item('lock', Icons.lock_outline_rounded, 'Kilitli dosya oluştur'),
          ],
        ),
      ],
    );
  }

  PopupMenuItem<String> _item(String v, IconData icon, String label) => PopupMenuItem(
        value: v,
        child: Row(children: [
          Icon(icon, size: 20, color: NkColors.text2),
          const SizedBox(width: NkSpace.md),
          Text(label),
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
