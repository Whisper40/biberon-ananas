import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Déroulé du tirage guidé : préparation, puis tirage (annonce intermédiaire facultative).
class PumpingPlan {
  const PumpingPlan({
    this.preparation = const Duration(minutes: 2),
    this.pumping = const Duration(minutes: 15),
    this.halfway,
  });

  /// Tirage de nuit : 10 min, sans annonce intermédiaire.
  static const night = PumpingPlan(pumping: Duration(minutes: 10));

  /// Entre 1 h et 6 h du matin, le tirage dure 10 min au lieu de 15.
  static PumpingPlan forStart(DateTime startedAt) =>
      isNight(startedAt) ? night : const PumpingPlan();

  static bool isNight(DateTime time) => time.hour >= 1 && time.hour < 6;

  final Duration preparation;
  final Duration pumping;

  /// Annonce intermédiaire (chant d'oiseau et voix), ou aucune.
  final Duration? halfway;

  Duration get total => preparation + pumping;

  /// Durée de tirage réglable avec les touches − et +.
  static const minPumping = Duration(minutes: 5);
  static const maxPumping = Duration(minutes: 30);

  PumpingPlan withPumping(Duration value) =>
      PumpingPlan(preparation: preparation, pumping: value, halfway: halfway);
}

enum PumpingPhase { preparation, pumping, done }

/// État calculé à partir de l'heure de lancement : il reste juste même si
/// l'application a été mise en arrière-plan ou fermée.
class PumpingProgress {
  PumpingProgress(this.plan, this.startedAt, DateTime now)
    : elapsed = now.difference(startedAt);

  final PumpingPlan plan;
  final DateTime startedAt;
  final Duration elapsed;

  PumpingPhase get phase {
    if (elapsed < plan.preparation) return PumpingPhase.preparation;
    if (elapsed < plan.total) return PumpingPhase.pumping;
    return PumpingPhase.done;
  }

  DateTime get pumpingStartedAt => startedAt.add(plan.preparation);

  /// Durée de tirage effective, hors préparation.
  Duration get pumpingElapsed {
    final value = elapsed - plan.preparation;
    if (value.isNegative) return Duration.zero;
    return value > plan.pumping ? plan.pumping : value;
  }

  Duration get remainingInPhase => switch (phase) {
    PumpingPhase.preparation => plan.preparation - elapsed,
    PumpingPhase.pumping => plan.total - elapsed,
    PumpingPhase.done => Duration.zero,
  };

  double get phaseFraction => switch (phase) {
    PumpingPhase.preparation =>
      elapsed.inMilliseconds / plan.preparation.inMilliseconds,
    PumpingPhase.pumping =>
      pumpingElapsed.inMilliseconds / plan.pumping.inMilliseconds,
    PumpingPhase.done => 1,
  };

  bool get halfwayPassed =>
      plan.halfway != null && pumpingElapsed >= plan.halfway!;
}

/// Séance guidée mémorisée : elle continue quand on quitte l'écran.
class PumpingSession {
  const PumpingSession({
    required this.startedAt,
    this.babyId,
    this.sideName,
    this.pumping,
  });

  final DateTime startedAt;
  final String? babyId;
  final String? sideName;

  /// Durée de tirage choisie, si elle diffère de celle par défaut.
  final Duration? pumping;

  /// Déroulé de la séance : celui par défaut, avec la durée choisie.
  PumpingPlan planFrom(PumpingPlan Function(DateTime) defaultFor) {
    final base = defaultFor(startedAt);
    return pumping == null ? base : base.withPumping(pumping!);
  }

  PumpingPlan get plan => planFrom(PumpingPlan.forStart);
}

/// Dernière mesure du bruit ambiant faite par le téléphone, et volume des
/// annonces qui en découle.
class AmbientNoiseReading {
  const AmbientNoiseReading({
    required this.decibels,
    required this.label,
    required this.percent,
  });

  final double decibels;

  /// calme, normale ou bruyante.
  final String label;
  final int percent;

  String get summary =>
      'Ambiance $label (${decibels.round()} dB) · annonces à $percent %';
}

/// Lance et mémorise une séance guidée, et confie les alertes à Android.
class PumpingGuide {
  const PumpingGuide();

  static const _channel = MethodChannel('biberon/pumping');
  static const _storageKey = 'pumping_guided_started_at';
  static const _babyKey = 'pumping_guided_baby';
  static const _sideKey = 'pumping_guided_side';
  static const _pumpingKey = 'pumping_guided_pumping_millis';

  /// Au-delà, une séance oubliée n'est plus reprise.
  static const _resumeWindow = Duration(hours: 2);

  Future<PumpingSession?> activeSession() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final millis = preferences.getInt(_storageKey);
      if (millis == null) return null;
      final startedAt = DateTime.fromMillisecondsSinceEpoch(millis);
      if (DateTime.now().difference(startedAt) > _resumeWindow) {
        await forget();
        return null;
      }
      return PumpingSession(
        startedAt: startedAt,
        babyId: preferences.getString(_babyKey),
        sideName: preferences.getString(_sideKey),
        pumping: switch (preferences.getInt(_pumpingKey)) {
          final int millis => Duration(milliseconds: millis),
          null => null,
        },
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> start(
    DateTime startedAt,
    PumpingPlan plan, {
    String? babyId,
    String? sideName,
  }) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setInt(_storageKey, startedAt.millisecondsSinceEpoch);
      if (babyId != null) await preferences.setString(_babyKey, babyId);
      if (sideName != null) await preferences.setString(_sideKey, sideName);
      await preferences.setInt(_pumpingKey, plan.pumping.inMilliseconds);
    } catch (_) {}
    await _schedule(startedAt, plan);
  }

  /// Change la durée du tirage en cours : la fin et l'annonce sont replanifiées.
  Future<void> adjust(DateTime startedAt, PumpingPlan plan) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setInt(_pumpingKey, plan.pumping.inMilliseconds);
    } catch (_) {}
    await _schedule(startedAt, plan);
  }

  Future<void> _schedule(DateTime startedAt, PumpingPlan plan) =>
      _invoke('schedule', {
        'startMillis': startedAt.millisecondsSinceEpoch,
        'preparationMillis': plan.preparation.inMilliseconds,
        'pumpingMillis': plan.pumping.inMilliseconds,
        'halfwayMillis': plan.halfway?.inMilliseconds ?? 0,
      });

  Future<void> updateSide(String sideName) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      if (preferences.containsKey(_storageKey)) {
        await preferences.setString(_sideKey, sideName);
      }
    } catch (_) {}
  }

  /// Oublie la séance (une fois validée) sans annuler d'alerte à venir.
  Future<void> forget() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.remove(_storageKey);
      await preferences.remove(_babyKey);
      await preferences.remove(_sideKey);
      await preferences.remove(_pumpingKey);
    } catch (_) {}
  }

  /// Interrompt la séance : plus aucune alerte ne sera déclenchée.
  Future<void> cancel() async {
    await forget();
    await _invoke('cancel');
  }

  /// Dernière mesure du bruit ambiant, ou rien (micro refusé, pas encore mesuré).
  Future<AmbientNoiseReading?> ambientNoise() async {
    try {
      final value = await _channel.invokeMapMethod<String, Object?>('ambient');
      if (value == null) return null;
      return AmbientNoiseReading(
        decibels: (value['decibels']! as num).toDouble(),
        label: value['label']! as String,
        percent: (value['percent']! as num).toInt(),
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// Joue une annonce d'essai au volume qui serait choisi maintenant.
  Future<void> playTestAnnouncement() => _invoke('testAnnouncement');

  Future<void> keepScreenOn(bool enabled) =>
      _invoke('keepScreenOn', {'enabled': enabled});

  Future<void> _invoke(String method, [Map<String, Object?>? arguments]) async {
    try {
      await _channel.invokeMethod<void>(method, arguments);
    } on MissingPluginException {
      // Plateforme sans alertes natives (tests, ordinateur).
    } on PlatformException {
      // Une alerte manquée ne doit pas bloquer la saisie.
    }
  }
}
