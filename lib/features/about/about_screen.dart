import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/models/protocols.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/ui/components.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  static const _telegram = 'https://t.me/Nikadoradmin';
  static const _bot = 'https://t.me/Nikadorvpndosyakodu_bot';

  static void _open(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

  @override
  Widget build(BuildContext context) {
    final ready = ProtocolInfo.all.where((p) => p.ready).map((p) => p.label).join(', ');
    final soon = ProtocolInfo.all.where((p) => !p.ready).map((p) => p.label).join(', ');
    return NkScaffold(
      appBar: AppBar(title: const Text('Hakkında')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: NkSpace.xxl),
        children: [
          const SizedBox(height: NkSpace.xl),
          Center(
            child: Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(color: NkColors.accent, borderRadius: BorderRadius.circular(22)),
              alignment: Alignment.center,
              child: const Text('N',
                  style: TextStyle(fontSize: 40, fontWeight: FontWeight.w900, color: NkColors.onAccent)),
            ),
          ),
          const SizedBox(height: NkSpace.md),
          Center(child: Text('NikoRay', style: NkText.title)),
          const SizedBox(height: NkSpace.xs),
          Center(
            child: FutureBuilder<PackageInfo>(
              future: PackageInfo.fromPlatform(),
              builder: (_, snap) => Text(
                snap.hasData ? 'Sürüm ${snap.data!.version} (${snap.data!.buildNumber})' : ' ',
                style: NkText.caption,
              ),
            ),
          ),
          const SizedBox(height: NkSpace.md),
          NkSection(title: 'İletişim', children: [
            NkTile(
              icon: Icons.send_rounded,
              title: 'Telegram',
              subtitle: '@Nikadoradmin',
              trailing: const Icon(Icons.open_in_new_rounded, size: 18, color: NkColors.text3),
              onTap: () => _open(_telegram),
            ),
            NkTile(
              icon: Icons.smart_toy_outlined,
              title: 'Nikador VPN botu',
              subtitle: '@Nikadorvpndosyakodu_bot',
              trailing: const Icon(Icons.open_in_new_rounded, size: 18, color: NkColors.text3),
              onTap: () => _open(_bot),
            ),
          ]),
          NkSection(title: 'Motor', children: [
            const NkTile(icon: Icons.memory_rounded, title: 'Xray-core', subtitle: 'libv2ray (AndroidLibXrayLite)'),
            const NkTile(icon: Icons.settings_ethernet_rounded, title: 'hev-socks5-tunnel', subtitle: 'TUN → SOCKS5'),
            NkTile(
                icon: Icons.check_circle_outline_rounded, iconColor: NkColors.success, title: 'Hazır', subtitle: ready),
            NkTile(icon: Icons.schedule_rounded, iconColor: NkColors.warning, title: 'Yol haritası', subtitle: soon),
          ]),
          NkSection(children: [
            NkTile(icon: Icons.fingerprint_rounded, title: 'HWID', onTap: () => context.push('/tools/hwid')),
            NkTile(icon: Icons.receipt_long_outlined, title: 'Günlük', onTap: () => context.push('/logs')),
          ]),
        ],
      ),
    );
  }
}
