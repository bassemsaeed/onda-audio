abstract final class OndaFormatters {
  /// Formats a duration as `mm:ss` or `h:mm:ss` for tabular alignment.
  static String duration(Duration d) {
    final totalSeconds = d.inSeconds.clamp(0, 359999);
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;

    final mm = minutes.toString().padLeft(hours > 0 ? 2 : 1, '0');
    final ss = seconds.toString().padLeft(2, '0');

    if (hours > 0) {
      return '$hours:$mm:$ss';
    }
    return '$mm:$ss';
  }

  static String durationSeconds(int seconds) =>
      duration(Duration(seconds: seconds.clamp(0, 359999)));

  /// Formats byte sizes as crisp human-readable MB / GB / KB strings.
  static String bytes(int bytes) {
    if (bytes <= 0) return '0 MB';
    const kb = 1024.0;
    const mb = kb * 1024.0;
    const gb = mb * 1024.0;
    if (bytes >= gb) {
      return '${(bytes / gb).toStringAsFixed(2)} GB';
    }
    if (bytes >= mb) {
      final value = bytes / mb;
      return '${value >= 100 ? value.toStringAsFixed(0) : value.toStringAsFixed(1)} MB';
    }
    return '${(bytes / kb).toStringAsFixed(0)} KB';
  }

  /// Formats transfer speed in MB/s or KB/s.
  static String speed(int bytesPerSec) {
    if (bytesPerSec <= 0) return '—';
    const mb = 1024.0 * 1024.0;
    if (bytesPerSec >= mb) {
      return '${(bytesPerSec / mb).toStringAsFixed(1)} MB/s';
    }
    return '${(bytesPerSec / 1024.0).toStringAsFixed(0)} KB/s';
  }

  /// Formats view counts compactly (e.g. 1.4M, 82K).
  static String compactViews(int views) {
    if (views <= 0) return '';
    if (views >= 1000000) {
      return '${(views / 1000000).toStringAsFixed(1)}M';
    }
    if (views >= 1000) {
      return '${(views / 1000).toStringAsFixed(views >= 100000 ? 0 : 1)}K';
    }
    return '$views';
  }
}
