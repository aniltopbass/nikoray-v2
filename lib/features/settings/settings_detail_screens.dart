import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/app_settings.dart';
import '../../core/providers/settings_provider.dart';
import '../../core/services/geo_data.dart';
import '../../core/services/vpn_channel.dart';
import '../../core/utils/format.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/ui/components.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Per-app filter (split tunnelling)
// ─────────────────────────────────────────────────────────────────────────────

final _installedAppsProvider = FutureProvider.autoDispose<List<InstalledApp>>((ref) => VpnChannel.installedApps());

class AppFilterScreen extends ConsumerStatefulWidget {
  const AppFilterScreen({super.key});
  @override
  ConsumerState<AppFilterScreen> createState() => _AppFilterState();
}

class _AppFilterState extends ConsumerState<AppFilterScreen> {
  final _q = TextEditingController();
  bool _showSystem = false;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider);
    final n = ref.read(settingsProvider.notifier);
    final apps = ref.watch(_installedAppsProvider);
    final selected = s.apps.toSet();

    void toggle(String pkg) {
      final next = {...selected};
      next.contains(pkg) ? next.remove(pkg) : next.add(pkg);
      n.update((x) => x.copyWith(apps: next.toList()..sort()));
    }

    return NkScaffold(
      appBar: AppBar(
        title: const Text('Uygulama filtresi'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'system') setState(() => _showSystem = !_showSystem);
              if (v == 'clear') n.update((x) => x.copyWith(apps: const []));
            },
            itemBuilder: (_) => [
              CheckedPopupMenuItem(value: 'system', checked: _showSystem, child: const Text('Sistem uygulamaları')),
              const PopupMenuItem(value: 'clear', child: Text('Seçimi temizle')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(NkSpace.lg, NkSpace.sm, NkSpace.lg, NkSpace.md),
            child: NkSegmented<String>(
              value: s.appMode,
              items: const {'all': 'Tümü', 'allow': 'Yalnızca seçilen', 'bypass': 'Seçilen hariç'},
              onChanged: (v) => n.update((x) => x.copyWith(appMode: v)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: NkSpace.lg),
            child: Text(
              switch (s.appMode) {
                'allow' => 'Yalnızca işaretli uygulamalar VPN’den geçer.',
                'bypass' => 'İşaretli uygulamalar VPN’i atlar, doğrudan bağlanır.',
                _ => 'Tüm uygulamalar VPN’den geçer. Filtre için bir mod seçin.',
              },
              style: NkText.caption,
            ),
          ),
          if (s.appMode != 'all') ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(NkSpace.lg, NkSpace.md, NkSpace.lg, NkSpace.sm),
              child: TextField(
                controller: _q,
                onChanged: (_) => setState(() {}),
                style: NkText.body,
                decoration: const InputDecoration(
                  hintText: 'Uygulama ara',
                  prefixIcon: Icon(Icons.search_rounded, color: NkColors.text3),
                ),
              ),
            ),
            Expanded(
              child: apps.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => NkEmptyState(icon: Icons.error_outline, title: 'Uygulamalar okunamadı', message: '$e'),
                data: (list) {
                  if (list.isEmpty) {
                    return const NkEmptyState(
                      icon: Icons.apps_rounded,
                      title: 'Uygulama listesi yalnızca Android’de',
                    );
                  }
                  final q = _q.text.trim().toLowerCase();
                  final shown = list
                      .where((a) => _showSystem || !a.system || selected.contains(a.package))
                      .where((a) => q.isEmpty || a.label.toLowerCase().contains(q) || a.package.contains(q))
                      .toList()
                    ..sort((a, b) {
                      final sa = selected.contains(a.package) ? 0 : 1;
                      final sb = selected.contains(b.package) ? 0 : 1;
                      return sa != sb ? sa - sb : a.label.toLowerCase().compareTo(b.label.toLowerCase());
                    });
                  return ListView.builder(
                    padding: const EdgeInsets.only(bottom: NkSpace.xxl),
                    itemCount: shown.length,
                    itemBuilder: (_, i) {
                      final a = shown[i];
                      final on = selected.contains(a.package);
                      return CheckboxListTile(
                        value: on,
                        onChanged: (_) => toggle(a.package),
                        secondary: a.icon == null
                            ? const NkIconBox(Icons.android_rounded, size: 36)
                            : ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.memory(a.icon!, width: 36, height: 36, gaplessPlayback: true),
                              ),
                        title: Text(a.label, style: NkText.body),
                        subtitle: Text(a.package, style: NkText.caption.copyWith(color: NkColors.text3)),
                        controlAffinity: ListTileControlAffinity.trailing,
                      );
                    },
                  );
                },
              ),
            ),
          ] else
            const Spacer(),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Domain rules
// ─────────────────────────────────────────────────────────────────────────────

class RoutingRulesScreen extends ConsumerStatefulWidget {
  const RoutingRulesScreen({super.key});
  @override
  ConsumerState<RoutingRulesScreen> createState() => _RoutingRulesState();
}

class _RoutingRulesState extends ConsumerState<RoutingRulesScreen> {
  late final _direct = TextEditingController(text: ref.read(settingsProvider).directDomains.join('\n'));
  late final _proxy = TextEditingController(text: ref.read(settingsProvider).proxyDomains.join('\n'));
  late final _block = TextEditingController(text: ref.read(settingsProvider).blockDomains.join('\n'));

  @override
  void dispose() {
    _direct.dispose();
    _proxy.dispose();
    _block.dispose();
    super.dispose();
  }

  void _save() {
    ref.read(settingsProvider.notifier).update((x) => x.copyWith(
          directDomains: AppSettings.splitList(_direct.text),
          proxyDomains: AppSettings.splitList(_proxy.text),
          blockDomains: AppSettings.splitList(_block.text),
        ));
    nkToast(context, 'Kurallar kaydedildi');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    Widget box(String label, String hint, TextEditingController c, IconData icon, Color color) => Padding(
          padding: const EdgeInsets.only(bottom: NkSpace.lg),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: NkSpace.sm),
              Text(label, style: NkText.bodyStrong),
            ]),
            const SizedBox(height: NkSpace.sm),
            TextField(
              controller: c,
              minLines: 3,
              maxLines: 8,
              style: NkText.mono.copyWith(color: NkColors.text, fontSize: 13.5),
              decoration: InputDecoration(hintText: hint),
            ),
          ]),
        );

    return NkScaffold(
      appBar: AppBar(
        title: const Text('Alan adı kuralları'),
        actions: [TextButton(onPressed: _save, child: const Text('Kaydet')), const SizedBox(width: NkSpace.sm)],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(NkSpace.lg, NkSpace.sm, NkSpace.lg, NkSpace.xxl),
        children: [
          const _RulePresets(),
          const SizedBox(height: NkSpace.lg),
          Text(
            'Her satıra bir kural. Biçimler: example.com (alt alan adlarıyla), full:www.example.com, '
            'keyword:reklam, regexp:^ads\\., 1.2.3.0/24, geosite:netflix, geoip:tr (geo verileri gerekir). '
            'Öncelik: Engelle → Doğrudan → Proxy.',
            style: NkText.caption,
          ),
          const SizedBox(height: NkSpace.lg),
          box('Engelle', 'ads.example.com', _block, Icons.block_rounded, NkColors.danger),
          box('Doğrudan bağlan', 'turkiye.gov.tr\nkeyword:bank', _direct, Icons.call_made_rounded, NkColors.success),
          box('Her zaman proxy', 'youtube.com', _proxy, Icons.vpn_lock_rounded, NkColors.accent),
          NkPillButton(label: 'KAYDET', icon: Icons.check_rounded, onPressed: _save),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// DNS
// ─────────────────────────────────────────────────────────────────────────────

class DnsSettingsScreen extends ConsumerStatefulWidget {
  const DnsSettingsScreen({super.key});
  @override
  ConsumerState<DnsSettingsScreen> createState() => _DnsSettingsState();
}

class _DnsSettingsState extends ConsumerState<DnsSettingsScreen> {
  late final _remote = TextEditingController(text: ref.read(settingsProvider).remoteDns);
  late final _tun = TextEditingController(text: ref.read(settingsProvider).tunDns);

  static const _presets = {
    'Cloudflare': ('1.1.1.1', '1.1.1.1, 1.0.0.1'),
    'Cloudflare DoH': ('https://1.1.1.1/dns-query', '1.1.1.1, 1.0.0.1'),
    'Google': ('8.8.8.8', '8.8.8.8, 8.8.4.4'),
    'Google DoH': ('https://dns.google/dns-query', '8.8.8.8, 8.8.4.4'),
    'Quad9': ('9.9.9.9', '9.9.9.9, 149.112.112.112'),
    'AdGuard (reklam engeli)': ('94.140.14.14', '94.140.14.14, 94.140.15.15'),
  };

  @override
  void dispose() {
    _remote.dispose();
    _tun.dispose();
    super.dispose();
  }

  void _save() {
    final tun = AppSettings.splitList(_tun.text);
    final ipv4 = RegExp(r'^\d{1,3}(\.\d{1,3}){3}$');
    if (tun.isEmpty || !tun.every(ipv4.hasMatch)) {
      nkToast(context, 'Cihaz DNS’i yalnızca IPv4 adresleri olmalı', error: true);
      return;
    }
    if (_remote.text.trim().isEmpty) {
      nkToast(context, 'Tünel DNS’i boş olamaz', error: true);
      return;
    }
    ref.read(settingsProvider.notifier).update((x) => x.copyWith(remoteDns: _remote.text.trim(), tunDns: tun.join(', ')));
    nkToast(context, 'DNS ayarları kaydedildi');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return NkScaffold(
      appBar: AppBar(
        title: const Text('DNS'),
        actions: [TextButton(onPressed: _save, child: const Text('Kaydet')), const SizedBox(width: NkSpace.sm)],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(NkSpace.lg, NkSpace.sm, NkSpace.lg, NkSpace.xxl),
        children: [
          const NkFormLabel('Hazır ayarlar'),
          Wrap(spacing: NkSpace.sm, runSpacing: NkSpace.sm, children: [
            for (final p in _presets.entries)
              ActionChip(
                label: Text(p.key),
                onPressed: () => setState(() {
                  _remote.text = p.value.$1;
                  _tun.text = p.value.$2;
                }),
              ),
          ]),
          const NkFormLabel('Tünel DNS’i (Xray)'),
          NkField(
            label: 'Sunucular',
            controller: _remote,
            mono: true,
            helper: 'Virgülle ayırın. DoH için https://…/dns-query kullanılabilir.',
          ),
          const NkFormLabel('Cihaz DNS’i (TUN)'),
          NkField(
            label: 'IPv4 adresleri',
            controller: _tun,
            mono: true,
            helper: 'Uygulamaların gördüğü DNS. Sorgular tünelden geçer.',
          ),
          const SizedBox(height: NkSpace.lg),
          NkPillButton(label: 'KAYDET', icon: Icons.check_rounded, onPressed: _save),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TLS fragment
// ─────────────────────────────────────────────────────────────────────────────

class FragmentSettingsScreen extends ConsumerStatefulWidget {
  const FragmentSettingsScreen({super.key});
  @override
  ConsumerState<FragmentSettingsScreen> createState() => _FragmentState();
}

class _FragmentState extends ConsumerState<FragmentSettingsScreen> {
  late final _length = TextEditingController(text: ref.read(settingsProvider).fragmentLength);
  late final _interval = TextEditingController(text: ref.read(settingsProvider).fragmentInterval);
  late String _packets = ref.read(settingsProvider).fragmentPackets;
  late final _noisePacket = TextEditingController(text: ref.read(settingsProvider).noisePacket);
  late final _noiseDelay = TextEditingController(text: ref.read(settingsProvider).noiseDelay);
  late String _noiseType = ref.read(settingsProvider).noiseType;

  @override
  void dispose() {
    _length.dispose();
    _interval.dispose();
    _noisePacket.dispose();
    _noiseDelay.dispose();
    super.dispose();
  }

  static final _range = RegExp(r'^\d+(-\d+)?$');

  void _save() {
    if (!_range.hasMatch(_length.text.trim()) ||
        !_range.hasMatch(_interval.text.trim()) ||
        !_range.hasMatch(_noiseDelay.text.trim()) ||
        (_noiseType == 'rand' && !_range.hasMatch(_noisePacket.text.trim()))) {
      nkToast(context, 'Değerler “10” veya “10-20” biçiminde olmalı', error: true);
      return;
    }
    if (_noisePacket.text.trim().isEmpty) {
      nkToast(context, 'Gürültü paketi boş olamaz', error: true);
      return;
    }
    ref.read(settingsProvider.notifier).update((x) => x.copyWith(
          fragmentPackets: _packets,
          fragmentLength: _length.text.trim(),
          fragmentInterval: _interval.text.trim(),
          noiseType: _noiseType,
          noisePacket: _noisePacket.text.trim(),
          noiseDelay: _noiseDelay.text.trim(),
        ));
    nkToast(context, 'Fragment ve gürültü ayarları kaydedildi');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final on = ref.watch(settingsProvider.select((s) => s.fragment));
    final noiseOn = ref.watch(settingsProvider.select((s) => s.noise));
    return NkScaffold(
      appBar: AppBar(
        title: const Text('Fragment ve gürültü'),
        actions: [TextButton(onPressed: _save, child: const Text('Kaydet')), const SizedBox(width: NkSpace.sm)],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(NkSpace.lg, NkSpace.sm, NkSpace.lg, NkSpace.xxl),
        children: [
          NkGlass(
            child: NkSwitchTile(
              icon: Icons.call_split_rounded,
              iconColor: NkColors.accent,
              title: 'TLS fragment',
              subtitle: 'SNI filtrelemesini atlatmak için el sıkışmayı böler',
              value: on,
              onChanged: (v) => ref.read(settingsProvider.notifier).update((x) => x.copyWith(fragment: v)),
            ),
          ),
          const NkFormLabel('Parametreler'),
          NkSelect(
            label: 'Bölünecek paketler',
            value: _packets,
            options: const ['tlshello', '1-1', '1-2', '1-3', '1-5'],
            labels: const {'tlshello': 'TLS Client Hello (önerilen)'},
            onChanged: (v) => setState(() => _packets = v),
          ),
          NkField(label: 'Parça boyutu (bayt)', controller: _length, hint: '100-200', mono: true),
          NkField(label: 'Aralık (ms)', controller: _interval, hint: '10-20', mono: true),
          Text(
            'Bağlanamıyorsanız boyutu küçültüp aralığı artırın (ör. 10-30 / 20-40). '
            'Fragment yalnızca TLS kullanan profillerde etkilidir.',
            style: NkText.caption.copyWith(color: NkColors.text3),
          ),
          const SizedBox(height: NkSpace.lg),
          NkGlass(
            child: NkSwitchTile(
              icon: Icons.graphic_eq_rounded,
              iconColor: NkColors.accent,
              title: 'Gürültü (noise)',
              subtitle: 'Gerçek paketlerden önce sahte UDP paketleri gönderir (QUIC, WireGuard dışı UDP)',
              value: noiseOn,
              onChanged: (v) => ref.read(settingsProvider.notifier).update((x) => x.copyWith(noise: v)),
            ),
          ),
          const NkFormLabel('Gürültü parametreleri'),
          NkSelect(
            label: 'Paket türü',
            value: _noiseType,
            options: const ['rand', 'str', 'base64'],
            labels: const {'rand': 'Rastgele bayt', 'str': 'Metin', 'base64': 'Base64'},
            onChanged: (v) => setState(() {
              _noiseType = v;
              if (v == 'rand' && !_range.hasMatch(_noisePacket.text.trim())) _noisePacket.text = '10-20';
            }),
          ),
          NkField(
            label: _noiseType == 'rand' ? 'Paket boyutu (bayt)' : 'Paket içeriği',
            controller: _noisePacket,
            hint: _noiseType == 'rand' ? '10-20' : (_noiseType == 'str' ? 'merhaba' : 'aGVsbG8='),
            mono: true,
          ),
          NkField(label: 'Gecikme (ms)', controller: _noiseDelay, hint: '10-16', mono: true),
          const SizedBox(height: NkSpace.xl),
          NkPillButton(label: 'KAYDET', icon: Icons.check_rounded, onPressed: _save),
        ],
      ),
    );
  }
}

class _RulePresets extends ConsumerWidget {
  const _RulePresets();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final n = ref.read(settingsProvider.notifier);
    return NkGlass(
      child: Column(children: [
        NkSwitchTile(
          icon: Icons.block_rounded,
          iconColor: NkColors.danger,
          title: 'Reklamları engelle',
          subtitle: 'geosite:category-ads-all (geo verileri gerekir)',
          value: s.blockAds,
          onChanged: (v) => n.update((x) => x.copyWith(blockAds: v)),
        ),
        NkSwitchTile(
          icon: Icons.flag_outlined,
          iconColor: NkColors.success,
          title: 'Türkiye sitelerini doğrudan bağla',
          subtitle: '.tr alan adları ve Türkiye IP’leri (geoip:tr) VPN dışı',
          value: s.directTr,
          onChanged: (v) => n.update((x) => x.copyWith(directTr: v)),
        ),
      ]),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Geo data (geoip.dat / geosite.dat)
// ─────────────────────────────────────────────────────────────────────────────

class GeoDataScreen extends StatefulWidget {
  const GeoDataScreen({super.key});
  @override
  State<GeoDataScreen> createState() => _GeoDataState();
}

class _GeoDataState extends State<GeoDataScreen> {
  GeoStatus? _status;
  double? _progress;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final st = await GeoData.status();
    if (mounted) setState(() => _status = st);
  }

  Future<void> _download() async {
    setState(() => _progress = 0);
    try {
      await for (final p in GeoData.download()) {
        if (mounted) setState(() => _progress = p);
      }
      if (mounted) nkToast(context, 'Geo verileri güncellendi');
    } catch (e) {
      if (mounted) nkToast(context, 'İndirilemedi: $e', error: true);
    }
    if (mounted) setState(() => _progress = null);
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final st = _status;
    return NkScaffold(
      appBar: AppBar(title: const Text('Geo verileri')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: NkSpace.xxl),
        children: [
          NkSection(children: [
            NkTile(
              icon: st?.ready == true ? Icons.check_circle_outline_rounded : Icons.cloud_off_outlined,
              iconColor: st?.ready == true ? NkColors.success : NkColors.text3,
              title: st == null ? 'Denetleniyor…' : (st.ready ? 'Yüklü' : 'Yüklü değil'),
              subtitle: st?.ready == true
                  ? '${Fmt.bytes(st!.bytes)} · güncellendi ${Fmt.ago(st.updatedAt)}'
                  : 'Ülke ve kategori kuralları için gereklidir',
            ),
          ]),
          if (_progress != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: NkSpace.lg, vertical: NkSpace.sm),
              child: LinearProgressIndicator(value: _progress, minHeight: 4),
            ),
          Padding(
            padding: const EdgeInsets.all(NkSpace.lg),
            child: NkPillButton(
              label: st?.ready == true ? 'GÜNCELLE' : 'İNDİR',
              icon: Icons.download_rounded,
              busy: _progress != null,
              onPressed: _download,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: NkSpace.xl),
            child: Text(
              'Loyalsoldier/v2ray-rules-dat kaynağından yaklaşık 25 MB indirilir. Sonrasında kurallarda '
              'geoip:tr, geoip:ir, geosite:category-ads-all, geosite:netflix gibi değerler kullanılabilir.',
              style: NkText.caption.copyWith(color: NkColors.text3),
            ),
          ),
        ],
      ),
    );
  }
}
