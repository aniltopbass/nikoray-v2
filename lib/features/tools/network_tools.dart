import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/connection_provider.dart';
import '../../core/providers/settings_provider.dart';
import '../../core/services/net_tools.dart';
import '../../core/services/vpn_channel.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../shared/ui/components.dart';
import 'diagnostic_tools.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Payload generator (HTTP Custom / HTTP Injector placeholder syntax)
// ─────────────────────────────────────────────────────────────────────────────

class PayloadGeneratorScreen extends StatefulWidget {
  const PayloadGeneratorScreen({super.key});
  @override
  State<PayloadGeneratorScreen> createState() => _PayloadState();
}

class _PayloadState extends State<PayloadGeneratorScreen> {
  final _host = TextEditingController(text: 'bug.example.com');
  String _method = 'CONNECT';
  String _inject = 'normal';
  String _split = '';
  String _multi = 'rotate';
  final Map<String, bool> _headers = {
    'Host': true,
    'X-Online-Host': false,
    'X-Forward-Host': false,
    'X-Forwarded-For': false,
    'Connection: Keep-Alive': true,
    'User-Agent': true,
    'Referer': false,
  };

  static const _methods = [
    'CONNECT', 'GET', 'POST', 'PUT', 'HEAD', 'OPTIONS', 'TRACE', 'PATCH', 'DELETE',
    'PROPATCH', 'PROPFIND', 'MOVE', 'COPY', 'LOCK', 'UNLOCK', 'ACL',
  ];
  static const _injects = {
    'normal': 'Normal',
    'front': 'Front inject',
    'back': 'Back inject',
    'frontq': 'Front query',
    'backq': 'Back query',
  };

  String get _payload {
    final hosts = _hosts;
    // Several bug hosts: the engine picks one per connection ([rotate=…] / [random=…]).
    final bug = hosts.isEmpty
        ? 'bug.example.com'
        : hosts.length == 1
            ? hosts.first
            : '[$_multi=${hosts.join(';')}]';
    final hdr = StringBuffer();
    _headers.forEach((k, on) {
      if (!on) return;
      switch (k) {
        case 'Connection: Keep-Alive':
          hdr.write('Connection: Keep-Alive[crlf]');
        case 'User-Agent':
          hdr.write('User-Agent: [ua][crlf]');
        case 'Referer':
          hdr.write('Referer: http://$bug/[crlf]');
        default:
          hdr.write('$k: $bug[crlf]');
      }
    });
    final split = _split.isEmpty ? '' : _split;
    final m = _method;
    switch (_inject) {
      case 'front':
        return '$m http://$bug/ [protocol][crlf]$hdr[crlf]$split'
            'CONNECT [host_port] [protocol][crlf][crlf]';
      case 'back':
        return 'CONNECT [host_port] [protocol][crlf][crlf]$split'
            '$m http://$bug/ [protocol][crlf]$hdr[crlf]';
      case 'frontq':
        return '$m $bug@[host_port] [protocol][crlf]$split$hdr[crlf]';
      case 'backq':
        return '$m [host_port]@$bug [protocol][crlf]$split$hdr[crlf]';
      default:
        return '$m [host_port] [protocol][crlf]$split$hdr[crlf]';
    }
  }

  List<String> get _hosts =>
      _host.text.split(RegExp(r'[\s,;]+')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();

  @override
  void dispose() {
    _host.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = _payload;
    return NkScaffold(
      appBar: AppBar(title: const Text('Payload oluşturucu')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(NkSpace.lg, NkSpace.sm, NkSpace.lg, NkSpace.xxl),
        children: [
          NkField(
            label: 'Bug host / SNI host',
            controller: _host,
            keyboard: TextInputType.url,
            helper: 'Birden çok host için virgülle ayırın',
            onChanged: (_) => setState(() {}),
          ),
          if (_hosts.length > 1)
            NkSelect(
              label: 'Birden çok host',
              value: _multi,
              options: const ['rotate', 'random'],
              labels: const {'rotate': 'Her bağlantıda sıradaki ([rotate])', 'random': 'Rastgele ([random])'},
              onChanged: (v) => setState(() => _multi = v),
            ),
          Row(children: [
            Expanded(
              child: NkSelect(
                label: 'Yöntem',
                value: _method,
                options: _methods,
                onChanged: (v) => setState(() => _method = v),
              ),
            ),
            const SizedBox(width: NkSpace.md),
            Expanded(
              child: NkSelect(
                label: 'Enjeksiyon',
                value: _inject,
                options: _injects.keys.toList(),
                labels: _injects,
                onChanged: (v) => setState(() => _inject = v),
              ),
            ),
          ]),
          NkSelect(
            label: 'Bölme (split)',
            value: _split,
            options: const ['', '[split]', '[delay_split]', '[instant_split]'],
            labels: const {'': 'Yok'},
            onChanged: (v) => setState(() => _split = v),
          ),
          const NkFormLabel('Ek başlıklar'),
          Wrap(spacing: NkSpace.sm, runSpacing: NkSpace.sm, children: [
            for (final k in _headers.keys)
              FilterChip(
                label: Text(k),
                selected: _headers[k]!,
                onSelected: (v) => setState(() => _headers[k] = v),
              ),
          ]),
          const NkFormLabel('Payload'),
          Container(
            padding: const EdgeInsets.all(NkSpace.md),
            decoration: BoxDecoration(
              color: NkColors.surface,
              borderRadius: BorderRadius.circular(NkRadius.md),
              border: Border.all(color: NkColors.border),
            ),
            child: SelectableText(p, style: NkText.mono.copyWith(color: NkColors.text)),
          ),
          const SizedBox(height: NkSpace.sm),
          Text(
            '[host_port], [protocol], [crlf], [ua], [rotate=a;b] gibi yer tutucular bağlantı anında doldurulur. '
            'Kopyalayıp bir SSH profilinin Payload alanına (SSH + Payload veya WebSocket modu) yapıştırın.',
            style: NkText.caption.copyWith(color: NkColors.text3),
          ),
          const SizedBox(height: NkSpace.lg),
          NkPillButton(label: 'KOPYALA', icon: Icons.copy_rounded, onPressed: () => nkCopy(context, p, label: 'Payload')),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Mobile IP hunter
// ─────────────────────────────────────────────────────────────────────────────

class IpHunterScreen extends StatefulWidget {
  const IpHunterScreen({super.key});
  @override
  State<IpHunterScreen> createState() => _IpHunterState();
}

class _IpHunterState extends State<IpHunterScreen> {
  final _targets = TextEditingController(text: '10.1., 10.10., 100.64.');
  Timer? _timer;
  List<LocalAddress> _now = const [];
  final List<(DateTime, String)> _seen = [];
  String? _match;

  bool get _running => _timer != null;

  List<String> get _prefixes =>
      _targets.text.split(RegExp(r'[\s,;]+')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();

  @override
  void initState() {
    super.initState();
    _poll();
  }

  Future<void> _poll() async {
    final all = await NetTools.localAddresses();
    if (!mounted) return;
    final mobile = all.where((a) => a.isMobile).toList();
    setState(() => _now = mobile.isEmpty ? all : mobile);
    if (!_running) return;
    for (final a in mobile) {
      if (_seen.isEmpty || _seen.first.$2 != a.address) _seen.insert(0, (DateTime.now(), a.address));
      if (_prefixes.any(a.address.startsWith)) {
        HapticFeedback.heavyImpact();
        setState(() => _match = a.address);
        _stop();
        if (mounted) nkToast(context, 'Hedef IP bulundu: ${a.address}');
        return;
      }
    }
  }

  void _start() {
    FocusScope.of(context).unfocus();
    setState(() {
      _match = null;
      _timer = Timer.periodic(const Duration(seconds: 2), (_) => _poll());
    });
    _poll();
  }

  void _stop() {
    _timer?.cancel();
    setState(() => _timer = null);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _targets.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final current = _now.where((a) => a.isMobile).map((a) => a.address).toList();
    return ToolPage(title: 'Mobil IP avcısı', children: [
      NkField(
        label: 'Hedef IP ön ekleri',
        controller: _targets,
        helper: 'Virgülle ayırın. Örn: 10.1., 10.10., 100.64.',
        mono: true,
      ),
      NkGlass(
        child: Padding(
          padding: const EdgeInsets.all(NkSpace.lg),
          child: Row(children: [
            NkIconBox(
              _match != null ? Icons.check_circle_rounded : Icons.sim_card_outlined,
              color: _match != null ? NkColors.success : (_running ? NkColors.accent : NkColors.text2),
              size: 44,
            ),
            const SizedBox(width: NkSpace.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  _match != null ? 'Eşleşti' : (_running ? 'İzleniyor…' : 'Mobil veri IP’si'),
                  style: NkText.caption,
                ),
                const SizedBox(height: 2),
                Text(
                  _match ?? (current.isEmpty ? 'Mobil veri bulunamadı' : current.join(', ')),
                  style: NkText.heading.copyWith(fontFamily: 'monospace'),
                ),
              ]),
            ),
          ]),
        ),
      ),
      const SizedBox(height: NkSpace.sm),
      Text(
        'Başlattıktan sonra uçak modunu açıp kapatın; yeni IP hedef aralığa girdiğinde telefon titrer.',
        style: NkText.caption.copyWith(color: NkColors.text3),
      ),
      const SizedBox(height: NkSpace.md),
      Expanded(
        child: NkConsole(
          emptyText: 'Görülen IP’ler burada listelenir',
          lines: [
            for (final s in _seen)
              NkLine('${Fmt.time(s.$1)}  ${s.$2}',
                  _prefixes.any(s.$2.startsWith) ? NkColors.success : NkColors.text2),
          ],
        ),
      ),
      const SizedBox(height: NkSpace.md),
      NkPillButton(
        label: _running ? 'DURDUR' : 'BAŞLAT',
        icon: _running ? Icons.stop_rounded : Icons.play_arrow_rounded,
        style: _running ? NkPillStyle.neutral : NkPillStyle.primary,
        onPressed: _running ? _stop : _start,
      ),
    ]);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Hotspot sharing (Xray listens on all interfaces)
// ─────────────────────────────────────────────────────────────────────────────

class HotspotScreen extends ConsumerStatefulWidget {
  const HotspotScreen({super.key});
  @override
  ConsumerState<HotspotScreen> createState() => _HotspotState();
}

class _HotspotState extends ConsumerState<HotspotScreen> {
  List<LocalAddress> _addrs = const [];

  @override
  void initState() {
    super.initState();
    NetTools.localAddresses().then((a) {
      if (mounted) setState(() => _addrs = a);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider);
    final connected = ref.watch(connectionProvider.select((c) => c.isConnected));
    final n = ref.read(settingsProvider.notifier);
    final shared = _addrs.where((a) => !a.isMobile).toList();

    Future<void> editPort(bool http) async {
      final v = await nkPrompt(context,
          title: http ? 'HTTP proxy portu' : 'SOCKS5 portu',
          initial: '${http ? s.hotspotHttpPort : s.hotspotSocksPort}',
          keyboard: TextInputType.number);
      final p = int.tryParse(v ?? '');
      if (p == null || p < 1024 || p > 65535) return;
      n.update((x) => http ? x.copyWith(hotspotHttpPort: p) : x.copyWith(hotspotSocksPort: p));
    }

    return NkScaffold(
      appBar: AppBar(title: const Text('Hotspot paylaşımı')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: NkSpace.xxl),
        children: [
          NkSection(
            footer: connected && s.hotspot ? null : 'Değişiklik bir sonraki bağlantıda uygulanır.',
            children: [
              NkSwitchTile(
                icon: Icons.wifi_tethering_rounded,
                iconColor: NkColors.success,
                title: 'Proxy ile paylaş',
                subtitle: 'Hotspot’a bağlı cihazlar VPN’i kullanabilir',
                value: s.hotspot,
                onChanged: (v) => n.update((x) => x.copyWith(hotspot: v)),
              ),
              NkValueTile(title: 'HTTP proxy portu', value: '${s.hotspotHttpPort}', onTap: () => editPort(true)),
              NkValueTile(title: 'SOCKS5 portu', value: '${s.hotspotSocksPort}', onTap: () => editPort(false)),
            ],
          ),
          NkSection(
            title: 'Diğer cihazda girilecek adres',
            children: [
              if (shared.isEmpty)
                const NkTile(
                  icon: Icons.portable_wifi_off_rounded,
                  title: 'Hotspot arayüzü bulunamadı',
                  subtitle: 'Önce telefonun kişisel erişim noktasını açın',
                )
              else
                for (final a in shared) ...[
                  NkTile(
                    icon: Icons.http_rounded,
                    title: '${a.address}:${s.hotspotHttpPort}',
                    subtitle: 'HTTP proxy · ${a.interface}',
                    trailing: const Icon(Icons.copy_rounded, size: 18, color: NkColors.text3),
                    onTap: () => nkCopy(context, '${a.address}:${s.hotspotHttpPort}', label: 'Adres'),
                  ),
                  NkTile(
                    icon: Icons.lan_rounded,
                    title: '${a.address}:${s.hotspotSocksPort}',
                    subtitle: 'SOCKS5 · ${a.interface}',
                    trailing: const Icon(Icons.copy_rounded, size: 18, color: NkColors.text3),
                    onTap: () => nkCopy(context, '${a.address}:${s.hotspotSocksPort}', label: 'Adres'),
                  ),
                ],
            ],
          ),
          const NkSection(title: 'Nasıl kullanılır', children: [
            NkTile(icon: Icons.looks_one_outlined, title: 'Telefonda hotspot’u açın ve VPN’e bağlanın'),
            NkTile(icon: Icons.looks_two_outlined, title: 'Diğer cihazı bu hotspot’a bağlayın'),
            NkTile(
              icon: Icons.looks_3_outlined,
              title: 'Wi-Fi ayarlarında Proxy → Manuel seçin',
              subtitle: 'Sunucu ve port olarak yukarıdaki HTTP adresini girin',
            ),
          ]),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// HWID
// ─────────────────────────────────────────────────────────────────────────────

class HwidScreen extends StatefulWidget {
  const HwidScreen({super.key});
  @override
  State<HwidScreen> createState() => _HwidState();
}

class _HwidState extends State<HwidScreen> {
  String? _hwid;

  @override
  void initState() {
    super.initState();
    VpnChannel.hwid().then((v) {
      if (mounted) setState(() => _hwid = v);
    }).catchError((Object e) {
      if (mounted) setState(() => _hwid = 'okunamadı');
    });
  }

  @override
  Widget build(BuildContext context) {
    return ToolPage(title: 'HWID', children: [
      NkGlass(
        child: Padding(
          padding: const EdgeInsets.all(NkSpace.xl),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Cihaz kimliği', style: NkText.caption),
            const SizedBox(height: NkSpace.sm),
            _hwid == null
                ? const LinearProgressIndicator()
                : SelectableText(_hwid!, style: NkText.mono.copyWith(fontSize: 16, color: NkColors.text)),
          ]),
        ),
      ),
      const SizedBox(height: NkSpace.md),
      Text(
        'Bu kimlik cihaza özeldir ve uygulama yeniden kurulsa da aynı kalır. Profil sağlayıcınız kilitli '
        'profil hazırlarken bu değeri isteyebilir.',
        style: NkText.caption.copyWith(color: NkColors.text3),
      ),
      const Spacer(),
      NkPillButton(
        label: 'KOPYALA',
        icon: Icons.copy_rounded,
        onPressed: _hwid == null ? null : () => nkCopy(context, _hwid!, label: 'HWID'),
      ),
    ]);
  }
}
