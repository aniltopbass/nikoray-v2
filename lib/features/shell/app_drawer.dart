import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../core/models/vpn_config.dart';
import '../../core/providers/config_list_provider.dart';
import '../../core/providers/connection_provider.dart';
import '../../core/theme/app_theme.dart';
import '../home/connection_bar.dart';

/// "NikoRay" wordmark used in the app bar and the menu.
class NkWordmark extends StatelessWidget {
  const NkWordmark({super.key});

  @override
  Widget build(BuildContext context) => Text.rich(
        const TextSpan(children: [
          TextSpan(text: 'Niko', style: TextStyle(color: NkColors.accent)),
          TextSpan(text: 'Ray'),
        ]),
        style: NkText.title.copyWith(fontSize: 20),
      );
}

/// Side menu with every top-level page.
class AppDrawer extends ConsumerWidget {
  const AppDrawer({super.key});

  static const _sections = [
    [
      (Icons.folder_outlined, 'Gruplar', '/groups'),
      (Icons.rss_feed_rounded, 'Abonelikler', '/subscriptions'),
      (Icons.alt_route_rounded, 'Yönlendirme', '/settings/rules'),
    ],
    [
      (Icons.handyman_outlined, 'Araçlar', '/tools'),
      (Icons.receipt_long_outlined, 'Günlük', '/logs'),
      (Icons.settings_outlined, 'Ayarlar', '/settings'),
    ],
    [
      (Icons.apps_rounded, 'Uygulama filtresi', '/settings/apps'),
      (Icons.language_rounded, 'DNS', '/settings/dns'),
      (Icons.info_outline_rounded, 'Hakkında', '/about'),
    ],
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(connectionProvider);
    final active = st.isConnected ? st.activeConfig : ref.watch(selectedConfigProvider);
    final status = connectionLabel(st);

    Widget item(IconData icon, String label, {String? route}) {
      final selected = route == null;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: NkSpace.sm, vertical: 1),
        child: ListTile(
          minTileHeight: 48,
          selected: selected,
          selectedTileColor: NkColors.accentSoft(),
          selectedColor: NkColors.accent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(NkRadius.md)),
          leading: Icon(icon, size: 22, color: selected ? NkColors.accent : NkColors.text2),
          title: Text(label, style: NkText.body.copyWith(color: selected ? NkColors.accent : NkColors.text)),
          onTap: () {
            Navigator.pop(context);
            if (route != null) context.push(route);
          },
        ),
      );
    }

    return Drawer(
      backgroundColor: NkColors.surface,
      shape: const RoundedRectangleBorder(),
      child: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(NkSpace.lg, NkSpace.lg, NkSpace.lg, NkSpace.lg),
            child: Row(children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: NkColors.accent, borderRadius: BorderRadius.circular(NkRadius.md)),
                child: Text('NR', style: NkText.heading.copyWith(color: NkColors.onAccent, fontWeight: FontWeight.w900)),
              ),
              const SizedBox(width: NkSpace.md),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const NkWordmark(),
                  FutureBuilder<PackageInfo>(
                    future: PackageInfo.fromPlatform(),
                    builder: (_, snap) => Text(
                      [if (snap.hasData) 'v${snap.data!.version}', status].join(' · '),
                      style: NkText.caption,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ]),
              ),
            ]),
          ),
          const Divider(),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: NkSpace.sm),
              children: [
                item(Icons.dns_outlined, 'Yapılandırmalar'),
                for (final (i, section) in _sections.indexed) ...[
                  if (i > 0) const Divider(height: NkSpace.lg, indent: NkSpace.lg, endIndent: NkSpace.lg),
                  for (final (icon, label, route) in section) item(icon, label, route: route),
                ],
              ],
            ),
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.all(NkSpace.lg),
            child: Row(children: [
              Expanded(
                child: Text(
                  active == null ? 'Profil yok' : '${st.isConnected ? 'Aktif' : 'Seçili'}: ${active.name}',
                  style: NkText.caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: NkSpace.sm),
              Text(
                st.isConnected ? 'Korunuyor' : 'Korunmuyor',
                style: NkText.caption.copyWith(
                  color: st.status == ConnectionStatus.connected ? NkColors.successHi : NkColors.text2,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
