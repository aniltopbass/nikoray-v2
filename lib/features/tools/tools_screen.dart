import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/settings_provider.dart';
import '../../core/services/vpn_channel.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/ui/components.dart';

class ToolsScreen extends ConsumerWidget {
  const ToolsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hotspot = ref.watch(settingsProvider.select((s) => s.hotspot));
    void go(String p) => context.push(p);
    return NkScaffold(
      appBar: AppBar(title: const Text('Araçlar')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: NkSpace.navClearance),
        children: [
          NkSection(title: 'Ağ tanılama', children: [
            NkTile(
              icon: Icons.travel_explore_rounded,
              iconColor: NkColors.info,
              title: 'Host denetleyici',
              subtitle: 'HTTP yanıt kodu, başlıklar, sunucu ve süre',
              onTap: () => go('/tools/host-checker'),
            ),
            NkTile(
              icon: Icons.network_ping_rounded,
              iconColor: NkColors.info,
              title: 'TCP ping',
              subtitle: 'Bir adres:port için bağlantı süresi',
              onTap: () => go('/tools/tcp-ping'),
            ),
            NkTile(
              icon: Icons.timer_outlined,
              iconColor: NkColors.info,
              title: 'HTTP ping',
              subtitle: 'Art arda HTTP isteği: yanıt kodu ve süre',
              onTap: () => go('/tools/http-ping'),
            ),
            NkTile(
              icon: Icons.radar_rounded,
              iconColor: NkColors.info,
              title: 'Port tarayıcı',
              subtitle: 'Sunucunuzda hangi portların açık olduğunu bulun',
              onTap: () => go('/tools/port-scan'),
            ),
            NkTile(
              icon: Icons.dns_outlined,
              iconColor: NkColors.info,
              title: 'DNS sorgu',
              subtitle: 'Host → IP ve IP → host',
              onTap: () => go('/tools/dns'),
            ),
            NkTile(
              icon: Icons.public_rounded,
              iconColor: NkColors.info,
              title: 'IP bilgisi',
              subtitle: 'Genel IP, ülke ve servis sağlayıcı',
              onTap: () => go('/tools/ip-info'),
            ),
            NkTile(
              icon: Icons.speed_rounded,
              iconColor: NkColors.info,
              title: 'Hız testi',
              subtitle: 'İndirme hızı (doğrudan veya tünel üzerinden)',
              onTap: () => go('/tools/speed'),
            ),
          ]),
          NkSection(title: 'Tünel', children: [
            NkTile(
              icon: Icons.code_rounded,
              iconColor: NkColors.accent,
              title: 'Payload oluşturucu',
              subtitle: 'HTTP Custom / HTTP Injector uyumlu payload',
              onTap: () => go('/tools/payload'),
            ),
            NkTile(
              icon: Icons.track_changes_rounded,
              iconColor: NkColors.accent,
              title: 'Mobil IP avcısı',
              subtitle: 'Mobil veri IP’si hedef aralığa girince uyarır',
              onTap: () => go('/tools/ip-hunter'),
            ),
          ]),
          NkSection(title: 'Paylaşım', children: [
            NkTile(
              icon: Icons.wifi_tethering_rounded,
              iconColor: NkColors.success,
              title: 'Hotspot paylaşımı',
              subtitle: 'VPN’i hotspot’a bağlı cihazlarla proxy üzerinden paylaş',
              trailing: NkBadge(hotspot ? 'AÇIK' : 'KAPALI', color: hotspot ? NkColors.success : NkColors.text3),
              onTap: () => go('/tools/hotspot'),
            ),
          ]),
          NkSection(title: 'Cihaz', children: [
            NkTile(
              icon: Icons.fingerprint_rounded,
              title: 'HWID',
              subtitle: 'Cihaz kimliği (kilitli profiller için)',
              onTap: () => go('/tools/hwid'),
            ),
            NkTile(
              icon: Icons.battery_saver_rounded,
              title: 'Pil optimizasyonu',
              subtitle: 'Arka planda kopmaması için NikoRay’ı muaf tutun',
              onTap: VpnChannel.openBatterySettings,
            ),
            NkTile(
              icon: Icons.vpn_lock_rounded,
              title: 'Sistem VPN ayarları',
              subtitle: 'Her zaman açık VPN ve kill switch',
              onTap: VpnChannel.openVpnSettings,
            ),
          ]),
        ],
      ),
    );
  }
}
