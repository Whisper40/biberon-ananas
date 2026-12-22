import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../data/food_catalog.dart';
import '../models/baby.dart';
import '../models/baby_event.dart';
import '../models/food.dart';

const babiesStorageKey = 'biberon_ananas_babies_v1';
const eventsStorageKey = 'biberon_ananas_events_v1';
const activeBabyStorageKey = 'biberon_ananas_active_baby_v1';
const customFoodsStorageKey = 'biberon_ananas_custom_foods_v1';

class BabyBackup {
  const BabyBackup({
    required this.babies,
    required this.events,
    required this.activeBabyId,
    this.customFoods = const [],
  });

  final List<Baby> babies;
  final List<BabyEvent> events;
  final String? activeBabyId;
  final List<Food> customFoods;
}

class BabyRepository {
  BabyRepository({SharedPreferences? preferences}) {
    _preferences = preferences;
  }

  SharedPreferences? _preferences;
  final List<Baby> _babies = [];
  final List<BabyEvent> _events = [];

  /// Aliments ajoutés par l'utilisateur, communs à tous les enfants.
  final List<Food> _customFoods = [];

  /// Entrées illisibles, par clé de stockage : elles ne sont pas affichées,
  /// mais réécrites telles quelles pour ne jamais être perdues.
  final Map<String, List<Object?>> _unreadable = {};
  String? _activeBabyId;

  /// Catalogue complet : aliments Ciqual puis aliments personnalisés.
  List<Food> get foods => [...ciqualFoods, ..._customFoods];

  Food foodById(String id) =>
      foods.where((food) => food.id == id).firstOrNull ??
      Food(id: id, name: 'Aliment supprimé', category: FoodCategory.other);

  List<Baby> get babies => List.unmodifiable(_babies);
  List<BabyEvent> get events => List.unmodifiable(_events);
  Baby? get activeBaby => _babies.cast<Baby?>().firstWhere(
    (baby) => baby?.id == _activeBabyId,
    orElse: () => _babies.isEmpty ? null : _babies.first,
  );

  Future<void> init() async {
    _preferences ??= await SharedPreferences.getInstance();
    _unreadable.clear();
    final babies = await _load(babiesStorageKey, Baby.fromJson);
    final events = await _load(eventsStorageKey, BabyEvent.fromJson);
    final foods = await _load(customFoodsStorageKey, Food.fromJson);
    _babies
      ..clear()
      ..addAll(babies);
    _events
      ..clear()
      ..addAll(events);
    _customFoods
      ..clear()
      ..addAll(foods);
    _activeBabyId = _preferences!.getString(activeBabyStorageKey);
    if (!_babies.any((baby) => baby.id == _activeBabyId)) {
      _activeBabyId = _babies.isEmpty ? null : _babies.first.id;
    }
  }

  Future<List<T>> _load<T>(
    String key,
    T Function(Map<String, dynamic>) decode,
  ) async {
    final source = _preferences!.getString(key);
    if (source == null || source.isEmpty) return <T>[];
    final Object? decoded;
    try {
      decoded = jsonDecode(source);
      if (decoded is! List) throw const FormatException('Liste attendue.');
    } on FormatException {
      // Contenu entièrement illisible : on en garde une copie avant que le
      // prochain enregistrement ne le remplace.
      await _preferences!.setString('${key}_illisible', source);
      return <T>[];
    }
    final items = <T>[];
    for (final raw in decoded) {
      try {
        items.add(decode(raw as Map<String, dynamic>));
      } catch (_) {
        (_unreadable[key] ??= []).add(raw);
      }
    }
    return items;
  }

  Future<void> addBaby(Baby baby) async {
    _babies.add(baby);
    _activeBabyId = baby.id;
    await _persist();
  }

  Future<void> updateBaby(Baby baby) async {
    final index = _babies.indexWhere((candidate) => candidate.id == baby.id);
    if (index < 0) return;
    _babies[index] = baby;
    await _persist();
  }

  /// Supprime l'enfant et tous ses événements.
  Future<void> deleteBaby(String id) async {
    _babies.removeWhere((baby) => baby.id == id);
    _events.removeWhere((event) => event.babyId == id);
    if (_activeBabyId == id) _activeBabyId = _babies.firstOrNull?.id;
    await _persist();
  }

  Future<void> setActiveBaby(String id) async {
    if (!_babies.any((baby) => baby.id == id)) return;
    _activeBabyId = id;
    await _preferences!.setString(activeBabyStorageKey, id);
  }

  Future<void> saveEvent(BabyEvent event) async {
    if (!_babies.any((baby) => baby.id == event.babyId)) {
      throw StateError(
        'Impossible d’enregistrer un événement sans enfant associé.',
      );
    }
    final index = _events.indexWhere((candidate) => candidate.id == event.id);
    if (index == -1) {
      _events.add(event);
    } else {
      _events[index] = event;
    }
    await _persist();
  }

  Future<Food> addCustomFood({
    required String name,
    required FoodCategory category,
    Set<Allergen> allergens = const {},
  }) async {
    final food = Food(
      id: 'custom_${DateTime.now().microsecondsSinceEpoch}',
      name: name.trim(),
      category: category,
      allergens: allergens,
    );
    _customFoods.add(food);
    await _persist();
    return food;
  }

  Future<void> updateCustomFood(Food food) async {
    final index = _customFoods.indexWhere((other) => other.id == food.id);
    if (index < 0) return;
    _customFoods[index] = food;
    await _persist();
  }

  /// Les repas passés gardent l'aliment, affiché « Aliment supprimé ».
  Future<void> deleteCustomFood(String id) async {
    _customFoods.removeWhere((food) => food.id == id);
    await _persist();
  }

  Future<void> deleteEvent(String id) async {
    _events.removeWhere((event) => event.id == id);
    await _persist();
  }

  List<BabyEvent> eventsForBaby(String babyId) =>
      _events.where((event) => event.babyId == babyId).toList()
        ..sort((a, b) => b.startedAt.compareTo(a.startedAt));

  String exportJson() {
    final payload = <String, Object?>{
      'format': 'biberon_ananas_backup',
      'version': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'activeBabyId': activeBaby?.id,
      'babies': _babies.map((baby) => baby.toJson()).toList(),
      'events': _events.map((event) => event.toJson()).toList(),
      'customFoods': _customFoods.map((food) => food.toJson()).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  BabyBackup parseBackupData(String content) {
    final Object? decoded;
    try {
      decoded = jsonDecode(content);
    } on FormatException {
      rethrow;
    }
    if (decoded is! Map<String, dynamic> ||
        decoded['format'] != 'biberon_ananas_backup' ||
        decoded['version'] != 1) {
      throw const FormatException(
        'Ce fichier n’est pas une sauvegarde Biberon Ananas reconnue.',
      );
    }
    final rawBabies = decoded['babies'];
    final rawEvents = decoded['events'];
    if (rawBabies is! List || rawEvents is! List) {
      throw const FormatException(
        'La sauvegarde doit contenir les profils et les événements.',
      );
    }

    try {
      final babies = rawBabies.map((raw) {
        if (raw is! Map) throw const FormatException('Profil enfant invalide.');
        return Baby.fromJson(Map<String, dynamic>.from(raw));
      }).toList();
      final events = rawEvents.map((raw) {
        if (raw is! Map) throw const FormatException('Événement invalide.');
        return BabyEvent.fromJson(Map<String, dynamic>.from(raw));
      }).toList();
      final babyIds = babies.map((baby) => baby.id).toSet();
      if (babyIds.length != babies.length) {
        throw const FormatException(
          'La sauvegarde contient des profils en double.',
        );
      }
      final eventIds = events.map((event) => event.id).toSet();
      if (eventIds.length != events.length) {
        throw const FormatException(
          'La sauvegarde contient des événements en double.',
        );
      }
      if (events.any((event) => !babyIds.contains(event.babyId))) {
        throw const FormatException(
          'Un événement de la sauvegarde ne correspond à aucun profil enfant.',
        );
      }
      final rawFoods = decoded['customFoods'];
      final customFoods = rawFoods is List
          ? rawFoods.map((raw) {
              if (raw is! Map) throw const FormatException('Aliment invalide.');
              return Food.fromJson(Map<String, dynamic>.from(raw));
            }).toList()
          : <Food>[];
      final activeBabyId = decoded['activeBabyId'] as String?;
      if (activeBabyId != null && !babyIds.contains(activeBabyId)) {
        throw const FormatException(
          'Le profil actif indiqué dans la sauvegarde est introuvable.',
        );
      }
      return BabyBackup(
        babies: babies,
        events: events,
        activeBabyId: activeBabyId,
        customFoods: customFoods,
      );
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException(
        'La sauvegarde contient des profils ou événements illisibles.',
      );
    }
  }

  Future<void> restoreBackup(BabyBackup backup) async {
    final babyIds = backup.babies.map((baby) => baby.id).toSet();
    if (babyIds.length != backup.babies.length ||
        backup.events.any((event) => !babyIds.contains(event.babyId))) {
      throw const FormatException(
        'La sauvegarde contient des données incohérentes.',
      );
    }
    _unreadable.clear();
    _babies
      ..clear()
      ..addAll(backup.babies);
    _events
      ..clear()
      ..addAll(backup.events);
    _customFoods
      ..clear()
      ..addAll(backup.customFoods);
    _activeBabyId =
        backup.activeBabyId != null && babyIds.contains(backup.activeBabyId)
        ? backup.activeBabyId
        : _babies.firstOrNull?.id;
    await _persist();
  }

  Future<void> _store(String key, Iterable<Object?> items) => _preferences!
      .setString(key, jsonEncode([...items, ...?_unreadable[key]]));

  Future<void> _persist() async {
    await _store(babiesStorageKey, _babies.map((baby) => baby.toJson()));
    await _store(eventsStorageKey, _events.map((event) => event.toJson()));
    await _store(
      customFoodsStorageKey,
      _customFoods.map((food) => food.toJson()),
    );
    if (_activeBabyId != null) {
      await _preferences!.setString(activeBabyStorageKey, _activeBabyId!);
    } else {
      await _preferences!.remove(activeBabyStorageKey);
    }
  }
}
