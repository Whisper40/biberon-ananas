import '../models/baby_event.dart';
import '../models/food.dart';

/// Bilan d'un aliment pour un enfant, calculé à partir de ses repas.
class FoodTasting {
  FoodTasting(this.food);

  final Food food;
  final List<BabyEvent> meals = [];
  int liked = 0;
  int mixed = 0;
  int refused = 0;
  int reactions = 0;

  int get count => meals.length;
  bool get tasted => meals.isNotEmpty;
  bool get hasReaction => reactions > 0;
  DateTime? get lastTastedAt => meals.firstOrNull?.startedAt;
  DateTime? get firstTastedAt => meals.lastOrNull?.startedAt;

  /// Accueil lors du dernier repas où l'aliment a été proposé.
  FoodLiking? get lastLiking => meals.isEmpty
      ? null
      : meals.first.foods.firstWhere((f) => f.foodId == food.id).liking;
}

/// Suivi de la diversification : un bilan par aliment du catalogue.
class FoodDiversity {
  FoodDiversity({required List<Food> foods, required List<BabyEvent> events}) {
    for (final food in foods) {
      _byId[food.id] = FoodTasting(food);
    }
    final meals =
        events.where((event) => event.type == BabyEventType.meal).toList()
          ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    for (final meal in meals) {
      for (final item in meal.foods) {
        final tasting = _byId[item.foodId];
        if (tasting == null || tasting.meals.contains(meal)) continue;
        tasting.meals.add(meal);
        switch (item.liking) {
          case FoodLiking.liked:
            tasting.liked++;
          case FoodLiking.mixed:
            tasting.mixed++;
          case FoodLiking.refused:
            tasting.refused++;
        }
        if (meal.hadReaction) tasting.reactions++;
      }
    }
  }

  final Map<String, FoodTasting> _byId = {};

  Iterable<FoodTasting> get all => _byId.values;
  FoodTasting? operator [](String foodId) => _byId[foodId];

  int get tastedCount => all.where((t) => t.tasted).length;
  int get total => _byId.length;

  List<FoodTasting> inCategory(FoodCategory category) =>
      all.where((t) => t.food.category == category).toList();
}
