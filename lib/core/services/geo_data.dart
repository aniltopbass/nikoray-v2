import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../demo.dart';
import 'net_tools.dart';

class GeoStatus {
  const GeoStatus({required this.ready, this.updatedAt, this.bytes = 0});
  final bool ready;
  final DateTime? updatedAt;
  final int bytes;
}

/// geoip.dat / geosite.dat for Xray rules (geoip:tr, geosite:category-ads-all…).
/// Stored in the app files dir, where the native side points XRAY_LOCATION_ASSET.
abstract final class GeoData {
  static const _base = 'https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/';
  static const files = ['geoip.dat', 'geosite.dat'];

  static Future<GeoStatus> status() async {
    if (kShots) {
      return GeoStatus(ready: true, updatedAt: DateTime.now().subtract(const Duration(days: 2)), bytes: 26214400);
    }
    final dir = await getApplicationSupportDirectory();
    var bytes = 0;
    DateTime? oldest;
    for (final f in files) {
      final file = File('${dir.path}/$f');
      if (!await file.exists()) return const GeoStatus(ready: false);
      bytes += await file.length();
      final m = await file.lastModified();
      if (oldest == null || m.isBefore(oldest)) oldest = m;
    }
    return GeoStatus(ready: true, updatedAt: oldest, bytes: bytes);
  }

  /// Downloads both files; yields overall progress 0..1.
  static Stream<double> download() async* {
    final dir = await getApplicationSupportDirectory();
    final client = NetTools.client();
    try {
      for (var i = 0; i < files.length; i++) {
        final name = files[i];
        final res = await client.send(http.Request('GET', Uri.parse('$_base$name')));
        if (res.statusCode != 200) throw HttpException('$name: HTTP ${res.statusCode}');
        final total = res.contentLength ?? 0;
        final tmp = File('${dir.path}/$name.part');
        final sink = tmp.openWrite();
        var got = 0;
        await for (final chunk in res.stream) {
          sink.add(chunk);
          got += chunk.length;
          if (total > 0) yield (i + got / total) / files.length;
        }
        await sink.close();
        await tmp.rename('${dir.path}/$name');
        yield (i + 1) / files.length;
      }
    } finally {
      client.close();
    }
  }
}
