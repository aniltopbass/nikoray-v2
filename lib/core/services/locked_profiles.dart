import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:uuid/uuid.dart';

import '../models/vpn_config.dart';
import 'vpn_channel.dart';

/// Locked profile files (.nkr) — the NikoRay counterpart of HTTP Custom .hc,
/// NPV .npvt and NetMod .nm files: encrypted, optionally bound to devices
/// (HWID) and an expiry date. Imported profiles hide their server details and
/// cannot be edited, shared or exported as links.
///
/// Like every client-side lock, this stops casual copying; it is not DRM.
abstract final class LockedProfiles {
  static const header = 'NIKORAY-LOCKED:1';
  static final _algo = AesGcm.with256bits();

  // Settings keys stored on imported profiles.
  static const kLocked = '_locked';
  static const kExpire = '_expire';
  static const kNote = '_lockNote';

  static bool isLockedFile(String text) => text.trimLeft().startsWith(header);

  static bool isLocked(VpnConfig c) => c.settings[kLocked] == true;

  static DateTime? expiry(VpnConfig c) {
    final v = c.settings[kExpire];
    return v is num ? DateTime.fromMillisecondsSinceEpoch(v.toInt()) : null;
  }

  static bool isExpired(VpnConfig c) {
    final e = expiry(c);
    return e != null && DateTime.now().isAfter(e);
  }

  static Future<SecretKey> _key() async {
    final digest = await Sha256().hash(utf8.encode('nikoray.locked.v1|8f1c2e7a-ns|NIKORAY'));
    return SecretKey(digest.bytes);
  }

  static Future<String> create(
    List<VpnConfig> configs, {
    DateTime? expire,
    List<String> hwids = const [],
    String note = '',
  }) async {
    final clean = configs
        .where((c) => !isLocked(c))
        .map((c) => c.copyWith(clearPing: true).toJson())
        .toList();
    final payload = jsonEncode({
      'v': 1,
      'createdAt': DateTime.now().toIso8601String(),
      'lock': {
        'expire': expire?.millisecondsSinceEpoch,
        'hwid': hwids.map((h) => h.trim().toLowerCase()).where((h) => h.isNotEmpty).toList(),
        'note': note,
      },
      'configs': clean,
    });
    final box = await _algo.encrypt(utf8.encode(payload), secretKey: await _key());
    return '$header\n${base64Url.encode(box.concatenation())}\n';
  }

  /// Decrypts a .nkr file and returns the profiles marked as locked.
  /// Throws [FormatException] with a user-facing message.
  static Future<List<VpnConfig>> open(String text, {String group = kLocalGroup}) async {
    final lines = text.trim().split(RegExp(r'\s+'));
    if (lines.length < 2 || lines.first != header) {
      throw const FormatException('Geçerli bir kilitli NikoRay dosyası değil');
    }
    final Map<String, dynamic> data;
    try {
      final box = SecretBox.fromConcatenation(base64Url.decode(lines[1]),
          nonceLength: _algo.nonceLength, macLength: _algo.macAlgorithm.macLength);
      final clear = await _algo.decrypt(box, secretKey: await _key());
      data = Map<String, dynamic>.from(jsonDecode(utf8.decode(clear)) as Map);
    } catch (_) {
      throw const FormatException('Dosya bozuk veya değiştirilmiş');
    }
    final lock = Map<String, dynamic>.from(data['lock'] as Map? ?? const {});
    final expire = (lock['expire'] as num?)?.toInt();
    if (expire != null && DateTime.now().millisecondsSinceEpoch > expire) {
      throw const FormatException('Bu dosyanın kullanım süresi dolmuş');
    }
    final hwids = (lock['hwid'] as List? ?? const []).map((e) => '$e').toList();
    if (hwids.isNotEmpty) {
      final mine = (await VpnChannel.hwid()).toLowerCase();
      if (!hwids.contains(mine)) {
        throw const FormatException('Bu dosya bu cihaz için oluşturulmamış (HWID eşleşmiyor)');
      }
    }
    final note = '${lock['note'] ?? ''}';
    return (data['configs'] as List? ?? const []).map((e) {
      final c = VpnConfig.fromJson(Map<String, dynamic>.from(e as Map));
      return c.copyWith(
        id: const Uuid().v4(),
        group: group,
        createdAt: DateTime.now(),
        settings: {
          ...c.settings,
          kLocked: true,
          if (expire != null) kExpire: expire,
          if (note.isNotEmpty) kNote: note,
        },
      );
    }).toList();
  }
}
