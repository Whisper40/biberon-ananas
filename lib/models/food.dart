import 'package:flutter/material.dart';

/// Catégories du catalogue de diversification.
enum FoodCategory {
  vegetables('Légumes', Icons.eco_rounded, Color(0xFFE1F2E8)),
  fruits('Fruits', Icons.apple_rounded, Color(0xFFFCE3E2)),
  starches('Féculents et céréales', Icons.grain_rounded, Color(0xFFFFEBCD)),
  legumes('Légumineuses', Icons.spa_rounded, Color(0xFFEFE6D8)),
  meats('Viandes', Icons.kebab_dining_rounded, Color(0xFFFFDAD4)),
  fish('Poissons et fruits de mer', Icons.set_meal_rounded, Color(0xFFE2F0FF)),
  eggs('Œufs', Icons.egg_rounded, Color(0xFFFFF4C7)),
  dairy('Produits laitiers', Icons.icecream_rounded, Color(0xFFF1EEFF)),
  nuts('Fruits à coque et graines', Icons.forest_rounded, Color(0xFFEDE0D4)),
  fats('Matières grasses', Icons.opacity_rounded, Color(0xFFFFF8DC)),
  herbs('Herbes et épices', Icons.local_florist_rounded, Color(0xFFE6F4D7)),
  other('Autres', Icons.restaurant_rounded, Color(0xFFEEEEEE));

  const FoodCategory(this.label, this.icon, this.tint);

  final String label;
  final IconData icon;
  final Color tint;

  static FoodCategory fromJson(Object? value) => FoodCategory.values.firstWhere(
    (c) => c.name == value,
    orElse: () => FoodCategory.other,
  );
}

/// Allergènes à déclaration obligatoire (règlement UE n° 1169/2011).
enum Allergen {
  gluten('Gluten'),
  crustaces('Crustacés'),
  oeufs('Œufs'),
  poissons('Poissons'),
  arachide('Arachide'),
  soja('Soja'),
  lait('Lait'),
  fruitsACoque('Fruits à coque'),
  celeri('Céleri'),
  moutarde('Moutarde'),
  sesame('Sésame'),
  lupin('Lupin'),
  mollusques('Mollusques');

  const Allergen(this.label);

  final String label;

  static Allergen? fromJson(Object? value) =>
      Allergen.values.where((a) => a.name == value).firstOrNull;
}

class Food {
  const Food({
    required this.id,
    required this.name,
    required this.category,
    this.ciqualName,
    this.allergens = const {},
  });

  final String id;
  final String name;
  final FoodCategory category;

  /// Libellé de la fiche Ciqual (ANSES) d'origine ; absent pour un aliment
  /// ajouté par l'utilisateur.
  final String? ciqualName;
  final Set<Allergen> allergens;

  bool get isCustom => ciqualName == null;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'category': category.name,
    'allergens': allergens.map((a) => a.name).toList(),
  };

  factory Food.fromJson(Map<String, dynamic> json) => Food(
    id: json['id'] as String,
    name: json['name'] as String,
    category: FoodCategory.fromJson(json['category']),
    allergens: {
      for (final raw in (json['allergens'] as List?) ?? const [])
        ?Allergen.fromJson(raw),
    },
  );
}
