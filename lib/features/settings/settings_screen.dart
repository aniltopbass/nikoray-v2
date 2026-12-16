import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/app_settings.dart';
import '../../core/providers/config_list_provider.dart';
import '../../core/providers/connection_provider.dart';
import '../../core/providers/settings_provider.dart';
import '../../core/providers/subscription_provider.dart';
import '../../core/services/backup.dart';
import '../../core/services/vpn_channel.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/ui/components.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final n = ref.read(settingsProvider.notifier);
    final connected = ref.watch(connectionProvider.select((c) => c.isConnected));
    void set(AppSettings Function(AppSettings) f) => n.update(f);

    Future<void> number(String title, int current, int lo, int hi, void Function(int) apply) async {
      final v = await nkPrompt(context,
          title: title, initial: '$current', keyboard: TextInputType.number, helper: '$lo – $hi');
      final x = int.tryParse(v ?? '');
      if (x == null) return;
      if (x < lo || x > hi) {
        if (context.mounted) nkToast(context, 'Değer $lo ile $hi arasında olmalı', error: true);
        return;
      }
      apply(x);
    }

    return NkScaffold(
      appBar: AppBar(title: const Text('Ayarlar')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: NkSpace.navClearance),
        children: [
          if (connected)
            Padding(
              padding: const EdgeInsets.fromLTRB(NkSpace.lg, NkSpace.sm, NkSpace.lg, 0),
              child: Container(
                padding: const EdgeInsets.fromLTRB(NkSpace.lg, NkSpace.sm, NkSpace.xs, NkSpace.sm),
                decoration: BoxDecoration(
                  color: NkColors.accentSoft(.08),
                  borderRadius: BorderRadius.circular(NkRadius.md),
                  border: Border.all(color: NkColors.accent.withValues(alpha: .3)),
                ),
                child: Row(children: [
                  const Icon(Icons.info_outline_rounded, size: 18, color: NkColors.accent),
                  const SizedBox(width: NkSpace.sm),
                  Expanded(child: Text('Değişiklikler yeniden bağlanınca uygulanır.', style: NkText.caption)),
                  TextButton(
                    onPressed: () => ref.read(connectionProvider.notifier).reconnect(),
                    child: const Text('Yeniden bağlan'),
                  ),
                ]),
              ),
            ),
          NkSection(title: 'Bağlantı', children: [
            NkSwitchTile(
              icon: Icons.autorenew_rounded,
              title: 'Otomatik yeniden bağlan',
              subtitle: 'Bağlantı düşerse 3 kez yeniden dener',
              value: s.autoReconnect,
              onChanged: (v) => set((x) => x.copyWith(autoReconnect: v)),
            ),
            NkTile(
              icon: Icons.shield_outlined,
              title: 'Kill switch',
              subtitle: 'Sistemde “Her zaman açık VPN” ve “VPN olmadan bağlantıları engelle”',
              onTap: VpnChannel.openVpnSettings,
            ),
            NkSwitchTile(
              icon: Icons.play_circle_outline_rounded,
              title: 'Açılışta otomatik bağlan',
              subtitle: 'Telefon açıldığında son profile bağlanır',
              value: s.connectOnBoot,
              onChanged: (v) {
                set((x) => x.copyWith(connectOnBoot: v));
                VpnChannel.setNativePrefs({'connectOnBoot': v});
              },
            ),
            NkValueTile(
              icon: Icons.speed_rounded,
              title: 'Gecikme testi',
              value: s.latencyMode == 'real' ? 'Gerçek (URL)' : 'TCP',
              subtitle: 'Gerçek test, sunucu üzerinden adrese istek atar',
              onTap: () => set((x) => x.copyWith(latencyMode: x.latencyMode == 'real' ? 'tcp' : 'real')),
            ),
            NkValueTile(
              icon: Icons.timer_outlined,
              title: 'Gecikme testi adresi',
              value: Uri.tryParse(s.testUrl)?.host ?? s.testUrl,
              onTap: () async {
                final v = await nkPrompt(context, title: 'Gecikme testi adresi', initial: s.testUrl);
                if (v != null && v.startsWith('http')) set((x) => x.copyWith(testUrl: v));
              },
            ),
            NkValueTile(
              icon: Icons.network_ping_rounded,
              title: 'Otomatik ping',
              value: s.autoPingSeconds == 0 ? 'Kapalı' : '${s.autoPingSeconds} sn',
              subtitle: 'Bağlıyken tünel üzerinden düzenli istek atar, bağlantıyı canlı tutar (0 = kapalı)',
              onTap: () => number('Otomatik ping aralığı (sn)', s.autoPingSeconds, 0, 3600,
                  (v) => set((x) => x.copyWith(autoPingSeconds: v == 0 ? 0 : v.clamp(5, 3600)))),
            ),
            if (s.autoPingSeconds > 0)
              NkValueTile(
                title: 'Otomatik ping adresi',
                value: s.autoPingUrl.trim().isEmpty ? 'Gecikme testi adresi' : (Uri.tryParse(s.autoPingUrl)?.host ?? s.autoPingUrl),
                onTap: () async {
                  final v = await nkPrompt(context,
                      title: 'Otomatik ping adresi',
                      initial: s.autoPingUrl,
                      helper: 'Boş bırakılırsa gecikme testi adresi kullanılır');
                  if (v == null) return;
                  if (v.trim().isEmpty || v.trim().startsWith('http')) set((x) => x.copyWith(autoPingUrl: v.trim()));
                },
              ),
          ]),
          NkSection(title: 'Yönlendirme', children: [
            NkValueTile(
              icon: Icons.apps_rounded,
              title: 'Uygulama filtresi',
              value: s.appMode == 'all' ? 'Tümü' : '${s.appModeLabel} (${s.apps.length})',
              onTap: () => context.push('/settings/apps'),
            ),
            NkValueTile(
              icon: Icons.alt_route_rounded,
              title: 'Alan adı kuralları',
              value: '${s.directDomains.length + s.proxyDomains.length + s.blockDomains.length} kural',
              onTap: () => context.push('/settings/rules'),
            ),
            NkValueTile(
              icon: Icons.public_rounded,
              title: 'Geo verileri',
              value: 'geoip / geosite',
              onTap: () => context.push('/settings/geo'),
            ),
            NkSwitchTile(
              icon: Icons.lan_outlined,
              title: 'Yerel ağı atla',
              subtitle: '192.168.x.x, 10.x.x.x gibi adresler doğrudan gider',
              value: s.bypassLan,
              onChanged: (v) => set((x) => x.copyWith(bypassLan: v)),
            ),
          ]),
          NkSection(title: 'Abonelik', children: [
            NkValueTile(
              icon: Icons.update_rounded,
              title: 'Otomatik güncelleme',
              value: s.subAutoUpdateHours == 0 ? 'Kapalı' : '${s.subAutoUpdateHours} saatte bir',
              onTap: () async {
                final v = await nkSheet<int>(context, builder: (ctx) {
                  return SafeArea(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      for (final h in const [0, 3, 6, 12, 24])
                        ListTile(
                          title: Text(h == 0 ? 'Kapalı' : '$h saatte bir'),
                          trailing: h == s.subAutoUpdateHours
                              ? const Icon(Icons.check_rounded, color: NkColors.accent)
                              : null,
                          onTap: () => Navigator.pop(ctx, h),
                        ),
                      const SizedBox(height: NkSpace.md),
                    ]),
                  );
                });
                if (v != null) set((x) => x.copyWith(subAutoUpdateHours: v));
              },
            ),
          ]),
          NkSection(title: 'DNS', children: [
            NkValueTile(
              icon: Icons.dns_outlined,
              title: 'DNS sunucuları',
              value: s.remoteDns,
              onTap: () => context.push('/settings/dns'),
            ),
            NkSwitchTile(
              icon: Icons.manage_search_rounded,
              title: 'Alan adı algılama (sniffing)',
              subtitle: 'Kuralların IP yerine alan adıyla eşleşmesini sağlar',
              value: s.sniffing,
              onChanged: (v) => set((x) => x.copyWith(sniffing: v)),
            ),
          ]),
          NkSection(title: 'Gelişmiş', children: [
            NkValueTile(
              icon: Icons.call_split_rounded,
              title: 'Fragment ve gürültü',
              value: switch ((s.fragment, s.noise)) {
                (true, true) => 'İkisi de açık',
                (true, false) => 'Fragment açık',
                (false, true) => 'Gürültü açık',
                _ => 'Kapalı',
              },
              subtitle: 'DPI atlatma: TLS el sıkışmasını böler, sahte UDP paketi ekler',
              onTap: () => context.push('/settings/fragment'),
            ),
            NkSwitchTile(
              icon: Icons.merge_type_rounded,
              title: 'Mux (çoğullama)',
              subtitle: 'Bağlantıları tek tünelde birleştirir; Vision akışında devre dışı',
              value: s.mux,
              onChanged: (v) => set((x) => x.copyWith(mux: v)),
            ),
            if (s.mux)
              NkValueTile(
                title: 'Mux eşzamanlılığı',
                value: '${s.muxConcurrency}',
                onTap: () => number('Mux eşzamanlılığı', s.muxConcurrency, 1, 1024,
                    (v) => set((x) => x.copyWith(muxConcurrency: v))),
              ),
            NkSwitchTile(
              icon: Icons.public_rounded,
              title: 'IPv6',
              subtitle: 'Sunucu IPv6 destekliyorsa açın',
              value: s.ipv6,
              onChanged: (v) => set((x) => x.copyWith(ipv6: v)),
            ),
            NkValueTile(
              icon: Icons.straighten_rounded,
              title: 'MTU',
              value: '${s.mtu}',
              onTap: () => number('MTU', s.mtu, 1280, 9000, (v) => set((x) => x.copyWith(mtu: v))),
            ),
            NkValueTile(
              icon: Icons.bug_report_outlined,
              title: 'Motor günlük seviyesi',
              value: s.logLevel,
              onTap: () async {
                final v = await nkSheet<String>(context, builder: (ctx) {
                  return SafeArea(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      for (final l in const ['none', 'error', 'warning', 'info', 'debug'])
                        ListTile(
                          title: Text(l),
                          trailing: l == s.logLevel ? const Icon(Icons.check_rounded, color: NkColors.accent) : null,
                          onTap: () => Navigator.pop(ctx, l),
                        ),
                      const SizedBox(height: NkSpace.md),
                    ]),
                  );
                });
                if (v != null) set((x) => x.copyWith(logLevel: v));
              },
            ),
          ]),
          NkSection(title: 'Veri', children: [
            NkTile(
              icon: Icons.save_alt_rounded,
              title: 'Yedekle',
              subtitle: 'Profiller, abonelikler ve ayarlar tek dosyada',
              onTap: () => Backup.share(ref),
            ),
            NkTile(
              icon: Icons.settings_backup_restore_rounded,
              title: 'Yedekten geri yükle',
              onTap: () async {
                try {
                  final r = await Backup.pickAndRestore(ref);
                  if (r != null && context.mounted) nkToast(context, '${r.$1} profil, ${r.$2} abonelik geri yüklendi');
                } catch (e) {
                  if (context.mounted) nkToast(context, '$e'.replaceFirst('FormatException: ', ''), error: true);
                }
              },
            ),
            NkTile(
              icon: Icons.restart_alt_rounded,
              title: 'Ayarları varsayılana döndür',
              onTap: () async {
                final ok = await nkConfirm(context,
                    title: 'Ayarlar sıfırlansın mı?',
                    message: 'Profiller ve abonelikler korunur; yalnızca ayarlar varsayılana döner.',
                    confirm: 'Sıfırla');
                if (ok) n.replace(const AppSettings());
              },
            ),
            NkTile(
              icon: Icons.delete_forever_outlined,
              title: 'Tüm profilleri sil',
              danger: true,
              onTap: () async {
                final ok = await nkConfirm(context,
                    title: 'Tüm profiller silinsin mi?',
                    message: 'Bütün profiller ve abonelikler kalıcı olarak silinir. Önce yedek almanız önerilir.',
                    confirm: 'Hepsini sil',
                    destructive: true);
                if (!ok) return;
                ref.read(configListProvider.notifier).replaceAll(const []);
                ref.read(subscriptionProvider.notifier).replaceAll(const []);
                ref.read(selectedIdProvider.notifier).select(null);
              },
            ),
          ]),
          NkSection(children: [
            NkTile(
              icon: Icons.info_outline_rounded,
              title: 'Hakkında',
              onTap: () => context.push('/about'),
            ),
          ]),
        ],
      ),
    );
  }
}
