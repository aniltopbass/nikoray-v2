import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../core/models/protocols.dart';
import '../../core/models/vpn_config.dart';
import '../../core/providers/config_list_provider.dart';
import '../../core/parsers/custom_json.dart';
import '../../core/providers/connection_provider.dart';
import '../../core/providers/group_provider.dart';
import '../../core/providers/subscription_provider.dart';
import '../../core/services/locked_profiles.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../shared/ui/components.dart';

class ProfileEditorScreen extends ConsumerStatefulWidget {
  const ProfileEditorScreen({super.key, this.configId, this.protocol = 'vless', this.group});
  final String? configId;
  final String protocol;

  /// Group of a new profile; the default group when null or unknown.
  final String? group;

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
  String _sshMode = 'direct';
  bool _sslAfter = false;
  String _dnsTransport = 'udp';
  String _congestion = 'bbr';
  String _chainVia = '';
  Set<String> _balanceWith = {};
  String _balanceStrategy = 'leastPing';
  bool _strictResponse = false;
  late String _group;
  String _tlsVersion = '3';
  String _naiveProto = 'https';
  String _ssMethod = '';
  String _mieruTransport = 'TCP';
  String _multiplexing = 'MULTIPLEXING_LOW';

  static const _payloadTemplates = {
    'payload': 'CONNECT [host_port] [protocol][crlf]Host: bug.example.com[crlf]'
        'User-Agent: [ua][crlf]Connection: Keep-Alive[crlf][crlf]',
    'ws': 'GET / HTTP/1.1[crlf]Host: bug.example.com[crlf]Upgrade: websocket[crlf]'
        'Connection: Upgrade[crlf]User-Agent: [ua][crlf][crlf]',
    'ssl-payload': 'GET / HTTP/1.1[crlf]Host: bug.example.com[crlf]Upgrade: websocket[crlf]'
        'Connection: Upgrade[crlf][crlf]',
  };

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
    c('privateKey', v('privateKey'));
    c('payload', v('payload'));
    c('proxyHost', v('proxyHost'));
    c('proxyPort', v('proxyPort', '8080'));
    c('udpgw', o == null ? '127.0.0.1:7300' : v('udpgw'));
    c('userAgent', v('userAgent'));
    c('responseRules', v('responseRules'));
    c('nsDomain', v('nsDomain'));
    c('pubKey', v('pubKey'));
    c('dnsResolver', v('dnsResolver', '8.8.8.8:53'));
    c('authStr', v('authStr'));
    final hy1 = _protocol == 'udp-custom' || _protocol == 'hysteria';
    c('upMbps', v('upMbps', hy1 ? '50' : ''));
    c('downMbps', v('downMbps', hy1 ? '100' : ''));
    c('obfs', v('obfs'));
    c('obfsPassword', v('obfsPassword'));
    c('ports', v('ports'));
    c('tlsPassword', v('tlsPassword'));
    c('ssPassword', v('ssPassword'));
    c('json', v('json'));

    _network = o?.network ?? (const {'vless', 'trojan-go'}.contains(info.id) ? 'tcp' : 'ws');
    if (!kTransports.containsKey(_network)) _network = 'tcp';
    _security = o?.security ?? (info.id == 'trojan' || info.id == 'vless' ? 'tls' : 'none');
    _headerType = v('headerType', 'none');
    _mode = v('mode');
    _fp = v('fp', o == null ? 'chrome' : '');
    _cipher = v('cipher', kVmessCiphers.contains(v('security')) ? v('security') : 'auto');
    _flow = v('flow');
    _method = v('method', 'aes-256-gcm');
    final insecureDefault = _protocol == 'ssh' || _protocol == 'udp-custom';
    _insecure = s.containsKey('allowInsecure')
        ? (s['allowInsecure'] == true || s['allowInsecure'] == 'true')
        : insecureDefault;
    _sshMode = v('sshMode', 'direct');
    _sslAfter = s['sslAfterPayload'] == true;
    _dnsTransport = v('dnsTransport', 'udp');
    _congestion = v('congestion', 'bbr');
    _chainVia = v('chainVia');
    _balanceWith = o == null ? {} : balanceMembers(o, ref.read(configListProvider)).map((x) => x.id).toSet();
    _balanceStrategy = kBalanceStrategies.containsKey(v('balanceStrategy')) ? v('balanceStrategy') : 'leastPing';
    _strictResponse = s['strictResponse'] == true;
    _tlsVersion = v('tlsVersion', '3');
    _naiveProto = v('naiveProto', 'https');
    _ssMethod = v('ssMethod');
    _mieruTransport = v('mieruTransport', 'TCP');
    _multiplexing = v('multiplexing', 'MULTIPLEXING_LOW');
    final wanted = o?.group ?? widget.group ?? kLocalGroup;
    final known = o != null || ref.read(groupProvider).any((g) => g.id == wanted);
    _group = known ? wanted : kLocalGroup;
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
      case 'ssh':
        final usesPayload = {'payload', 'ws', 'ssl-payload'}.contains(_sshMode);
        base.addAll({
          'user': t('user'),
          'password': t('password'),
          'privateKey': _c['privateKey']!.text.trim(),
          'sshMode': _sshMode,
          'payload': usesPayload ? _c['payload']!.text : '',
          'proxyHost': _sshMode == 'payload' ? t('proxyHost') : '',
          'proxyPort': int.tryParse(t('proxyPort')) ?? 8080,
          'ssl': _sshMode == 'ssl' || _sshMode == 'ssl-payload',
          'sni': t('sni'),
          'allowInsecure': _insecure,
          'sslAfterPayload': _sshMode == 'ssl-payload' && _sslAfter,
          'udpgw': t('udpgw'),
          'userAgent': t('userAgent'),
          'responseRules': usesPayload ? _c['responseRules']!.text.trim() : '',
          'strictResponse': usesPayload && _strictResponse,
        });
      case 'slowdns':
        base.addAll({
          'user': t('user'),
          'password': t('password'),
          'nsDomain': t('nsDomain'),
          'pubKey': t('pubKey'),
          'dnsTransport': _dnsTransport,
          'dnsResolver': t('dnsResolver'),
          'udpgw': t('udpgw'),
        });
      case 'udp-custom':
      case 'hysteria':
        base.addAll({
          'authStr': t('authStr'),
          'upMbps': int.tryParse(t('upMbps')) ?? 50,
          'downMbps': int.tryParse(t('downMbps')) ?? 100,
          'obfs': t('obfs'),
          'sni': t('sni'),
          'allowInsecure': _insecure,
        });
      case 'hysteria2':
        base.addAll({
          'password': t('password'),
          'sni': t('sni'),
          'allowInsecure': _insecure,
          'obfs': t('obfsPassword').isEmpty ? '' : 'salamander',
          'obfsPassword': t('obfsPassword'),
          'ports': t('ports'),
          'upMbps': int.tryParse(t('upMbps')) ?? 0,
          'downMbps': int.tryParse(t('downMbps')) ?? 0,
        });
      case 'tuic':
        base.addAll({
          'uuid': t('uuid'),
          'password': t('password'),
          'sni': t('sni'),
          'alpn': t('alpn'),
          'congestion': _congestion,
          'allowInsecure': _insecure,
        });
      case 'anytls':
        base.addAll({
          'password': t('password'),
          'sni': t('sni'),
          'alpn': t('alpn'),
          'fp': _fp,
          'allowInsecure': _insecure,
        });
      case 'shadowtls':
        base.addAll({
          'method': _method,
          'password': t('password'),
          'sni': t('sni'),
          'tlsPassword': t('tlsPassword'),
          'tlsVersion': _tlsVersion,
        });
      case 'naive':
        base.addAll({'user': t('user'), 'password': t('password'), 'naiveProto': _naiveProto});
      case 'trojan-go':
        base.addAll({
          'password': t('password'),
          'sni': t('sni'),
          'fp': _fp,
          'allowInsecure': _insecure,
          'network': _network,
          'path': t('path'),
          'reqHost': t('reqHost'),
          'ssMethod': _ssMethod,
          'ssPassword': _ssMethod.isEmpty ? '' : t('ssPassword'),
        });
      case 'mieru':
        base.addAll({
          'user': t('user'),
          'password': t('password'),
          'ports': t('ports'),
          'mieruTransport': _mieruTransport,
          'multiplexing': _multiplexing,
        });
      case 'custom':
        base['json'] = t('json');
    }
    if (info.engine == 'xray' || _protocol == 'ssh') base['chainVia'] = _chainVia;
    if (info.engine == 'xray') {
      base['balanceWith'] = _balanceWith.toList();
      base['balanceStrategy'] = _balanceStrategy;
    } else {
      base.remove('balanceWith');
      base.remove('balanceStrategy');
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
    final custom = _protocol == 'custom';
    final (host, port) = custom ? CustomJson.endpoint(t('json')) : (t('host'), int.parse(t('port')));
    final fallback = host.isEmpty ? ProtocolInfo.of(_protocol).label : '$host:$port';
    final cfg = VpnConfig(
      id: _orig?.id ?? const Uuid().v4(),
      name: t('name').isEmpty ? fallback : t('name'),
      host: host,
      port: port,
      protocol: _protocol,
      settings: _buildSettings(),
      group: _group,
      isFavorite: _orig?.isFavorite ?? false,
      createdAt: _orig?.createdAt ?? DateTime.now(),
    );
    ref.read(configListProvider.notifier).upsert(cfg);
    if (_orig == null) ref.read(selectedIdProvider.notifier).select(cfg.id);
    nkToast(context, _orig == null ? 'Profil eklendi' : 'Profil kaydedildi');
    context.pop();
  }

  Future<void> _delete(VpnConfig o) async {
    final ok = await nkConfirm(context,
        title: 'Profil silinsin mi?', message: o.name, confirm: 'Sil', destructive: true);
    if (!ok || !mounted) return;
    ref.read(configListProvider.notifier).removeMany({o.id});
    context.pop();
  }

  String? _required(String? v) => (v == null || v.trim().isEmpty) ? 'Gerekli' : null;

  @override
  Widget build(BuildContext context) {
    final info = ProtocolInfo.of(_protocol);
    if (_orig != null && LockedProfiles.isLocked(_orig!)) {
      return NkScaffold(
        appBar: AppBar(title: const Text('Kilitli profil')),
        body: const NkEmptyState(
          icon: Icons.lock_rounded,
          title: 'Bu profil kilitli',
          message: 'Sağlayıcı bu profilin görüntülenmesine ve düzenlenmesine izin vermiyor.',
        ),
      );
    }
    return NkScaffold(
      appBar: AppBar(
        title: Text(_orig == null ? 'Yeni profil' : 'Profili düzenle'),
        actions: [
          Center(child: NkBadge(info.label, color: NkColors.accent)),
          if (_orig case final o?)
            IconButton(
              tooltip: 'Sil',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () => _delete(o),
            ),
          IconButton(tooltip: 'Kaydet', icon: const Icon(Icons.check_rounded), onPressed: _save),
          const SizedBox(width: NkSpace.xs),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(NkSpace.lg, NkSpace.sm, NkSpace.lg, NkSpace.md),
          child: NkPillButton(label: _orig == null ? 'Profili ekle' : 'Değişiklikleri kaydet', onPressed: _save),
        ),
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(NkSpace.lg, NkSpace.sm, NkSpace.lg, NkSpace.lg),
          children: [
            if (!info.ready)
              Container(
                margin: const EdgeInsets.only(bottom: NkSpace.md),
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
            _section('Genel', [
              NkField(label: 'Profil adı', controller: c('name'), hint: 'ör. TR · İstanbul'),
              _groupField(),
            ]),
            _section('Bağlantı', [
              if (_protocol != 'custom') Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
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
            ]),
            if (info.hasTransport) _section('Aktarım ve güvenlik', [..._transport(), ..._securityFields()]),
            _section('Ek ayarlar', [
              if (info.engine == 'xray' || _protocol == 'ssh') ..._chainField(),
              if (info.engine == 'xray') ..._balanceField(),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _section(String title, List<Widget> children) => children.isEmpty
      ? const SizedBox.shrink()
      : NkGlass(
          margin: const EdgeInsets.only(bottom: NkSpace.md),
          padding: const EdgeInsets.fromLTRB(NkSpace.md, NkSpace.md, NkSpace.md, NkSpace.xs),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(Fmt.upper(title), style: NkText.overline.copyWith(color: NkColors.accent)),
            const SizedBox(height: NkSpace.sm),
            ...children,
          ]),
        );

  /// Subscription profiles stay with their subscription, which rewrites them on update.
  Widget _groupField() {
    final sub = ref.read(subscriptionProvider).where((s) => s.id == _group).firstOrNull;
    if (sub != null) return NkValueTile(title: 'Grup', value: sub.name, subtitle: 'Abonelikten gelir');
    final names = {kLocalGroup: 'Varsayılan', for (final g in ref.read(groupProvider)) g.id: g.name};
    return NkSelect(
      label: 'Grup',
      value: _group,
      options: names.keys.toList(),
      labels: names,
      onChanged: (v) => setState(() => _group = v),
    );
  }

  Widget _insecureTile() => NkSwitchTile(
        title: 'Güvensiz sertifikaya izin ver',
        subtitle: 'Yalnızca kendi imzalı sertifikalarda açın',
        value: _insecure,
        onChanged: (v) => setState(() => _insecure = v),
      );

  Widget _fingerprintField() => NkSelect(
        label: 'Parmak izi (uTLS)',
        value: _fp,
        options: kFingerprints,
        labels: const {'': 'Yok'},
        onChanged: (v) => setState(() => _fp = v),
      );

  List<Widget> _credentials() {
    switch (_protocol) {
      case 'vmess':
        return [
          NkField(label: 'UUID', controller: c('uuid'), mono: true, validator: _required, suffix: _genUuid()),
          Row(children: [
            Expanded(child: NkField(label: 'AlterId', controller: c('aid'), keyboard: TextInputType.number)),
            const SizedBox(width: NkSpace.md),
            Expanded(child: NkSelect(label: 'Şifreleme', value: _cipher, options: kVmessCiphers, onChanged: (v) => setState(() => _cipher = v))),
          ]),
        ];
      case 'vless':
        return [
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
          NkField(label: 'Parola', controller: c('password'), validator: _required),
        ];
      case 'shadowsocks':
        return [
          NkSelect(label: 'Yöntem', value: _method, options: kSsMethods, onChanged: (v) => setState(() => _method = v)),
          NkField(label: 'Parola', controller: c('password'), validator: _required),
        ];
      case 'socks':
      case 'http':
        return [
          NkField(label: 'Kullanıcı adı (isteğe bağlı)', controller: c('user')),
          NkField(label: 'Parola (isteğe bağlı)', controller: c('password')),
        ];
      case 'wireguard':
        return [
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
      case 'ssh':
        final usesPayload = {'payload', 'ws', 'ssl-payload'}.contains(_sshMode);
        final usesSsl = _sshMode == 'ssl' || _sshMode == 'ssl-payload';
        return [
          const NkFormLabel('Bağlantı türü'),
          NkSelect(
            label: 'SSH modu',
            value: _sshMode,
            options: const ['direct', 'payload', 'ws', 'ssl', 'ssl-payload'],
            labels: const {
              'direct': 'Doğrudan SSH',
              'payload': 'SSH + Payload (HTTP proxy)',
              'ws': 'SSH + WebSocket',
              'ssl': 'SSH + SSL/TLS (SNI)',
              'ssl-payload': 'SSH + SSL + Payload',
            },
            onChanged: (m) => setState(() {
              _sshMode = m;
              final tpl = _payloadTemplates[m];
              if (tpl != null && c('payload').text.trim().isEmpty) c('payload').text = tpl;
            }),
          ),
          const NkFormLabel('Hesap'),
          NkField(label: 'Kullanıcı adı', controller: c('user'), validator: _required),
          NkField(label: 'Parola', controller: c('password')),
          if (usesPayload) ...[
            const NkFormLabel('Payload'),
            NkField(
              label: 'Payload',
              controller: c('payload'),
              mono: true,
              maxLines: 6,
              helper: '[host_port] [host] [port] [protocol] [crlf] [ua] [split] [delay_split] [rotate=a;b] [random=a;b]',
              suffix: IconButton(
                tooltip: 'Şablon',
                icon: const Icon(Icons.auto_fix_high_rounded, size: 20),
                onPressed: () => setState(() => c('payload').text = _payloadTemplates[_sshMode] ?? ''),
              ),
            ),
          ],
          if (_sshMode == 'payload')
            Row(children: [
              Expanded(flex: 3, child: NkField(label: 'Proxy adresi (isteğe bağlı)', controller: c('proxyHost'), keyboard: TextInputType.url)),
              const SizedBox(width: NkSpace.md),
              Expanded(flex: 2, child: NkField(label: 'Proxy portu', controller: c('proxyPort'), keyboard: TextInputType.number)),
            ]),
          if (usesSsl) ...[
            const NkFormLabel('SSL / TLS'),
            NkField(label: 'SNI', controller: c('sni'), hint: 'bug.example.com', keyboard: TextInputType.url),
            NkSwitchTile(
              title: 'Sertifikayı doğrulama',
              subtitle: 'Çoğu SSH-SSL sunucusu kendinden imzalıdır; açık bırakın',
              value: _insecure,
              onChanged: (v) => setState(() => _insecure = v),
            ),
            if (_sshMode == 'ssl-payload')
              NkSwitchTile(
                title: 'Payload’ı TLS’ten önce gönder',
                subtitle: 'Proxy üzerinden CONNECT sonrası TLS',
                value: _sslAfter,
                onChanged: (v) => setState(() => _sslAfter = v),
              ),
            const SizedBox(height: NkSpace.md),
          ],
          if (usesPayload) ...[
            const NkFormLabel('Yanıt değiştirici'),
            NkField(
              label: 'Kurallar (isteğe bağlı)',
              controller: c('responseRules'),
              mono: true,
              maxLines: 3,
              hint: 'HTTP/1.1 400 Bad Request => HTTP/1.1 200 OK',
              helper: 'Her satıra bir kural: aranan => yeni. Sunucu yanıtı denetlenmeden önce değiştirilir.',
            ),
            NkSwitchTile(
              title: 'Yanıtı denetle',
              subtitle: 'Yanıt 101 veya 2xx değilse bağlantıyı kurma',
              value: _strictResponse,
              onChanged: (v) => setState(() => _strictResponse = v),
            ),
            const SizedBox(height: NkSpace.md),
          ],
          const NkFormLabel('Gelişmiş'),
          NkField(label: 'UDPGW adresi', controller: c('udpgw'), mono: true, helper: 'Boş bırakılırsa UDP (oyun, arama) kapalı olur'),
          NkField(label: 'User-Agent (isteğe bağlı)', controller: c('userAgent')),
          NkField(label: 'Özel anahtar (isteğe bağlı)', controller: c('privateKey'), mono: true, maxLines: 4),
        ];
      case 'slowdns':
        return [
          const NkFormLabel('DNS tüneli'),
          NkField(label: 'NS alan adı', controller: c('nsDomain'), hint: 't.example.com', validator: _required, keyboard: TextInputType.url),
          NkField(label: 'Public key', controller: c('pubKey'), mono: true, validator: _required),
          NkSelect(
            label: 'DNS taşıyıcı',
            value: _dnsTransport,
            options: const ['udp', 'doh', 'dot'],
            labels: const {'udp': 'UDP (klasik SlowDNS)', 'doh': 'DNS over HTTPS', 'dot': 'DNS over TLS'},
            onChanged: (v) => setState(() {
              _dnsTransport = v;
              c('dnsResolver').text = switch (v) {
                'doh' => 'https://dns.google/dns-query',
                'dot' => 'dns.google:853',
                _ => '8.8.8.8:53',
              };
            }),
          ),
          NkField(label: 'DNS çözücü', controller: c('dnsResolver'), mono: true, validator: _required),
          const NkFormLabel('SSH hesabı'),
          NkField(label: 'Kullanıcı adı', controller: c('user'), validator: _required),
          NkField(label: 'Parola', controller: c('password')),
          NkField(label: 'UDPGW adresi', controller: c('udpgw'), mono: true),
        ];
      case 'udp-custom':
      case 'hysteria':
        return [
          if (_protocol == 'hysteria')
            NkField(label: 'Parola (auth, isteğe bağlı)', controller: c('authStr'))
          else
            NkField(label: 'Kullanıcı:parola (auth)', controller: c('authStr'), hint: 'kullanici:parola', validator: _required),
          Row(children: [
            Expanded(child: NkField(label: 'Yükleme Mbps', controller: c('upMbps'), keyboard: TextInputType.number)),
            const SizedBox(width: NkSpace.md),
            Expanded(child: NkField(label: 'İndirme Mbps', controller: c('downMbps'), keyboard: TextInputType.number)),
          ]),
          NkField(label: 'Obfs (isteğe bağlı)', controller: c('obfs')),
          NkField(label: 'SNI (isteğe bağlı)', controller: c('sni'), keyboard: TextInputType.url),
          NkSwitchTile(
            title: 'Sertifikayı doğrulama',
            value: _insecure,
            onChanged: (v) => setState(() => _insecure = v),
          ),
        ];
      case 'hysteria2':
        return [
          NkField(label: 'Parola', controller: c('password'), validator: _required),
          NkField(label: 'SNI', controller: c('sni'), keyboard: TextInputType.url),
          NkField(label: 'Salamander obfs parolası (isteğe bağlı)', controller: c('obfsPassword')),
          NkField(label: 'Port atlama (isteğe bağlı)', controller: c('ports'), hint: '20000-30000', mono: true),
          Row(children: [
            Expanded(child: NkField(label: 'Yükleme Mbps', controller: c('upMbps'), keyboard: TextInputType.number)),
            const SizedBox(width: NkSpace.md),
            Expanded(child: NkField(label: 'İndirme Mbps', controller: c('downMbps'), keyboard: TextInputType.number)),
          ]),
          _insecureTile(),
        ];
      case 'tuic':
        return [
          NkField(label: 'UUID', controller: c('uuid'), mono: true, validator: _required, suffix: _genUuid()),
          NkField(label: 'Parola', controller: c('password'), validator: _required),
          NkField(label: 'SNI', controller: c('sni'), keyboard: TextInputType.url),
          NkField(label: 'ALPN', controller: c('alpn'), hint: 'h3'),
          NkSelect(
            label: 'Tıkanıklık denetimi',
            value: _congestion,
            options: const ['bbr', 'cubic', 'new_reno'],
            onChanged: (v) => setState(() => _congestion = v),
          ),
          _insecureTile(),
        ];
      case 'anytls':
        return [
          NkField(label: 'Parola', controller: c('password'), validator: _required),
          NkField(label: 'SNI', controller: c('sni'), keyboard: TextInputType.url),
          NkField(label: 'ALPN (isteğe bağlı)', controller: c('alpn'), hint: 'h2,http/1.1'),
          _fingerprintField(),
          _insecureTile(),
        ];
      case 'shadowtls':
        return [
          NkSelect(label: 'Shadowsocks yöntemi', value: _method, options: kSsMethods, onChanged: (v) => setState(() => _method = v)),
          NkField(label: 'Shadowsocks parolası', controller: c('password'), validator: _required),
          const NkFormLabel('ShadowTLS'),
          NkSelect(
            label: 'Sürüm',
            value: _tlsVersion,
            options: const ['1', '2', '3'],
            onChanged: (v) => setState(() => _tlsVersion = v),
          ),
          NkField(
            label: 'El sıkışma sunucusu (SNI)',
            controller: c('sni'),
            hint: 'www.example.com',
            keyboard: TextInputType.url,
            validator: _required,
          ),
          if (_tlsVersion != '1')
            NkField(label: 'ShadowTLS parolası', controller: c('tlsPassword'), validator: _required),
        ];
      case 'naive':
        return [
          NkField(label: 'Kullanıcı adı', controller: c('user')),
          NkField(label: 'Parola', controller: c('password')),
          NkSelect(
            label: 'Taşıma',
            value: _naiveProto,
            options: const ['https', 'quic'],
            labels: const {'https': 'HTTPS (HTTP/2)', 'quic': 'QUIC (HTTP/3)'},
            onChanged: (v) => setState(() => _naiveProto = v),
          ),
          Text(
            'Sunucu adresi, geçerli sertifikası olan bir alan adı olmalı. '
            'NaiveProxy UDP taşımaz; oyun ve sesli arama çalışmayabilir.',
            style: NkText.caption.copyWith(color: NkColors.text3),
          ),
          const SizedBox(height: NkSpace.sm),
        ];
      case 'trojan-go':
        return [
          NkField(label: 'Parola', controller: c('password'), validator: _required),
          NkField(label: 'SNI', controller: c('sni'), keyboard: TextInputType.url),
          _fingerprintField(),
          _insecureTile(),
          const NkFormLabel('Aktarım'),
          NkSelect(
            label: 'Ağ türü',
            value: _network,
            options: const ['tcp', 'ws'],
            labels: const {'tcp': 'Doğrudan (TLS)', 'ws': 'WebSocket'},
            onChanged: (v) => setState(() => _network = v),
          ),
          if (_network == 'ws') ...[
            NkField(label: 'Yol (path)', controller: c('path'), hint: '/', mono: true),
            NkField(label: 'Host başlığı', controller: c('reqHost'), hint: 'cdn.example.com', keyboard: TextInputType.url),
          ],
          NkSelect(
            label: 'Shadowsocks katmanı',
            value: _ssMethod,
            options: kTrojanGoSsMethods,
            onChanged: (v) => setState(() => _ssMethod = v),
          ),
          if (_ssMethod.isNotEmpty)
            NkField(label: 'Shadowsocks parolası', controller: c('ssPassword'), validator: _required),
        ];
      case 'mieru':
        return [
          NkField(label: 'Kullanıcı adı', controller: c('user'), validator: _required),
          NkField(label: 'Parola', controller: c('password'), validator: _required),
          NkField(
            label: 'Port aralığı (isteğe bağlı)',
            controller: c('ports'),
            hint: '2090-2099',
            mono: true,
            validator: (v) => (v ?? '').trim().isEmpty || RegExp(r'^\d{1,5}-\d{1,5}$').hasMatch(v!.trim())
                ? null
                : 'ör. 2090-2099',
          ),
          NkSelect(
            label: 'Taşıma',
            value: _mieruTransport,
            options: const ['TCP', 'UDP'],
            onChanged: (v) => setState(() => _mieruTransport = v),
          ),
          NkSelect(
            label: 'Çoğullama',
            value: _multiplexing,
            options: const ['MULTIPLEXING_OFF', 'MULTIPLEXING_LOW', 'MULTIPLEXING_MIDDLE', 'MULTIPLEXING_HIGH'],
            labels: const {
              'MULTIPLEXING_OFF': 'Kapalı',
              'MULTIPLEXING_LOW': 'Düşük',
              'MULTIPLEXING_MIDDLE': 'Orta',
              'MULTIPLEXING_HIGH': 'Yüksek',
            },
            onChanged: (v) => setState(() => _multiplexing = v),
          ),
        ];
      case 'custom':
        return [
          NkField(
            label: 'Yapılandırma',
            controller: c('json'),
            mono: true,
            maxLines: 14,
            hint: '{ "outbounds": [ … ] }',
            helper: 'Xray veya sing-box yapılandırması ya da tek bir çıkış. Giriş (inbound) bölümünü uygulama kendisi ekler.',
            validator: (v) => CustomJson.validate(v ?? ''),
          ),
        ];
    }
    return const [];
  }

  List<Widget> _chainField() {
    final others = ref
        .read(configListProvider)
        .where((x) => x.id != _orig?.id && x.info.engine == 'xray' && x.info.ready)
        .toList();
    if (others.isEmpty) return const [];
    return [
      NkSelect(
        label: _protocol == 'ssh' ? 'SSH’yi bu profil üzerinden bağla' : 'Önce bu profilden geç',
        value: others.any((x) => x.id == _chainVia) ? _chainVia : '',
        options: ['', ...others.map((x) => x.id)],
        labels: {'': 'Yok', for (final x in others) x.id: x.name},
        onChanged: (v) => setState(() => _chainVia = v),
      ),
    ];
  }

  /// HTTP Custom "load balance": spread traffic over this and the chosen profiles.
  List<Widget> _balanceField() {
    final others = ref
        .read(configListProvider)
        .where((x) => x.id != _orig?.id && canBalance(x))
        .toList();
    if (others.isEmpty) return const [];
    return [
      const NkFormLabel('Yük dengeleme'),
      Text(
        _chainVia.isNotEmpty
            ? 'Zincir seçiliyken yük dengeleme kullanılmaz.'
            : 'Seçtiğin profiller bu profille birlikte tek bağlantıda kullanılır; '
                'trafik aralarında paylaştırılır, biri düşerse diğerlerine geçer.',
        style: NkText.caption.copyWith(color: NkColors.text3),
      ),
      const SizedBox(height: NkSpace.sm),
      Wrap(
        spacing: NkSpace.sm,
        runSpacing: NkSpace.sm,
        children: [
          for (final x in others)
            FilterChip(
              label: Text(x.name, overflow: TextOverflow.ellipsis),
              selected: _balanceWith.contains(x.id),
              onSelected: _chainVia.isNotEmpty
                  ? null
                  : (on) => setState(() => on ? _balanceWith.add(x.id) : _balanceWith.remove(x.id)),
            ),
        ],
      ),
      if (_balanceWith.isNotEmpty && _chainVia.isEmpty) ...[
        const SizedBox(height: NkSpace.md),
        NkSelect(
          label: 'Dağıtma yöntemi',
          value: _balanceStrategy,
          options: kBalanceStrategies.keys.toList(),
          labels: kBalanceStrategies,
          onChanged: (v) => setState(() => _balanceStrategy = v),
        ),
      ],
    ];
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
        _fingerprintField(),
      ],
      if (_security == 'tls') ...[
        NkField(label: 'ALPN', controller: c('alpn'), hint: 'h2,http/1.1'),
        NkSwitchTile(
          title: 'Güvensiz sertifikaya izin ver',
          subtitle: 'Yalnızca kendi imzalı sertifikalarda açın',
          value: _insecure,
          onChanged: (v) => setState(() => _insecure = v),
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
