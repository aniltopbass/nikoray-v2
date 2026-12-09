import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/connection_provider.dart';
import '../../core/services/net_tools.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../shared/ui/components.dart';

/// Common layout for tool pages: inputs on top, primary button, output.
class ToolPage extends StatelessWidget {
  const ToolPage({super.key, required this.title, required this.children, this.actions});
  final String title;
  final List<Widget> children;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) {
    return NkScaffold(
      appBar: AppBar(title: Text(title), actions: actions),
      body: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(NkSpace.lg, NkSpace.sm, NkSpace.lg, NkSpace.lg),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        ),
      ),
    );
  }
}

/// "Through the tunnel" switch, only enabled while connected.
class TunnelSwitch extends ConsumerWidget {
  const TunnelSwitch({super.key, required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connected = ref.watch(connectionProvider.select((s) => s.isConnected));
    return NkGlass(
      child: NkTile(
        icon: Icons.vpn_key_outlined,
        iconColor: connected ? NkColors.success : NkColors.text3,
        title: 'Tünel üzerinden',
        subtitle: connected ? 'İstek bağlı VPN sunucusundan çıkar' : 'Yalnızca bağlıyken kullanılabilir',
        enabled: connected,
        onTap: connected ? () => onChanged(!value) : null,
        trailing: Switch(value: connected && value, onChanged: connected ? onChanged : null),
      ),
    );
  }
}

bool useTunnel(WidgetRef ref, bool wanted) => wanted && ref.read(connectionProvider).isConnected;

// ─────────────────────────────────────────────────────────────────────────────
// Host checker
// ─────────────────────────────────────────────────────────────────────────────

class HostCheckerScreen extends ConsumerStatefulWidget {
  const HostCheckerScreen({super.key});
  @override
  ConsumerState<HostCheckerScreen> createState() => _HostCheckerState();
}

class _HostCheckerState extends ConsumerState<HostCheckerScreen> {
  final _host = TextEditingController(text: 'www.google.com');
  String _method = 'GET';
  bool _tunnel = true;
  bool _busy = false;
  final List<NkLine> _out = [];

  Future<void> _run() async {
    FocusScope.of(context).unfocus();
    final host = _host.text.trim();
    if (host.isEmpty) return;
    setState(() {
      _busy = true;
      _out
        ..clear()
        ..add(NkLine('▸ $_method $host${useTunnel(ref, _tunnel) ? '  (tünel)' : ''}', NkColors.text3));
    });
    final r = await NetTools.httpCheck(host, method: _method, viaTunnel: useTunnel(ref, _tunnel));
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (r.error != null) {
        _out.add(NkLine('✕ ${r.error}', NkColors.danger));
        return;
      }
      final ok = r.statusCode < 400;
      _out.add(NkLine('${ok ? '✓' : '!'} HTTP ${r.statusCode} ${r.reason}  ·  ${r.elapsed.inMilliseconds} ms',
          ok ? NkColors.success : NkColors.warning));
      for (final e in r.headers.entries) {
        _out.add(NkLine('${e.key}: ${e.value}'));
      }
    });
  }

  @override
  void dispose() {
    _host.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ToolPage(title: 'Host denetleyici', children: [
      NkField(label: 'Host veya URL', controller: _host, keyboard: TextInputType.url, hint: 'www.example.com'),
      NkSegmented<String>(
        value: _method,
        items: const {'GET': 'GET', 'HEAD': 'HEAD', 'POST': 'POST', 'OPTIONS': 'OPTIONS'},
        onChanged: (v) => setState(() => _method = v),
      ),
      const SizedBox(height: NkSpace.md),
      TunnelSwitch(value: _tunnel, onChanged: (v) => setState(() => _tunnel = v)),
      const SizedBox(height: NkSpace.md),
      NkPillButton(label: 'DENETLE', icon: Icons.play_arrow_rounded, busy: _busy, onPressed: _run),
      const SizedBox(height: NkSpace.lg),
      Expanded(child: NkConsole(lines: _out, emptyText: 'Sonuçlar burada görünür')),
    ]);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TCP ping
// ─────────────────────────────────────────────────────────────────────────────

class TcpPingScreen extends StatefulWidget {
  const TcpPingScreen({super.key});
  @override
  State<TcpPingScreen> createState() => _TcpPingState();
}

class _TcpPingState extends State<TcpPingScreen> {
  final _host = TextEditingController(text: '1.1.1.1');
  final _port = TextEditingController(text: '443');
  bool _busy = false;
  final List<NkLine> _out = [];

  Future<void> _run() async {
    FocusScope.of(context).unfocus();
    final host = _host.text.trim();
    final port = int.tryParse(_port.text.trim()) ?? 443;
    if (host.isEmpty) return;
    setState(() {
      _busy = true;
      _out
        ..clear()
        ..add(NkLine('▸ TCP $host:$port — 5 deneme', NkColors.text3));
    });
    final results = <int>[];
    for (var i = 1; i <= 5; i++) {
      final ms = await NetTools.tcpPing(host, port);
      if (!mounted) return;
      results.add(ms);
      setState(() => _out.add(ms < 0
          ? NkLine('#$i  zaman aşımı', NkColors.danger)
          : NkLine('#$i  $ms ms', NkColors.latency(ms))));
      await Future<void>.delayed(const Duration(milliseconds: 350));
    }
    final ok = results.where((e) => e >= 0).toList();
    setState(() {
      _busy = false;
      if (ok.isEmpty) {
        _out.add(const NkLine('Sonuç: erişilemiyor (%100 kayıp)', NkColors.danger));
      } else {
        final avg = ok.reduce((a, b) => a + b) ~/ ok.length;
        final loss = ((results.length - ok.length) * 100 / results.length).round();
        _out.add(NkLine('Sonuç: min ${ok.reduce(min)} · ort $avg · maks ${ok.reduce(max)} ms · %$loss kayıp',
            NkColors.text));
      }
    });
  }

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ToolPage(title: 'TCP ping', children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(flex: 3, child: NkField(label: 'Adres', controller: _host, keyboard: TextInputType.url)),
        const SizedBox(width: NkSpace.md),
        Expanded(flex: 2, child: NkField(label: 'Port', controller: _port, keyboard: TextInputType.number)),
      ]),
      NkPillButton(label: 'BAŞLAT', icon: Icons.play_arrow_rounded, busy: _busy, onPressed: _run),
      const SizedBox(height: NkSpace.lg),
      Expanded(child: NkConsole(lines: _out, emptyText: 'Doğrudan bağlantı süresi ölçülür')),
    ]);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// DNS lookup
// ─────────────────────────────────────────────────────────────────────────────

class DnsLookupScreen extends StatefulWidget {
  const DnsLookupScreen({super.key});
  @override
  State<DnsLookupScreen> createState() => _DnsLookupState();
}

class _DnsLookupState extends State<DnsLookupScreen> {
  final _q = TextEditingController(text: 'www.cloudflare.com');
  bool _busy = false;
  final List<NkLine> _out = [];

  Future<void> _run() async {
    FocusScope.of(context).unfocus();
    final q = _q.text.trim();
    if (q.isEmpty) return;
    setState(() {
      _busy = true;
      _out
        ..clear()
        ..add(NkLine('▸ $q', NkColors.text3));
    });
    final isIp = RegExp(r'^[\d.]+$').hasMatch(q) || q.contains(':');
    try {
      if (isIp) {
        final host = await NetTools.reverse(q);
        _out.add(host == null ? const NkLine('PTR kaydı yok', NkColors.warning) : NkLine('PTR  $host', NkColors.success));
      } else {
        final ips = await NetTools.lookup(q);
        _out.addAll(ips.map((e) => NkLine(e, NkColors.success)));
        if (ips.isEmpty) _out.add(const NkLine('Kayıt bulunamadı', NkColors.warning));
      }
    } catch (e) {
      _out.add(NkLine('✕ $e', NkColors.danger));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ToolPage(title: 'DNS sorgu', children: [
      NkField(label: 'Host adı veya IP', controller: _q, keyboard: TextInputType.url),
      NkPillButton(label: 'SORGULA', icon: Icons.search_rounded, busy: _busy, onPressed: _run),
      const SizedBox(height: NkSpace.lg),
      Expanded(child: NkConsole(lines: _out, emptyText: 'Sistem DNS’i ile çözümlenir')),
    ]);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// IP info
// ─────────────────────────────────────────────────────────────────────────────

class IpInfoScreen extends ConsumerStatefulWidget {
  const IpInfoScreen({super.key});
  @override
  ConsumerState<IpInfoScreen> createState() => _IpInfoState();
}

class _IpInfoState extends ConsumerState<IpInfoScreen> {
  bool _tunnel = true;
  bool _busy = false;
  IpInfo? _info;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final i = await NetTools.ipInfo(viaTunnel: useTunnel(ref, _tunnel));
      if (mounted) setState(() => _info = i);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final i = _info;
    return ToolPage(title: 'IP bilgisi', children: [
      TunnelSwitch(value: _tunnel, onChanged: (v) => setState(() => _tunnel = v)),
      const SizedBox(height: NkSpace.lg),
      NkGlass(
        child: Padding(
          padding: const EdgeInsets.all(NkSpace.xl),
          child: _busy && i == null
              ? const SizedBox(height: 160, child: Center(child: CircularProgressIndicator()))
              : _error != null
                  ? Text(_error!, style: NkText.body.copyWith(color: NkColors.danger))
                  : i == null
                      ? const SizedBox.shrink()
                      : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Genel IP adresi', style: NkText.caption),
                          const SizedBox(height: NkSpace.xs),
                          Row(children: [
                            Expanded(child: SelectableText(i.ip, style: NkText.display.copyWith(fontSize: 26))),
                            IconButton(
                              onPressed: () => nkCopy(context, i.ip, label: 'IP'),
                              icon: const Icon(Icons.copy_rounded, size: 20),
                            ),
                          ]),
                          const SizedBox(height: NkSpace.lg),
                          _kv('Konum', [i.flag, i.city, i.country].whereType<String>().join(' ')),
                          _kv('Sağlayıcı', i.isp ?? '—'),
                          _kv('ASN', i.asn ?? '—'),
                        ]),
        ),
      ),
      const Spacer(),
      NkPillButton(label: 'YENİLE', icon: Icons.refresh_rounded, busy: _busy, onPressed: _load),
    ]);
  }

  Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.only(bottom: NkSpace.sm),
        child: Row(children: [
          SizedBox(width: 96, child: Text(k, style: NkText.label)),
          Expanded(child: Text(v, style: NkText.body)),
        ]),
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// Speed test
// ─────────────────────────────────────────────────────────────────────────────

class SpeedTestScreen extends ConsumerStatefulWidget {
  const SpeedTestScreen({super.key});
  @override
  ConsumerState<SpeedTestScreen> createState() => _SpeedTestState();
}

class _SpeedTestState extends ConsumerState<SpeedTestScreen> {
  bool _tunnel = true;
  bool _busy = false;
  double _bps = 0;
  double _peak = 0;
  String? _error;
  StreamSubscription<double>? _sub;

  void _start() {
    setState(() {
      _busy = true;
      _bps = 0;
      _peak = 0;
      _error = null;
    });
    _sub = NetTools.downloadSpeed(viaTunnel: useTunnel(ref, _tunnel)).listen(
      (v) => setState(() {
        _bps = v;
        _peak = max(_peak, v);
      }),
      onError: (Object e) => setState(() {
        _error = '$e';
        _busy = false;
      }),
      onDone: () => setState(() => _busy = false),
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mbps = _bps * 8 / 1e6;
    return ToolPage(title: 'Hız testi', children: [
      TunnelSwitch(value: _tunnel, onChanged: (v) => setState(() => _tunnel = v)),
      const Spacer(),
      Center(
        child: Column(children: [
          Text(mbps.toStringAsFixed(mbps >= 100 ? 0 : 1),
              style: NkText.display.copyWith(fontSize: 64, fontFeatures: const [])),
          Text('Mbit/s  ·  ${Fmt.speed(_bps)}', style: NkText.label),
          const SizedBox(height: NkSpace.lg),
          if (_peak > 0) Text('En yüksek: ${(_peak * 8 / 1e6).toStringAsFixed(1)} Mbit/s', style: NkText.caption),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: NkSpace.md),
              child: Text(_error!, style: NkText.caption.copyWith(color: NkColors.danger), textAlign: TextAlign.center),
            ),
        ]),
      ),
      const SizedBox(height: NkSpace.xl),
      if (_busy) const LinearProgressIndicator(minHeight: 3),
      const Spacer(),
      Text('Cloudflare hız sunucusundan 25 MB indirilir.',
          style: NkText.caption.copyWith(color: NkColors.text3), textAlign: TextAlign.center),
      const SizedBox(height: NkSpace.md),
      NkPillButton(
        label: _busy ? 'DURDUR' : 'BAŞLAT',
        icon: _busy ? Icons.stop_rounded : Icons.play_arrow_rounded,
        style: _busy ? NkPillStyle.neutral : NkPillStyle.primary,
        onPressed: _busy
            ? () {
                _sub?.cancel();
                setState(() => _busy = false);
              }
            : _start,
      ),
    ]);
  }
}
