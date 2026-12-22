import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Allaitement minuté, mémorisé jusqu'à sa validation ou son abandon.
class FeedingSession {
  const FeedingSession({
    required this.babyId,
    required this.sideName,
    required this.startedAt,
    this.baseSeconds = 0,
    this.runningSince,
  });

  final String babyId;
  final String sideName;

  /// Date de début de l'événement.
  final DateTime startedAt;

  /// Durée déjà acquise avant le dernier démarrage du minuteur.
  final int baseSeconds;

  /// Heure du dernier démarrage, ou rien si le minuteur est arrêté.
  final DateTime? runningSince;

  bool get running => runningSince != null;

  /// Calculée à partir de l'heure : reste juste écran éteint ou application
  /// fermée.
  int secondsAt(DateTime now) {
    if (runningSince == null) return baseSeconds;
    final elapsed = now.difference(runningSince!).inSeconds;
    return baseSeconds + (elapsed < 0 ? 0 : elapsed);
  }

  Map<String, Object?> toJson() => {
    'babyId': babyId,
    'side': sideName,
    'startedAt': startedAt.millisecondsSinceEpoch,
    'baseSeconds': baseSeconds,
    'runningSince': runningSince?.millisecondsSinceEpoch,
  };

  factory FeedingSession.fromJson(Map<String, dynamic> json) => FeedingSession(
    babyId: json['babyId'] as String,
    sideName: json['side'] as String,
    startedAt: DateTime.fromMillisecondsSinceEpoch(json['startedAt'] as int),
    baseSeconds: json['baseSeconds'] as int,
    runningSince: switch (json['runningSince']) {
      final int millis => DateTime.fromMillisecondsSinceEpoch(millis),
      _ => null,
    },
  );
}

/// Mémorise l'allaitement en cours : il continue quand on quitte l'écran.
class FeedingTimer {
  const FeedingTimer();

  static const _storageKey = 'feeding_timer_session_v1';

  Future<FeedingSession?> activeSession() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final raw = preferences.getString(_storageKey);
      if (raw == null) return null;
      return FeedingSession.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> save(FeedingSession session) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(_storageKey, jsonEncode(session.toJson()));
    } catch (_) {
      // Un stockage en échec ne doit pas bloquer la saisie.
    }
  }

  Future<void> forget() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.remove(_storageKey);
    } catch (_) {}
  }
}
