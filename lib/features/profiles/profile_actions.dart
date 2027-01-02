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
import '../../core/parsers/darktunnel.dart';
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
Future<void> importFromText(BuildContext context, WidgetRef ref, String? text, {String group = kLocalGroup}) async {
  final t = (text ?? '').trim();
  if (t.isEmpty) {
    nkToast(context, 'Pano boş', error: true);
    return;
  }
  if (LockedProfiles.isLockedFile(t)) {
    try {
      final list = await LockedProfiles.open(t, group: group);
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
  final dtLines = t.split(RegExp(r'[\r\n]+')).map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
  if (dtLines.isNotEmpty && dtLines.every((l) => l.toLowerCase().startsWith(DarkTunnel.prefix))) {
    final dt = DarkTunnel.parseMany(t, group: group);
    if (dt.configs.isEmpty) {
      if (dt.lockedCount > 0) {
        nkToast(context, 'Kilitli DarkTunnel dosyaları (${dt.lockedCount}) çözülemez', error: true);
      } else if (dt.unsupportedCount > 0) {
        nkToast(context, 'Bu DarkTunnel protokolü henüz desteklenmiyor', error: true);
      } else {
        nkToast(context, 'Geçerli DarkTunnel profili bulunamadı', error: true);
      }
      return;
    }
    final added = ref.read(configListProvider.notifier).addAll(dt.configs);
    if (ref.read(selectedIdProvider) == null && dt.configs.isNotEmpty) {
      ref.read(selectedIdProvider.notifier).select(dt.configs.first.id);
    }
    if (!context.mounted) return;
    final dup = dt.configs.length - added;
    nkToast(context, [
      '$added DarkTunnel profili eklendi',
      if (dup > 0) '$dup zaten vardı',
      if (dt.lockedCount > 0) '${dt.lockedCount} kilitli atlandı',
      if (dt.unsupportedCount > 0) '${dt.unsupportedCount} desteklenmiyor',
      if (dt.skipped > 0) '${dt.skipped} okunamadı',
    ].join(' · '));
    return;
  }
  final res = ShareLink.parseMany(t, group: group);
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

/// "Profil ekle": import shortcuts on top, every protocol below. New profiles go to [group].
Future<void> showAddSheet(BuildContext context, WidgetRef ref, {String group = kLocalGroup}) {
  return nkSheet(context, scroll: true, builder: (sheetCtx) {
    Widget shortcut(IconData icon, String title, Future<void> Function() action) => Expanded(
          child: NkGlass(
            onTap: () async {
              Navigator.pop(sheetCtx);
              await action();
            },
            padding: const EdgeInsets.symmetric(vertical: NkSpace.md, horizontal: NkSpace.xs),
            child: Column(children: [
              Icon(icon, color: NkColors.accent, size: 22),
              const SizedBox(height: 6),
              Text(title, style: NkText.caption.copyWith(color: NkColors.text), maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
        );
    const gap = SizedBox(width: NkSpace.sm);
    const all = ProtocolInfo.all;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(NkSpace.lg, 0, NkSpace.lg, NkSpace.lg),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('Profil ekle', style: NkText.title)),
            Text('${all.where((p) => p.ready).length} protokol', style: NkText.caption),
          ]),
          const SizedBox(height: NkSpace.md),
          Row(children: [
            shortcut(Icons.qr_code_scanner_rounded, 'QR tara', () async {
              final v = await context.push<String>('/scan');
              if (v != null && context.mounted) await importFromText(context, ref, v, group: group);
            }),
            gap,
            shortcut(Icons.content_paste_rounded, 'Panodan', () async {
              final data = await Clipboard.getData(Clipboard.kTextPlain);
              if (context.mounted) await importFromText(context, ref, data?.text, group: group);
            }),
            gap,
            shortcut(Icons.file_open_outlined, 'Dosyadan', () async {
              final text = await Backup.pickText();
              if (text != null && context.mounted) await importFromText(context, ref, text, group: group);
            }),
            gap,
            shortcut(Icons.rss_feed_rounded, 'Abonelik', () => addSubscriptionFlow(context, ref)),
          ]),
          const SizedBox(height: NkSpace.lg),
          Text('ELLE YAPILANDIR', style: NkText.overline),
          const SizedBox(height: NkSpace.sm),
          for (var i = 0; i < all.length; i += 2)
            Padding(
              padding: const EdgeInsets.only(bottom: NkSpace.sm),
              child: Row(children: [
                for (final p in all.skip(i).take(2)) ...[
                  if (p != all[i]) gap,
                  Expanded(
                    child: _ProtocolCard(
                      info: p,
                      onTap: p.ready
                          ? () {
                              Navigator.pop(sheetCtx);
                              context.push(Uri(
                                path: '/profile/new',
                                queryParameters: {'protocol': p.id, 'group': group},
                              ).toString());
                            }
                          : null,
                    ),
                  ),
                ],
                if (i + 1 == all.length) ...[gap, const Spacer()],
              ]),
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
      child: NkGlass(
        onTap: onTap,
        padding: const EdgeInsets.all(NkSpace.sm + 2),
        child: Row(children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: NkColors.surface3, borderRadius: BorderRadius.circular(NkRadius.sm)),
            child: Text(info.code,
                style: NkText.caption.copyWith(color: NkColors.accent, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: NkSpace.sm + 2),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(info.label,
                  style: NkText.bodyStrong.copyWith(fontSize: 14), maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(info.ready ? info.engineLabel : 'Yakında',
                  style: NkText.caption.copyWith(fontSize: 11), maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
        ]),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Share
// ─────────────────────────────────────────────────────────────────────────────

Future<void> showShareSheet(BuildContext context, VpnConfig c) {
  final locked = LockedProfiles.isLocked(c);
  final link = locked ? null : ShareLink.toLink(c);
  return nkSheet(context, scroll: true, builder: (_) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(NkSpace.xl, 0, NkSpace.xl, NkSpace.xl),
        child: Column(children: [
          Text(c.name, style: NkText.title, textAlign: TextAlign.center),
          const SizedBox(height: NkSpace.xs),
          Text(
            locked ? '${c.info.label} · Kilitli profil' : [c.info.label, c.address].where((x) => x.isNotEmpty).join(' · '),
            style: NkText.caption,
          ),
          const SizedBox(height: NkSpace.xl),
          if (link == null)
            NkEmptyState(
              icon: locked ? Icons.lock_rounded : Icons.link_off_rounded,
              title: locked ? 'Kilitli profiller paylaşılamaz' : 'Bu protokol için paylaşım bağlantısı yok',
            )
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
          ],
          if (!LockedProfiles.isLocked(c)) ...[
            NkPillButton(
              label: 'JSON DOSYASI OLARAK PAYLAŞ',
              icon: Icons.data_object_rounded,
              style: NkPillStyle.neutral,
              height: 48,
              onPressed: () => shareProfileFile([c]),
            ),
            if (DarkTunnel.encodeConfig(c) != null) ...[
              const SizedBox(height: NkSpace.sm),
              NkPillButton(
                label: 'DARKTUNNEL (.DARK) PAYLAŞ',
                icon: Icons.file_upload_outlined,
                style: NkPillStyle.neutral,
                height: 48,
                onPressed: () => shareDarkTunnelFile([c]),
              ),
            ],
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

/// Shares unlocked compatible [configs] as `.dark` (single) or `.dark.backup` (multi-line).
Future<void> shareDarkTunnelFile(List<VpnConfig> configs) async {
  final usable = configs.where((c) => !LockedProfiles.isLocked(c)).toList();
  final text = usable.length == 1
      ? (DarkTunnel.encodeConfig(usable.first) ?? '')
      : DarkTunnel.encodeBackup(usable);
  if (text.isEmpty) return;
  final dir = await getTemporaryDirectory();
  final ext = usable.length == 1 ? 'dark' : 'dark.backup';
  final base = usable.length == 1
      ? usable.first.name.replaceAll(RegExp(r'[^\w\-]+'), '_')
      : 'nikoray-${usable.length}-profil';
  final f = File('${dir.path}/${base.isEmpty ? 'profil' : base}.$ext');
  await f.writeAsString(text);
  await Share.shareXFiles([XFile(f.path, mimeType: 'text/plain')], subject: 'DarkTunnel profil');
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
