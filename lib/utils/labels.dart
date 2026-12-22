String two(int value) => value.toString().padLeft(2, '0');

/// 08:05
String timeLabel(DateTime date) => '${two(date.hour)}:${two(date.minute)}';

/// 03/12/2026
String dateLabel(DateTime date) =>
    '${two(date.day)}/${two(date.month)}/${date.year}';

/// 03/12/2026 · 08:05
String dateTimeLabel(DateTime date) =>
    '${dateLabel(date)} · ${timeLabel(date)}';

/// 12:34, pour un compte à rebours (arrondi à la seconde supérieure).
String countdownLabel(Duration value) {
  final seconds = (value.inMilliseconds / 1000).ceil();
  return '${two(seconds ~/ 60)}:${two(seconds % 60)}';
}

/// 01:12:34
String clockLabel(int seconds) =>
    '${two(seconds ~/ 3600)}:${two((seconds ~/ 60) % 60)}:${two(seconds % 60)}';
