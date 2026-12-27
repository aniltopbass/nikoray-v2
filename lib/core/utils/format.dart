abstract final class Fmt {
  static String bytes(num b) {
    if (b < 1024) return '${b.toInt()} B';
    const units = ['KB', 'MB', 'GB', 'TB'];
    var v = b / 1024;
    var i = 0;
    while (v >= 1024 && i < units.length - 1) {
      v /= 1024;
      i++;
    }
    return '${v.toStringAsFixed(v >= 100 ? 0 : 1)} ${units[i]}';
  }

  /// Bytes per second → "1.2 MB/s".
  static String speed(num bps) => '${bytes(bps)}/s';

  static String duration(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final h = d.inHours;
    return '${two(h)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
  }

  static String ago(DateTime? t) {
    if (t == null) return 'hiç';
    final d = DateTime.now().difference(t);
    if (d.inSeconds < 60) return 'az önce';
    if (d.inMinutes < 60) return '${d.inMinutes} dk önce';
    if (d.inHours < 24) return '${d.inHours} sa önce';
    return '${d.inDays} gün önce';
  }

  static String date(DateTime t) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(t.day)}.${two(t.month)}.${t.year}';
  }

  static String time(DateTime t) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
  }

  static String latency(int? ms) {
    if (ms == null) return '—';
    if (ms < 0) return 'zaman aşımı';
    return '$ms ms';
  }

  /// Turkish upper case: i becomes İ, not I.
  static String upper(String s) => s.replaceAll('i', 'İ').toUpperCase();

  /// Hides the third octet of an IPv4 address; other hosts are returned unchanged.
  static String maskHost(String host) {
    final m = RegExp(r'^(\d+)\.(\d+)\.\d+\.(\d+)$').firstMatch(host);
    return m == null ? host : '${m[1]}.${m[2]}.•••.${m[3]}';
  }

  static String daysLeft(DateTime expire) {
    final d = expire.difference(DateTime.now());
    if (d.isNegative) return 'süresi doldu';
    if (d.inDays >= 1) return '${d.inDays} gün kaldı';
    return '${d.inHours} saat kaldı';
  }
}
