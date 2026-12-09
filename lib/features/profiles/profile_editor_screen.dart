import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../core/models/protocols.dart';
import '../../core/models/vpn_config.dart';
import '../../core/providers/config_list_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/ui/components.dart';

class ProfileEditorScreen extends ConsumerStatefulWidget {
  const ProfileEditorScreen({super.key, this.configId, this.protocol = 'vless'});
  final String? configId;
  final String protocol;

  @override
  ConsumerState<ProfileEditorScreen> createState() => _ProfileEditorScreenState();
}

class _ProfileEditorScreenState extends ConsumerState<ProfileEditorScreen> {
  final _form = GlobalKey<FormState>();
  final Map<String, TextEditingController> _c = {};
  VpnConfig? _orig;
  late String _protocol;
  String _network = 'tcp';
  String _security = 'none';
  String _headerType = 'none';
  String _mode = '';
  String _fp = 'chrome';
  String _cipher = 'auto';
  String _flow = '';
  String _method = 'aes-256-gcm';
  bool _insecure = false;

  TextEditingController c(String k, [String init = '']) => _c.putIfAbsent(k, () => TextEditingController(text: init));

  @override
  void initState() {
    super.initState();
    _orig = ref.read(configListProvider.notifier).byId(widget.configId);
    final o = _orig;
    _protocol = o?.protocol ?? widget.protocol;
    final info = ProtocolInfo.of(_protocol);
    final s = o?.settings ?? const <String, dynamic>{};
    String v(String k, [String d = '']) => (s[k] ?? d).toString();

    c('name', o?.name ?? '');
    c('host', o?.host ?? '');
    c('port', '${o?.port ?? info.defaultPort}');
    c('uuid', v('uuid'));
    c('aid', v('aid', '0'));
    c('password', v('password'));
    c('user', v('user'));
    c('path', v('path', v('wsPath')));
    c('reqHost', v('reqHost', v('wsHost')));
    c('serviceName', v('serviceName'));
    c('seed', v('seed'));
    c('sni', v('sni'));
    c('alpn', v('alpn'));
    c('publicKey', v('publicKey'));
    c('shortId', v('shortId'));
    c('spiderX', v('spiderX'));
    c('secretKey', v('secretKey'));
    c('preSharedKey', v('preSharedKey'));
    c('address', v('address', '172.16.0.2/32'));
    c('reserved', v('reserved'));
    c('mtu', v('mtu', '1420'));

    _network = o?.network ?? (info.id == 'vless' ? 'tcp' : 'ws');
    if (!kTransports.containsKey(_network)) _network = 'tcp';
    _security = o?.security ?? (info.id == 'trojan' || info.id == 'vless' ? 'tls' : 'none');
    _headerType = v('headerType', 'none');
    _mode = v('mode');
    _fp = v('fp', o == null ? 'chrome' : '');
    _cipher = v('cipher', kVmessCiphers.contains(v('security')) ? v('security') : 'auto');
    _flow = v('flow');
    _method = v('method', 'aes-256-gcm');
    _insecure = s['allowInsecure'] == true || s['allowInsecure'] == 'true';
  }

  @override
  void dispose() {
    for (final x in _c.values) {
      x.dispose();
    }
    super.dispose();
  }

  String t(String k) => _c[k]?.text.trim() ?? '';

  Map<String, dynamic> _buildSettings() {
    final info = ProtocolInfo.of(_protocol);
    final base = <String, dynamic>{...?_orig?.settings};
    // drop legacy key names so the profile has one canonical shape
    for (final k in const ['wsPath', 'wsHost', 'security']) {
      base.remove(k);
    }
    switch (_protocol) {
      case 'vmess':
        base.addAll({'uuid': t('uuid'), 'aid': int.tryParse(t('aid')) ?? 0, 'cipher': _cipher});
      case 'vless':
        base.addAll({'uuid': t('uuid'), 'flow': _flow});
      case 'trojan':
        base['password'] = t('password');
      case 'shadowsocks':
        base.addAll({'method': _method, 'password': t('password')});
      case 'socks':
      case 'http':
        base.addAll({'user': t('user'), 'password': t('password')});
      case 'wireguard':
        base.addAll({
          'secretKey': t('secretKey'),
          'publicKey': t('publicKey'),
          'preSharedKey': t('preSharedKey'),
          'address': t('address'),
          'reserved': t('reserved'),
          'mtu': int.tryParse(t('mtu')) ?? 1420,
        });
    }
    if (info.hasTransport) {
      base.addAll({
        'network': _network,
        'headerType': _headerType,
        'path': t('path'),
        'reqHost': t('reqHost'),
        'serviceName': t('serviceName'),
        'mode': _mode,
        'seed': t('seed'),
        'tls': _security,
        'sni': t('sni'),
        'alpn': t('alpn'),
        'fp': _fp,
        'allowInsecure': _insecure,
        'publicKey': _security == 'reality' ? t('publicKey') : '',
        'shortId': t('shortId'),
        'spiderX': t('spiderX'),
      });
    }
    return base;
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final port = int.parse(t('port'));
    final cfg = VpnConfig(
      id: _orig?.id ?? const Uuid().v4(),
      name: t('name').isEmpty ? '${t('host')}:$port' : t('name'),
      host: t('host'),
      port: port,
      protocol: _protocol,
      settings: _buildSettings(),
      group: _orig?.group ?? kLocalGroup,
      createdAt: _orig?.createdAt ?? DateTime.now(),
    );
    ref.read(configListProvider.notifier).upsert(cfg);
    if (_orig == null) ref.read(selectedIdProvider.notifier).select(cfg.id);
    nkToast(context, _orig == null ? 'Profil eklendi' : 'Profil kaydedildi');
    context.pop();
  }

  String? _required(String? v) => (v == null || v.trim().isEmpty) ? 'Gerekli' : null;

  @override
  Widget build(BuildContext context) {
    final info = ProtocolInfo.of(_protocol);
    return Scaffold(
      appBar: AppBar(
        title: Text(_orig == null ? 'Yeni ${info.label}' : 'Profili düzenle'),
        actions: [
          TextButton(onPressed: _save, child: const Text('Kaydet')),
          const SizedBox(width: NkSpace.sm),
        ],
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(NkSpace.lg, 0, NkSpace.lg, 120),
          children: [
            if (!info.ready)
              Container(
                margin: const EdgeInsets.only(top: NkSpace.sm),
                padding: const EdgeInsets.all(NkSpace.md),
                decoration: BoxDecoration(
                  color: NkColors.warning.withValues(alpha: .1),
                  borderRadius: BorderRadius.circular(NkRadius.md),
                  border: Border.all(color: NkColors.warning.withValues(alpha: .35)),
                ),
                child: Text(
                  '${info.label} için motor henüz yok. Profil saklanır; motor eklendiğinde doğrudan kullanılabilir.',
                  style: NkText.caption.copyWith(color: NkColors.warning),
                ),
              ),
            const NkFormLabel('Genel'),
            NkField(label: 'Profil adı', controller: c('name'), hint: 'ör. TR · İstanbul'),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                flex: 3,
                child: NkField(
                  label: 'Sunucu adresi',
                  controller: c('host'),
                  keyboard: TextInputType.url,
                  validator: _required,
                ),
              ),
              const SizedBox(width: NkSpace.md),
              Expanded(
                flex: 2,
                child: NkField(
                  label: 'Port',
                  controller: c('port'),
                  keyboard: TextInputType.number,
                  validator: (v) {
                    final p = int.tryParse(v ?? '');
                    return (p == null || p < 1 || p > 65535) ? '1–65535' : null;
                  },
                ),
              ),
            ]),
            ..._credentials(),
            if (info.hasTransport) ..._transport(),
            if (info.hasTransport) ..._securityFields(),
            const SizedBox(height: NkSpace.xl),
            NkPillButton(label: 'KAYDET', icon: Icons.check_rounded, onPressed: _save),
          ],
        ),
      ),
    );
  }

  List<Widget> _credentials() {
    switch (_protocol) {
      case 'vmess':
        return [
          const NkFormLabel('Kimlik'),
          NkField(label: 'UUID', controller: c('uuid'), mono: true, validator: _required, suffix: _genUuid()),
          Row(children: [
            Expanded(child: NkField(label: 'AlterId', controller: c('aid'), keyboard: TextInputType.number)),
            const SizedBox(width: NkSpace.md),
            Expanded(child: NkSelect(label: 'Şifreleme', value: _cipher, options: kVmessCiphers, onChanged: (v) => setState(() => _cipher = v))),
          ]),
        ];
      case 'vless':
        return [
          const NkFormLabel('Kimlik'),
          NkField(label: 'UUID', controller: c('uuid'), mono: true, validator: _required, suffix: _genUuid()),
          NkSelect(
            label: 'Flow',
            value: _flow,
            options: const ['', 'xtls-rprx-vision', 'xtls-rprx-vision-udp443'],
            labels: const {'': 'Yok'},
            onChanged: (v) => setState(() => _flow = v),
          ),
        ];
      case 'trojan':
        return [
          const NkFormLabel('Kimlik'),
          NkField(label: 'Parola', controller: c('password'), validator: _required),
        ];
      case 'shadowsocks':
        return [
          const NkFormLabel('Kimlik'),
          NkSelect(label: 'Yöntem', value: _method, options: kSsMethods, onChanged: (v) => setState(() => _method = v)),
          NkField(label: 'Parola', controller: c('password'), validator: _required),
        ];
      case 'socks':
      case 'http':
        return [
          const NkFormLabel('Kimlik doğrulama (isteğe bağlı)'),
          NkField(label: 'Kullanıcı adı', controller: c('user')),
          NkField(label: 'Parola', controller: c('password')),
        ];
      case 'wireguard':
        return [
          const NkFormLabel('WireGuard'),
          NkField(label: 'Özel anahtar (PrivateKey)', controller: c('secretKey'), mono: true, validator: _required),
          NkField(label: 'Sunucu açık anahtarı (PublicKey)', controller: c('publicKey'), mono: true, validator: _required),
          NkField(label: 'Ön paylaşımlı anahtar (isteğe bağlı)', controller: c('preSharedKey'), mono: true),
          NkField(label: 'Yerel adres', controller: c('address'), hint: '172.16.0.2/32, fd01::2/128', mono: true),
          Row(children: [
            Expanded(child: NkField(label: 'Reserved', controller: c('reserved'), hint: '0,0,0', mono: true)),
            const SizedBox(width: NkSpace.md),
            Expanded(child: NkField(label: 'MTU', controller: c('mtu'), keyboard: TextInputType.number)),
          ]),
        ];
    }
    return const [];
  }

  Widget _genUuid() => IconButton(
        tooltip: 'Yeni UUID',
        icon: const Icon(Icons.autorenew_rounded, size: 20),
        onPressed: () => setState(() => c('uuid').text = const Uuid().v4()),
      );

  List<Widget> _transport() {
    final pathLike = {'ws', 'httpupgrade', 'h2', 'xhttp'}.contains(_network) ||
        (_network == 'tcp' && _headerType == 'http');
    return [
      const NkFormLabel('Aktarım'),
      NkSelect(
        label: 'Ağ türü',
        value: _network,
        options: kTransports.keys.toList(),
        labels: kTransports,
        onChanged: (v) => setState(() {
          _network = v;
          _mode = '';
          _headerType = 'none';
        }),
      ),
      if (_network == 'tcp')
        NkSelect(
          label: 'Başlık gizleme',
          value: _headerType,
          options: const ['none', 'http'],
          labels: const {'none': 'Yok', 'http': 'HTTP'},
          onChanged: (v) => setState(() => _headerType = v),
        ),
      if (_network == 'kcp') ...[
        NkSelect(
          label: 'Başlık türü',
          value: _headerType,
          options: const ['none', 'srtp', 'utp', 'wechat-video', 'dtls', 'wireguard'],
          onChanged: (v) => setState(() => _headerType = v),
        ),
        NkField(label: 'Seed', controller: c('seed')),
      ],
      if (pathLike) ...[
        NkField(label: 'Yol (path)', controller: c('path'), hint: '/', mono: true),
        NkField(label: 'Host başlığı', controller: c('reqHost'), hint: 'cdn.example.com', keyboard: TextInputType.url),
      ],
      if (_network == 'xhttp')
        NkSelect(
          label: 'XHTTP modu',
          value: _mode,
          options: const ['', 'auto', 'packet-up', 'stream-up', 'stream-one'],
          labels: const {'': 'Varsayılan'},
          onChanged: (v) => setState(() => _mode = v),
        ),
      if (_network == 'grpc') ...[
        NkField(label: 'Servis adı (serviceName)', controller: c('serviceName'), mono: true),
        NkSelect(
          label: 'gRPC modu',
          value: _mode.isEmpty ? 'gun' : _mode,
          options: const ['gun', 'multi'],
          labels: const {'gun': 'Gun (tek akış)', 'multi': 'Multi'},
          onChanged: (v) => setState(() => _mode = v == 'gun' ? '' : v),
        ),
      ],
    ];
  }

  List<Widget> _securityFields() {
    final canReality = _protocol == 'vless';
    if (!canReality && _security == 'reality') _security = 'tls';
    return [
      const NkFormLabel('Güvenlik'),
      NkSegmented<String>(
        value: _security,
        items: {'none': 'Yok', 'tls': 'TLS', if (canReality) 'reality': 'REALITY'},
        onChanged: (v) => setState(() => _security = v),
      ),
      const SizedBox(height: NkSpace.md),
      if (_security != 'none') ...[
        NkField(label: 'SNI (sunucu adı)', controller: c('sni'), hint: 'www.example.com', keyboard: TextInputType.url),
        NkSelect(
          label: 'Parmak izi (uTLS)',
          value: _fp,
          options: kFingerprints,
          labels: const {'': 'Yok'},
          onChanged: (v) => setState(() => _fp = v),
        ),
      ],
      if (_security == 'tls') ...[
        NkField(label: 'ALPN', controller: c('alpn'), hint: 'h2,http/1.1'),
        Card(
          child: NkSwitchTile(
            title: 'Güvensiz sertifikaya izin ver',
            subtitle: 'Yalnızca kendi imzalı sertifikalarda açın',
            value: _insecure,
            onChanged: (v) => setState(() => _insecure = v),
          ),
        ),
      ],
      if (_security == 'reality') ...[
        NkField(label: 'Açık anahtar (pbk)', controller: c('publicKey'), mono: true, validator: _required),
        Row(children: [
          Expanded(child: NkField(label: 'Short ID', controller: c('shortId'), mono: true)),
          const SizedBox(width: NkSpace.md),
          Expanded(child: NkField(label: 'SpiderX', controller: c('spiderX'), hint: '/', mono: true)),
        ]),
      ],
    ];
  }
}
