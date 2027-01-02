import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/app_settings.dart';
import '../models/subscription.dart';
import '../models/vpn_config.dart';
import '../providers/config_list_provider.dart';
import '../providers/group_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/subscription_provider.dart';
import '../utils/format.dart';
import 'locked_profiles.dart';

/// Full backup / restore of profiles, subscriptions and settings as JSON.
abstract final class Backup {
  static const _format = 'nikoray-backup';

  static Future<String> encode(WidgetRef ref) async {
    final all = ref.read(configListProvider);
    // Locked profiles stay encrypted inside the backup (one blob each, keeping expiry).
    final locked = <Map<String, dynamic>>[];
    for (final c in all.where(LockedProfiles.isLocked)) {
      final plain = c.copyWith(settings: {...c.settings}
        ..remove(LockedProfiles.kLocked)
        ..remove(LockedProfiles.kExpire));
      locked.add({
        'group': c.group,
        'file': await LockedProfiles.create([plain],
            expire: LockedProfiles.expiry(c), note: '${c.settings[LockedProfiles.kNote] ?? ''}'),
      });
    }
    final data = {
      'format': _format,
      'version': 3,
      'createdAt': DateTime.now().toIso8601String(),
      'configs': all.where((c) => !LockedProfiles.isLocked(c)).map((c) => c.toJson()).toList(),
      'locked': locked,
      'groups': ref.read(groupProvider).map((g) => g.toJson()).toList(),
      'subscriptions': ref.read(subscriptionProvider).map((s) => s.toJson()).toList(),
      'settings': ref.read(settingsProvider).toJson(),
      'selected': ref.read(selectedIdProvider),
    };
    return const JsonEncoder.withIndent('  ').convert(data);
  }

  static Future<void> share(WidgetRef ref) async {
    final dir = await getTemporaryDirectory();
    final now = DateTime.now();
    final stamp = Fmt.date(now).split('.').reversed.join();
    final file = File('${dir.path}/nikoray-yedek-$stamp.json');
    await file.writeAsString(await encode(ref));
    await Share.shareXFiles([XFile(file.path, mimeType: 'application/json')], subject: 'NikoRay yedeği');
  }

  /// Returns (profiles, subscriptions) restored, or throws FormatException.
  static Future<(int, int)?> pickAndRestore(WidgetRef ref) async {
    final res = await FilePicker.platform.pickFiles(type: FileType.any, withData: true);
    final bytes = res?.files.single.bytes;
    if (bytes == null) return null;
    final j = jsonDecode(utf8.decode(bytes));
    if (j is! Map || j['format'] != _format) {
      throw const FormatException('Bu dosya bir NikoRay yedeği değil');
    }
    final configs = (j['configs'] as List? ?? const [])
        .map((e) => VpnConfig.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    for (final l in (j['locked'] as List? ?? const [])) {
      try {
        final m = Map<String, dynamic>.from(l as Map);
        configs.addAll(await LockedProfiles.open('${m['file']}', group: '${m['group'] ?? kLocalGroup}'));
      } catch (_) {
        // expired or damaged entries are skipped
      }
    }
    final subs = (j['subscriptions'] as List? ?? const [])
        .map((e) => Subscription.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final groups = (j['groups'] as List? ?? const [])
        .map((e) => ProfileGroup.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    // Profiles whose group is not in the backup would be hidden from every tab.
    final known = {...groups.map((g) => g.id), ...subs.map((s) => s.id)};
    ref.read(configListProvider.notifier).replaceAll(
        [for (final c in configs) known.contains(c.group) ? c : c.copyWith(group: kLocalGroup)]);
    ref.read(groupProvider.notifier).replaceAll(groups);
    ref.read(subscriptionProvider.notifier).replaceAll(subs);
    if (j['settings'] is Map) {
      ref.read(settingsProvider.notifier).replace(AppSettings.fromJson(Map<String, dynamic>.from(j['settings'] as Map)));
    }
    ref.read(selectedIdProvider.notifier).select(j['selected'] as String?);
    return (configs.length, subs.length);
  }

  /// Reads profile links from a text file (.txt / .conf / .dark / .dark.backup / exported list).
  static Future<String?> pickText() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.any, withData: true);
    final bytes = res?.files.single.bytes;
    if (bytes == null) return null;
    return utf8.decode(bytes, allowMalformed: true);
  }
}
