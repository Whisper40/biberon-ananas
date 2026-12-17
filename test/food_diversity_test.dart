import 'package:biberon_ananas/data/food_catalog.dart';
import 'package:biberon_ananas/models/baby.dart';
import 'package:biberon_ananas/models/baby_event.dart';
import 'package:biberon_ananas/models/food.dart';
import 'package:biberon_ananas/screens/diversity_page.dart';
import 'package:biberon_ananas/screens/event_editor_page.dart';
import 'package:biberon_ananas/screens/food_picker_page.dart';
import 'package:biberon_ananas/services/baby_repository.dart';
import 'package:biberon_ananas/services/food_diversity.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Food _byName(String name) => ciqualFoods.firstWhere((f) => f.name == name);

BabyEvent _meal(
  String id,
  DateTime at,
  List<MealFood> foods, {
  bool reaction = false,
}) => BabyEvent(
  id: id,
  babyId: 'baby-1',
  type: BabyEventType.meal,
  startedAt: at,
  createdAt: at,
  foods: foods,
  texture: MealTexture.smooth,
  hadReaction: reaction,
);

void main() {
  test(
    'le catalogue Ciqual a des identifiants uniques dans chaque catégorie',
    () {
      expect(ciqualFoods.length, greaterThan(150));
      expect(
        ciqualFoods.map((f) => f.id).toSet(),
        hasLength(ciqualFoods.length),
      );
      expect(ciqualFoods.every((f) => f.id.startsWith('ciqual_')), isTrue);
      for (final category in FoodCategory.values.where(
        (c) => c != FoodCategory.other,
      )) {
        expect(ciqualFoods.any((f) => f.category == category), isTrue);
      }
      expect(_byName('Saumon').allergens, {Allergen.poissons});
    },
  );

  test('un repas se relit à l’identique depuis le JSON', () {
    final carrot = _byName('Carotte');
    final meal = BabyEvent(
      id: 'm',
      babyId: 'baby-1',
      type: BabyEventType.meal,
      startedAt: DateTime(2026, 12, 1, 12),
      createdAt: DateTime(2026, 12, 1, 12),
      foods: [MealFood(foodId: carrot.id, liking: FoodLiking.refused)],
      texture: MealTexture.lumpy,
      amountGrams: 40,
      hadReaction: true,
      reactionNote: 'Rougeurs',
    );
    final restored = BabyEvent.fromJson(meal.toJson());
    expect(restored.foods.single.foodId, carrot.id);
    expect(restored.foods.single.liking, FoodLiking.refused);
    expect(restored.texture, MealTexture.lumpy);
    expect(restored.amountGrams, 40);
    expect(restored.hadReaction, isTrue);
    expect(restored.reactionNote, 'Rougeurs');
  });

  test('le bilan compte les essais, le dernier accueil et les réactions', () {
    final carrot = _byName('Carotte');
    final egg = _byName('Œuf (jaune et blanc)');
    final diversity = FoodDiversity(
      foods: ciqualFoods,
      events: [
        _meal('1', DateTime(2026, 12, 1), [
          MealFood(foodId: carrot.id, liking: FoodLiking.refused),
        ]),
        _meal('2', DateTime(2026, 12, 3), [
          MealFood(foodId: carrot.id),
          MealFood(foodId: egg.id, liking: FoodLiking.mixed),
        ], reaction: true),
      ],
    );
    final carrotStats = diversity[carrot.id]!;
    expect(diversity.tastedCount, 2);
    expect(carrotStats.count, 2);
    expect(carrotStats.lastLiking, FoodLiking.liked);
    expect(carrotStats.refused, 1);
    expect(carrotStats.lastTastedAt, DateTime(2026, 12, 3));
    expect(tastingSummary(carrotStats), contains('Goûté 2 fois'));
    expect(diversity[egg.id]!.hasReaction, isTrue);
    expect(tastingSummary(diversity[_byName('Kiwi').id]!), 'Jamais goûté');
  });

  test('les aliments personnalisés sont conservés et sauvegardés', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final repository = BabyRepository(preferences: preferences);
    await repository.init();
    await repository.addBaby(
      Baby(
        id: 'baby-1',
        name: 'Léa',
        gender: BabyGender.girl,
        birthDate: DateTime(2026, 6, 1),
      ),
    );
    final food = await repository.addCustomFood(
      name: 'Kasha',
      category: FoodCategory.starches,
      allergens: {Allergen.gluten},
    );
    await repository.saveEvent(
      _meal('m', DateTime(2026, 12, 2), [MealFood(foodId: food.id)]),
    );

    final restored = BabyRepository(preferences: preferences);
    await restored.init();
    expect(restored.foodById(food.id).name, 'Kasha');
    expect(restored.foods.length, ciqualFoods.length + 1);

    final backup = restored.parseBackupData(restored.exportJson());
    expect(backup.customFoods.single.allergens, {Allergen.gluten});
    expect(backup.events.single.foods.single.foodId, food.id);
  });

  test('la recherche ignore accents et majuscules', () {
    expect(normalizeFoodName('Épinard'), 'epinard');
    expect(normalizeFoodName('Œuf'), 'oeuf');
  });

  testWidgets('enregistre un repas avec aliments, texture et quantité', (
    tester,
  ) async {
    BabyEvent? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                saved = await Navigator.of(context).push<BabyEvent>(
                  MaterialPageRoute(
                    builder: (_) => const EventEditorPage(
                      babyId: 'baby-1',
                      type: BabyEventType.meal,
                    ),
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    // Sans aliment, le repas n'est pas enregistré.
    await tester.scrollUntilVisible(
      find.text('Valider et ouvrir le journal'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Valider et ouvrir le journal'));
    await tester.pumpAndSettle();
    expect(saved, isNull);
    expect(find.text('Choisissez au moins un aliment.'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Choisir des aliments'),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choisir des aliments'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'carot');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Carotte'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Valider (1)'));
    await tester.pumpAndSettle();

    expect(find.text('Carotte'), findsOneWidget);
    await tester.ensureVisible(find.text('Refusé'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Refusé'));
    await tester.ensureVisible(find.text('Écrasé'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Écrasé'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Valider et ouvrir le journal'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Valider et ouvrir le journal'));
    await tester.pumpAndSettle();

    final carrot = _byName('Carotte');
    expect(saved!.type, BabyEventType.meal);
    expect(saved!.foods.single.foodId, carrot.id);
    expect(saved!.foods.single.liking, FoodLiking.refused);
    expect(saved!.texture, MealTexture.mashed);
    expect(saved!.hadReaction, isFalse);
  });

  testWidgets('l’onglet Diversité affiche le compteur et filtre', (
    tester,
  ) async {
    final carrot = _byName('Carotte');
    List<String>? requested;
    await tester.pumpWidget(
      MaterialApp(
        home: DiversityPage(
          foods: ciqualFoods,
          events: [
            _meal('1', DateTime(2026, 12, 1), [MealFood(foodId: carrot.id)]),
          ],
          onAddMeal: (ids) => requested = ids,
          onCreateFood: () {},
        ),
      ),
    );
    expect(find.text('1 aliment goûté'), findsOneWidget);

    await tester.tap(find.text('Goûtés'));
    await tester.pumpAndSettle();
    expect(find.text('Carotte'), findsOneWidget);
    expect(find.text('Kiwi'), findsNothing);

    await tester.tap(find.text('Carotte'));
    await tester.pumpAndSettle();
    expect(find.text('Historique'), findsOneWidget);
    await tester.tap(find.text('Ajouter un repas avec cet aliment'));
    await tester.pumpAndSettle();
    expect(requested, [carrot.id]);
  });
}
