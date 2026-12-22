import 'package:flutter/material.dart';

import '../models/baby_event.dart';
import '../models/food.dart';
import '../services/food_diversity.dart';
import '../utils/labels.dart';
import 'food_picker_page.dart';

enum DiversityFilter {
  all('Tous'),
  tasted('Goûtés'),
  toDiscover('À découvrir'),
  allergens('Allergènes'),
  reactions('Réactions');

  const DiversityFilter(this.label);

  final String label;
}

/// Onglet « Diversité » : aliments goûtés par catégorie et allergènes.
class DiversityPage extends StatefulWidget {
  const DiversityPage({
    required this.foods,
    required this.events,
    required this.onAddMeal,
    required this.onCreateFood,
    this.onEditFood,
    this.onDeleteFood,
    super.key,
  });

  final List<Food> foods;
  final List<BabyEvent> events;
  final ValueChanged<List<String>> onAddMeal;
  final VoidCallback onCreateFood;

  /// Correction et suppression d'un aliment créé par l'utilisateur.
  final ValueChanged<Food>? onEditFood;
  final ValueChanged<Food>? onDeleteFood;

  @override
  State<DiversityPage> createState() => _DiversityPageState();
}

class _DiversityPageState extends State<DiversityPage> {
  DiversityFilter _filter = DiversityFilter.all;
  String _query = '';

  bool _matches(FoodTasting tasting) {
    final query = normalizeFoodName(_query);
    if (query.isNotEmpty &&
        !normalizeFoodName(tasting.food.name).contains(query)) {
      return false;
    }
    return switch (_filter) {
      DiversityFilter.all => true,
      DiversityFilter.tasted => tasting.tasted,
      DiversityFilter.toDiscover => !tasting.tasted,
      DiversityFilter.allergens => tasting.food.allergens.isNotEmpty,
      DiversityFilter.reactions => tasting.hasReaction,
    };
  }

  @override
  Widget build(BuildContext context) {
    final diversity = FoodDiversity(foods: widget.foods, events: widget.events);
    final narrowed = _filter != DiversityFilter.all || _query.isNotEmpty;
    final sections = [
      for (final category in FoodCategory.values)
        (category, diversity.inCategory(category)),
    ].where((section) => section.$2.isNotEmpty).toList();
    final anyVisible = sections.any((s) => s.$2.any(_matches));

    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 96),
        children: [
          _DiversityHeader(diversity: diversity),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search_rounded),
                    hintText: 'Rechercher un aliment',
                  ),
                  onChanged: (value) => setState(() => _query = value),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: 'Créer un aliment',
                onPressed: widget.onCreateFood,
                icon: const Icon(Icons.playlist_add_rounded),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final filter in DiversityFilter.values) ...[
                  FilterChip(
                    label: Text(filter.label),
                    selected: _filter == filter,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _filter = filter),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          for (final (category, tastings) in sections)
            if (tastings.any(_matches))
              _CategoryCard(
                key: ValueKey('category-${category.name}-$narrowed'),
                category: category,
                tastings: tastings,
                visible: tastings.where(_matches).toList(),
                initiallyExpanded: narrowed,
                onOpen: _openFood,
              ),
          if (!anyVisible)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: Text('Aucun aliment ne correspond.')),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'diversity-add-meal',
        onPressed: () => widget.onAddMeal(const []),
        icon: const Icon(Icons.restaurant_rounded),
        label: const Text('Nouveau repas'),
      ),
    );
  }

  VoidCallback? _sheetAction(
    BuildContext sheetContext,
    Food food,
    ValueChanged<Food>? action,
  ) => action == null || !food.isCustom
      ? null
      : () {
          Navigator.pop(sheetContext);
          action(food);
        };

  void _openFood(FoodTasting tasting) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => _FoodSheet(
      tasting: tasting,
      onAddMeal: () {
        Navigator.pop(sheetContext);
        widget.onAddMeal([tasting.food.id]);
      },
      onEdit: _sheetAction(sheetContext, tasting.food, widget.onEditFood),
      onDelete: _sheetAction(sheetContext, tasting.food, widget.onDeleteFood),
    ),
  );
}

class _DiversityHeader extends StatelessWidget {
  const _DiversityHeader({required this.diversity});

  final FoodDiversity diversity;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final allergens = {for (final t in diversity.all) ...t.food.allergens};
    final introduced = {
      for (final t in diversity.all.where((t) => t.tasted)) ...t.food.allergens,
    };
    final reactions = diversity.all.where((t) => t.hasReaction).length;
    final tasted = diversity.tastedCount;
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [theme.colorScheme.primaryContainer, const Color(0xFFE6F4D7)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$tasted aliment${tasted > 1 ? 's' : ''} goûté${tasted > 1 ? 's' : ''}',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text('sur ${diversity.total} aliments du catalogue'),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: diversity.total == 0 ? 0 : tasted / diversity.total,
              minHeight: 10,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Allergènes introduits : ${introduced.length}/${allergens.length}'
            '${reactions > 0 ? ' · $reactions aliment${reactions > 1 ? 's' : ''} avec réaction' : ''}',
            style: theme.textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({
    required this.category,
    required this.tastings,
    required this.visible,
    required this.initiallyExpanded,
    required this.onOpen,
    super.key,
  });

  final FoodCategory category;
  final List<FoodTasting> tastings;
  final List<FoodTasting> visible;
  final bool initiallyExpanded;
  final ValueChanged<FoodTasting> onOpen;

  @override
  Widget build(BuildContext context) {
    final tasted = tastings.where((t) => t.tasted).length;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: ExpansionTile(
        initiallyExpanded: initiallyExpanded,
        shape: const Border(),
        leading: CircleAvatar(
          backgroundColor: category.tint,
          child: Icon(category.icon, color: const Color(0xFF49352F)),
        ),
        title: Text(
          category.label,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: tasted / tastings.length,
                    minHeight: 6,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text('$tasted/${tastings.length}'),
            ],
          ),
        ),
        children: [
          for (final tasting in visible)
            _FoodTile(tasting: tasting, onTap: () => onOpen(tasting)),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

class _FoodTile extends StatelessWidget {
  const _FoodTile({required this.tasting, required this.onTap});

  final FoodTasting tasting;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final food = tasting.food;
    return ListTile(
      key: ValueKey('food-${food.id}'),
      onTap: onTap,
      leading: Icon(
        tasting.tasted
            ? Icons.check_circle_rounded
            : Icons.radio_button_unchecked_rounded,
        color: tasting.tasted ? const Color(0xFF3F8F5B) : scheme.outline,
      ),
      title: Text(food.name),
      subtitle: Text(tastingSummary(tasting)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (tasting.hasReaction)
            Tooltip(
              message: 'Réaction observée',
              child: Icon(Icons.warning_amber_rounded, color: scheme.error),
            ),
          if (food.allergens.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: _AllergenBadge(allergens: food.allergens),
            ),
        ],
      ),
    );
  }
}

class _AllergenBadge extends StatelessWidget {
  const _AllergenBadge({required this.allergens});

  final Set<Allergen> allergens;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Allergène : ${allergens.map((a) => a.label).join(', ')}',
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFFFFE0B2),
        borderRadius: BorderRadius.circular(10),
      ),
      child: const Text(
        'Allergène',
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
      ),
    ),
  );
}

class _FoodSheet extends StatelessWidget {
  const _FoodSheet({
    required this.tasting,
    required this.onAddMeal,
    this.onEdit,
    this.onDelete,
  });

  final FoodTasting tasting;
  final VoidCallback onAddMeal;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final food = tasting.food;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.92,
      builder: (context, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: food.category.tint,
                child: Icon(food.category.icon, color: const Color(0xFF49352F)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      food.name,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(food.category.label),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (food.allergens.isNotEmpty) ...[
            Wrap(
              spacing: 6,
              children: [
                for (final allergen in food.allergens)
                  Chip(
                    avatar: const Icon(Icons.info_outline_rounded, size: 18),
                    label: Text('Allergène : ${allergen.label}'),
                  ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          Text(tastingSummary(tasting), style: theme.textTheme.bodyLarge),
          if (tasting.tasted) ...[
            const SizedBox(height: 4),
            Text(
              'Aimé ${tasting.liked} · Mitigé ${tasting.mixed} · Refusé ${tasting.refused}',
            ),
            if (tasting.refused > 0 && tasting.liked == 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Un aliment refusé peut être reproposé : il faut souvent plusieurs essais avant qu’il soit accepté.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onAddMeal,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Ajouter un repas avec cet aliment'),
          ),
          if (onEdit != null || onDelete != null) ...[
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              children: [
                if (onEdit != null)
                  TextButton.icon(
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Modifier l’aliment'),
                  ),
                if (onDelete != null)
                  TextButton.icon(
                    onPressed: onDelete,
                    icon: const Icon(Icons.delete_outline_rounded),
                    label: const Text('Supprimer l’aliment'),
                  ),
              ],
            ),
          ],
          if (tasting.tasted) ...[
            const SizedBox(height: 20),
            Text(
              'Historique',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            for (final meal in tasting.meals)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(_likingIcon(_likingIn(meal))),
                title: Text(
                  '${dateLabel(meal.startedAt)} · ${_likingIn(meal).label}',
                ),
                subtitle: Text(
                  [
                    ?meal.texture?.label,
                    if (meal.amountGrams != null) '${meal.amountGrams} g',
                    if (meal.hadReaction)
                      'Réaction${(meal.reactionNote ?? '').isEmpty ? '' : ' : ${meal.reactionNote}'}',
                  ].join(' · '),
                ),
              ),
          ],
          if (food.ciqualName != null) ...[
            const SizedBox(height: 16),
            Text(
              'Source : Ciqual (ANSES), « ${food.ciqualName} »',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }

  FoodLiking _likingIn(BabyEvent meal) =>
      meal.foods.firstWhere((f) => f.foodId == tasting.food.id).liking;
}

IconData _likingIcon(FoodLiking liking) => switch (liking) {
  FoodLiking.liked => Icons.sentiment_very_satisfied_rounded,
  FoodLiking.mixed => Icons.sentiment_neutral_rounded,
  FoodLiking.refused => Icons.sentiment_dissatisfied_rounded,
};

/// Résumé d'un aliment : nombre d'essais, dernière fois et accueil.
String tastingSummary(FoodTasting tasting) {
  if (!tasting.tasted) return 'Jamais goûté';
  final times = tasting.count == 1 ? '1 fois' : '${tasting.count} fois';
  return 'Goûté $times · dernière fois le ${dateLabel(tasting.lastTastedAt!)}'
      ' · ${tasting.lastLiking!.label}';
}
