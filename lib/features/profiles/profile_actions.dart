import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/models/protocols.dart';
import '../../core/models/vpn_config.dart';
import '../../core/parsers/config_formats.dart';
import '../../core/parsers/share_link.dart';
import '../../core/providers/config_list_provider.dart';
import '../../core/providers/subscription_provider.dart';
import '../../core/services/backup.dart';
import '../../core/services/locked_profiles.dart';
import '../../core/services/vpn_channel.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../shared/ui/components.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Import
// ─────────────────────────────────────────────────────────────────────────────

/// Imports links from free text. A single http(s) URL is offered as a
/// subscription instead.
Future<void> importFromText(BuildContext context, WidgetRef ref, String? text) async {
  final t = (text ?? '').trim();
  if (t.isEmpty) {
    nkToast(context, 'Pano boş', error: true);
    return;
  }
  if (LockedProfiles.isLockedFile(t)) {
    try {
      final list = await LockedProfiles.open(t);
      final added = ref.read(configListProvider.notifier).addAll(list);
      if (context.mounted) nkToast(context, '$added kilitli profil eklendi');
    } on FormatException catch (e) {
      if (context.mounted) nkToast(context, e.message, error: true);
    }
    return;
  }
  final isUrl = RegExp(r'^https?://\S+$').hasMatch(t);
  if (isUrl) {
    final ok = await nkConfirm(context,
        title: 'Abonelik olarak eklensin mi?',
        message: 'Panodaki bağlantı bir abonelik adresine benziyor:\n\n$t',
        confirm: 'Ekle');
    if (ok && context.mounted) await addSubscriptionFlow(context, ref, url: t);
    return;
  }
  final res = ShareLink.parseMany(t);
  if (res.configs.isEmpty) {
    nkToast(context, 'Geçerli profil bağlantısı bulunamadı', error: true);
    return;
  }
  final added = ref.read(configListProvider.notifier).addAll(res.configs);
  if (ref.read(selectedIdProvider) == null && res.configs.isNotEmpty) {
    ref.read(selectedIdProvider.notifier).select(res.configs.first.id);
  }
  if (!context.mounted) return;
  final dup = res.configs.length - added;
  nkToast(context, [
    '$added profil eklendi',
    if (dup > 0) '$dup zaten vardı',
    if (res.skipped > 0) '${res.skipped} okunamadı',
  ].join(' · '));
}

Future<void> addSubscriptionFlow(BuildContext context, WidgetRef ref, {String? url}) async {
  final nameCtrl = TextEditingController();
  final urlCtrl = TextEditingController(text: url);
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Abonelik ekle'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        NkField(label: 'Ad (isteğe bağlı)', controller: nameCtrl, hint: 'Panel başlığı kullanılır'),
        NkField(label: 'Abonelik adresi', controller: urlCtrl, hint: 'https://…/sub/…', keyboard: TextInputType.url),
      ]),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            style: TextButton.styleFrom(foregroundColor: NkColors.text2),
            child: const Text('Vazgeç')),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Ekle ve güncelle')),
      ],
    ),
  );
  final u = urlCtrl.text.trim();
  if (ok != true || !context.mounted) return;
  if (!RegExp(r'^https?://').hasMatch(u)) {
    nkToast(context, 'Adres http:// veya https:// ile başlamalı', error: true);
    return;
  }
  nkToast(context, 'Abonelik indiriliyor…');
  final r = await ref.read(subscriptionProvider.notifier).add(nameCtrl.text.trim(), u);
  if (!context.mounted) return;
  if (r.error != null) {
    nkToast(context, 'Abonelik eklendi ama güncellenemedi: ${r.error}', error: true);
  } else {
    nkToast(context, '${r.count} sunucu alındı');
  }
}

Future<void> showAddSheet(BuildContext context, WidgetRef ref) {
  return nkSheet(context, builder: (sheetCtx) {
    Widget item(IconData icon, String title, String sub, Future<void> Function() action) => NkTile(
          icon: icon,
          iconColor: NkColors.accent,
          title: title,
          subtitle: sub,
          onTap: () async {
            Navigator.pop(sheetCtx);
            await action();
          },
        );
    return SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(NkSpace.xl, 0, NkSpace.xl, NkSpace.sm),
          child: Text('Profil ekle', style: NkText.title),
        ),
        item(Icons.content_paste_rounded, 'Panodan içe aktar', 'vless, vmess, trojan, ss, ssh, hysteria2, tuic, wireguard…',
            () async {
          final data = await Clipboard.getData(Clipboard.kTextPlain);
          if (context.mounted) await importFromText(context, ref, data?.text);
        }),
        item(Icons.qr_code_scanner_rounded, 'QR kod tara', 'Kamera veya galeriden', () async {
          final v = await context.push<String>('/scan');
          if (v != null && context.mounted) await importFromText(context, ref, v);
        }),
        item(Icons.cloud_download_outlined, 'Abonelik ekle', '3x-ui, Marzban ve benzeri panellerin abonelik adresi',
            () => addSubscriptionFlow(context, ref)),
        item(Icons.file_open_outlined, 'Dosyadan içe aktar', '.json profil, .txt bağlantı listesi, .nkr kilitli dosya, Clash / sing-box', () async {
          final text = await Backup.pickText();
          if (text != null && context.mounted) await importFromText(context, ref, text);
        }),
        item(Icons.edit_note_rounded, 'Elle oluştur', 'Protokolü seçip bilgileri girin', () => showProtocolPicker(context)),
        const SizedBox(height: NkSpace.md),
      ]),
    );
  });
}

Future<void> showProtocolPicker(BuildContext context) {
  return nkSheet(context, scroll: true, builder: (sheetCtx) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(NkSpace.lg, 0, NkSpace.lg, NkSpace.lg),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(NkSpace.xs, 0, 0, NkSpace.md),
            child: Text('Protokol seç', style: NkText.title),
          ),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: NkSpace.sm,
            crossAxisSpacing: NkSpace.sm,
            childAspectRatio: 2.15,
            children: [
              for (final p in ProtocolInfo.all)
                _ProtocolCard(
                  info: p,
                  onTap: p.ready
                      ? () {
                          Navigator.pop(sheetCtx);
                          context.push('/profile/new?protocol=${p.id}');
                        }
                      : null,
                ),
            ],
          ),
          const SizedBox(height: NkSpace.md),
          Text(
            'Psiphon, Psiphon Inc. tarafından verilen ağ izni; OpenVPN ise ayrı bir C çekirdeği gerektirir. '
            'Bu ikisi dışındaki tüm protokoller bağlanabilir.',
            style: NkText.caption.copyWith(color: NkColors.text3),
          ),
        ]),
      ),
    );
  });
}

class _ProtocolCard extends StatelessWidget {
  const _ProtocolCard({required this.info, this.onTap});
  final ProtocolInfo info;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: info.ready ? 1 : .5,
      child: Material(
        color: NkColors.surface2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(NkRadius.md),
          side: const BorderSide(color: NkColors.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(NkRadius.md),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: NkSpace.md, vertical: NkSpace.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(children: [
                  NkBadge(info.short, color: info.color),
                  const Spacer(),
                  if (!info.ready) const NkBadge('YAKINDA', color: NkColors.text3),
                ]),
                const SizedBox(height: 6),
                Text(info.label, style: NkText.bodyStrong.copyWith(fontSize: 14)),
                Text(info.description,
                    style: NkText.caption.copyWith(fontSize: 11), maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Share
// ─────────────────────────────────────────────────────────────────────────────

Future<void> showShareSheet(BuildContext context, VpnConfig c) {
  final link = LockedProfiles.isLocked(c) ? null : ShareLink.toLink(c);
  return nkSheet(context, scroll: true, builder: (_) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(NkSpace.xl, 0, NkSpace.xl, NkSpace.xl),
        child: Column(children: [
          Text(c.name, style: NkText.title, textAlign: TextAlign.center),
          const SizedBox(height: NkSpace.xs),
          Text('${c.info.label} · ${c.host}:${c.port}', style: NkText.caption),
          const SizedBox(height: NkSpace.xl),
          if (link == null)
            const NkEmptyState(
                icon: Icons.link_off_rounded, title: 'Bu protokol için paylaşım bağlantısı yok')
          else ...[
            Container(
              padding: const EdgeInsets.all(NkSpace.md),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(NkRadius.lg)),
              child: QrImageView(data: link, size: 232, backgroundColor: Colors.white, gapless: true),
            ),
            const SizedBox(height: NkSpace.lg),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(NkSpace.md),
              decoration: BoxDecoration(
                color: NkColors.surface2,
                borderRadius: BorderRadius.circular(NkRadius.md),
                border: Border.all(color: NkColors.border),
              ),
              child: Text(link, style: NkText.mono, maxLines: 3, overflow: TextOverflow.ellipsis),
            ),
            const SizedBox(height: NkSpace.lg),
            Row(children: [
              Expanded(
                child: NkPillButton(
                  label: 'KOPYALA',
                  icon: Icons.copy_rounded,
                  style: NkPillStyle.neutral,
                  height: 48,
                  onPressed: () => nkCopy(context, link, label: 'Bağlantı'),
                ),
              ),
              const SizedBox(width: NkSpace.md),
              Expanded(
                child: NkPillButton(
                  label: 'PAYLAŞ',
                  icon: Icons.ios_share_rounded,
                  height: 48,
                  onPressed: () => Share.share(link, subject: c.name),
                ),
              ),
            ]),
            const SizedBox(height: NkSpace.md),
            NkPillButton(
              label: 'JSON DOSYASI OLARAK PAYLAŞ',
              icon: Icons.data_object_rounded,
              style: NkPillStyle.neutral,
              height: 48,
              onPressed: () => shareProfileFile([c]),
            ),
          ],
        ]),
      ),
    );
  });
}

/// Copies or shares many profiles as newline-separated links.
String linksFor(Iterable<VpnConfig> configs) =>
    configs.where((c) => !LockedProfiles.isLocked(c)).map(ShareLink.toLink).whereType<String>().join('\n');

/// Shares [configs] as a NikoRay profile file (.json). Locked profiles are skipped.
Future<void> shareProfileFile(List<VpnConfig> configs) async {
  final usable = configs.where((c) => !LockedProfiles.isLocked(c)).toList();
  if (usable.isEmpty) return;
  final dir = await getTemporaryDirectory();
  final base = usable.length == 1
      ? usable.first.name.replaceAll(RegExp(r'[^\w\-]+'), '_')
      : 'nikoray-${usable.length}-profil';
  final f = File('${dir.path}/${base.isEmpty ? 'profil' : base}.json');
  await f.writeAsString(ConfigFormats.encodeProfiles(usable));
  await Share.shareXFiles([XFile(f.path, mimeType: 'application/json')], subject: 'NikoRay profil');
}

/// Creates a locked .nkr file from [configs] (expiry, device binding, note) and shares it.
Future<void> exportLockedFlow(BuildContext context, List<VpnConfig> configs) async {
  final usable = configs.where((c) => !LockedProfiles.isLocked(c)).toList();
  if (usable.isEmpty) {
    nkToast(context, 'Kilitli profiller yeniden kilitlenemez', error: true);
    return;
  }
  DateTime? expire = DateTime.now().add(const Duration(days: 30));
  final hwids = TextEditingController();
  final note = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => AlertDialog(
        title: Text('${usable.length} profil kilitlenecek'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Alan kişi sunucu bilgilerini göremez, düzenleyemez ve paylaşamaz.', style: NkText.caption),
            const SizedBox(height: NkSpace.lg),
            NkSegmented<int>(
              value: expire == null ? 0 : 1,
              items: const {0: 'Süresiz', 1: 'Son tarihli'},
              onChanged: (v) => setLocal(() => expire = v == 0 ? null : DateTime.now().add(const Duration(days: 30))),
            ),
            if (expire != null) ...[
              const SizedBox(height: NkSpace.sm),
              NkTile(
                icon: Icons.event_rounded,
                title: 'Son kullanma: ${Fmt.date(expire!)}',
                onTap: () async {
                  final d = await showDatePicker(
                    context: ctx,
                    initialDate: expire!,
                    firstDate: DateTime.now(),
                    lastDate: DateTime.now().add(const Duration(days: 3650)),
                  );
                  if (d != null) setLocal(() => expire = DateTime(d.year, d.month, d.day, 23, 59));
                },
              ),
            ],
            const SizedBox(height: NkSpace.md),
            NkField(
              label: 'HWID listesi (isteğe bağlı)',
              controller: hwids,
              mono: true,
              maxLines: 3,
              helper: 'Her satıra bir HWID. Boşsa her cihazda açılır.',
            ),
            NkField(label: 'Not (isteğe bağlı)', controller: note),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              style: TextButton.styleFrom(foregroundColor: NkColors.text2),
              child: const Text('Vazgeç')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Oluştur')),
        ],
      ),
    ),
  );
  if (ok != true) return;
  final text = await LockedProfiles.create(
    usable,
    expire: expire,
    hwids: hwids.text.split(RegExp(r'[\s,;]+')),
    note: note.text.trim(),
  );
  final dir = await getTemporaryDirectory();
  final f = File('${dir.path}/nikoray-${DateTime.now().millisecondsSinceEpoch ~/ 1000}.nkr');
  await f.writeAsString(text);
  await Share.shareXFiles([XFile(f.path)], subject: 'NikoRay kilitli profil');
}

/// Adds the device HWID to the clipboard (used when asking a provider for a locked file).
Future<void> copyHwid(BuildContext context) async {
  final h = await VpnChannel.hwid();
  if (context.mounted) await nkCopy(context, h, label: 'HWID');
}
