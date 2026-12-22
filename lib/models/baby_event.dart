enum BabyEventType {
  breastfeeding('Allaitement'),
  bottle('Biberon'),
  pumping('Tirage de lait'),
  diaper('Couche'),
  meal('Repas'),
  weight('Poids'),
  height('Taille');

  const BabyEventType(this.label);

  final String label;

  static BabyEventType fromJson(Object? value) =>
      BabyEventType.values.firstWhere(
        (type) => type.name == value,
        orElse: () =>
            throw FormatException('Type d’événement inconnu : $value.'),
      );
}

enum BreastSide {
  left('Gauche'),
  right('Droit'),
  both('Les deux');

  const BreastSide(this.label);

  final String label;

  static BreastSide? fromJson(Object? value) => value == null
      ? null
      : BreastSide.values.cast<BreastSide?>().firstWhere(
          (side) => side?.name == value,
          orElse: () => null,
        );
}

enum DiaperKind {
  pee('Pipi'),
  poo('Caca'),
  both('Pipi + Caca');

  const DiaperKind(this.label);

  final String label;

  static DiaperKind? fromJson(Object? value) => value == null
      ? null
      : DiaperKind.values.cast<DiaperKind?>().firstWhere(
          (kind) => kind?.name == value,
          orElse: () => null,
        );
}

/// Texture proposée lors d'un repas de diversification.
enum MealTexture {
  smooth('Lisse'),
  mashed('Écrasé'),
  lumpy('Petits morceaux'),
  pieces('Morceaux');

  const MealTexture(this.label);

  final String label;

  static MealTexture? fromJson(Object? value) =>
      MealTexture.values.where((t) => t.name == value).firstOrNull;
}

/// Accueil réservé par bébé à un aliment.
enum FoodLiking {
  liked('Aimé'),
  mixed('Mitigé'),
  refused('Refusé');

  const FoodLiking(this.label);

  final String label;

  static FoodLiking fromJson(Object? value) => FoodLiking.values.firstWhere(
    (l) => l.name == value,
    orElse: () => FoodLiking.liked,
  );
}

/// Aliment goûté pendant un repas, avec l'accueil que bébé lui a réservé.
class MealFood {
  const MealFood({required this.foodId, this.liking = FoodLiking.liked});

  final String foodId;
  final FoodLiking liking;

  MealFood copyWith({FoodLiking? liking}) =>
      MealFood(foodId: foodId, liking: liking ?? this.liking);

  Map<String, Object?> toJson() => {'foodId': foodId, 'liking': liking.name};

  factory MealFood.fromJson(Map<String, dynamic> json) => MealFood(
    foodId: json['foodId'] as String,
    liking: FoodLiking.fromJson(json['liking']),
  );
}

class BabyEvent {
  const BabyEvent({
    required this.id,
    required this.babyId,
    required this.type,
    required this.startedAt,
    required this.createdAt,
    this.durationSeconds,
    this.breastSide,
    this.amountMl,
    this.measurement,
    this.diaperKind,
    this.foods = const [],
    this.texture,
    this.amountGrams,
    this.hadReaction = false,
    this.reactionNote,
  });

  final String id;
  final String babyId;
  final BabyEventType type;
  final DateTime startedAt;
  final DateTime createdAt;
  final int? durationSeconds;
  final BreastSide? breastSide;
  final int? amountMl;
  final double? measurement;
  final DiaperKind? diaperKind;

  /// Repas : aliments goûtés, texture, quantité (g) et éventuelle réaction.
  final List<MealFood> foods;
  final MealTexture? texture;
  final int? amountGrams;
  final bool hadReaction;
  final String? reactionNote;

  Map<String, Object?> toJson() => {
    'id': id,
    'babyId': babyId,
    'type': type.name,
    'startedAt': startedAt.toIso8601String(),
    'createdAt': createdAt.toIso8601String(),
    'durationSeconds': durationSeconds,
    'breastSide': breastSide?.name,
    'amountMl': amountMl,
    'measurement': measurement,
    'diaperKind': diaperKind?.name,
    if (type == BabyEventType.meal) ...{
      'foods': foods.map((food) => food.toJson()).toList(),
      'texture': texture?.name,
      'amountGrams': amountGrams,
      'hadReaction': hadReaction,
      'reactionNote': reactionNote,
    },
  };

  factory BabyEvent.fromJson(Map<String, dynamic> json) => BabyEvent(
    id: json['id'] as String,
    babyId: json['babyId'] as String,
    type: BabyEventType.fromJson(json['type']),
    startedAt: DateTime.parse(json['startedAt'] as String),
    createdAt: DateTime.parse(json['createdAt'] as String),
    durationSeconds: (json['durationSeconds'] as num?)?.toInt(),
    breastSide: BreastSide.fromJson(json['breastSide']),
    amountMl: (json['amountMl'] as num?)?.toInt(),
    measurement: (json['measurement'] as num?)?.toDouble(),
    diaperKind: DiaperKind.fromJson(json['diaperKind']),
    foods: [
      for (final raw in (json['foods'] as List?) ?? const [])
        if (raw is Map) MealFood.fromJson(Map<String, dynamic>.from(raw)),
    ],
    texture: MealTexture.fromJson(json['texture']),
    amountGrams: (json['amountGrams'] as num?)?.toInt(),
    hadReaction: json['hadReaction'] == true,
    reactionNote: json['reactionNote'] as String?,
  );
}
