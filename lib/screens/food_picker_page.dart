import 'package:flutter/material.dart';

import '../models/food.dart';

/// Crée un aliment personnalisé et le renvoie (null si annulé).
typedef CreateFood = Future<Food?> Function(BuildContext context);

/// Choix des aliments d'un repas dans le catalogue Ciqual et personnalisé.
class FoodPickerPage extends StatefulWidget {
  const FoodPickerPage({
    required this.foods,
    required this.selected,
    this.onCreateFood,
    super.key,
  });

  final List<Food> foods;
  final Set<String> selected;
  final CreateFood? onCreateFood;

  @override
  State<FoodPickerPage> createState() => _FoodPickerPageState();
}

class _FoodPickerPageState extends State<FoodPickerPage> {
  late final Set<String> _selected = {...widget.selected};
  late final List<Food> _foods = [...widget.foods];
  String _query = '';

  Future<void> _create() async {
    final food = await widget.onCreateFood!(context);
    if (food == null || !mounted) return;
    setState(() {
      _foods.add(food);
      _selected.add(food.id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final query = normalizeFoodName(_query);
    final visible = _foods
        .where((food) => normalizeFoodName(food.name).contains(query))
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Choisir les aliments'),
        actions: [
          if (widget.onCreateFood != null)
            IconButton(
              tooltip: 'Créer un aliment',
              onPressed: _create,
              icon: const Icon(Icons.add_rounded),
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              autofocus: false,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search_rounded),
                hintText: 'Rechercher un aliment',
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                for (final category in FoodCategory.values)
                  ..._section(
                    context,
                    category,
                    visible.where((f) => f.category == category).toList(),
                  ),
                if (visible.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      children: [
                        const Text('Aucun aliment trouvé.'),
                        if (widget.onCreateFood != null) ...[
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: _create,
                            icon: const Icon(Icons.add_rounded),
                            label: const Text('Créer un aliment'),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).pop(_selected),
        icon: const Icon(Icons.check_rounded),
        label: Text(
          _selected.isEmpty ? 'Valider' : 'Valider (${_selected.length})',
        ),
      ),
    );
  }

  List<Widget> _section(
    BuildContext context,
    FoodCategory category,
    List<Food> foods,
  ) {
    if (foods.isEmpty) return const [];
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Row(
          children: [
            Icon(category.icon, size: 18),
            const SizedBox(width: 8),
            Text(
              category.label,
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
      for (final food in foods)
        CheckboxListTile(
          key: ValueKey('pick-${food.id}'),
          value: _selected.contains(food.id),
          title: Text(food.name),
          subtitle: food.allergens.isEmpty
              ? null
              : Text(
                  'Allergène : ${food.allergens.map((a) => a.label).join(', ')}',
                ),
          onChanged: (checked) => setState(
            () => checked == true
                ? _selected.add(food.id)
                : _selected.remove(food.id),
          ),
        ),
    ];
  }
}

/// Nom sans accents ni majuscules, pour la recherche.
String normalizeFoodName(String value) {
  const accents = {
    'à': 'a',
    'â': 'a',
    'ä': 'a',
    'é': 'e',
    'è': 'e',
    'ê': 'e',
    'ë': 'e',
    'î': 'i',
    'ï': 'i',
    'ô': 'o',
    'ö': 'o',
    'ù': 'u',
    'û': 'u',
    'ü': 'u',
    'ç': 'c',
    'œ': 'oe',
    'æ': 'ae',
    'ÿ': 'y',
  };
  final lower = value.toLowerCase().trim();
  final buffer = StringBuffer();
  for (final char in lower.split('')) {
    buffer.write(accents[char] ?? char);
  }
  return buffer.toString();
}

typedef CustomFoodInput = ({
  String name,
  FoodCategory category,
  Set<Allergen> allergens,
});

/// Formulaire d'un aliment absent du catalogue : création, ou modification de
/// [food].
Future<CustomFoodInput?> showCustomFoodDialog(
  BuildContext context, {
  Food? food,
}) => showDialog<CustomFoodInput>(
  context: context,
  builder: (_) => _CustomFoodDialog(food: food),
);

class _CustomFoodDialog extends StatefulWidget {
  const _CustomFoodDialog({this.food});

  final Food? food;

  @override
  State<_CustomFoodDialog> createState() => _CustomFoodDialogState();
}

class _CustomFoodDialogState extends State<_CustomFoodDialog> {
  late final _controller = TextEditingController(text: widget.food?.name);
  late var _category = widget.food?.category ?? FoodCategory.vegetables;
  late final _allergens = <Allergen>{...?widget.food?.allergens};

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.food == null ? 'Nouvel aliment' : 'Modifier l’aliment'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _controller,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Nom'),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<FoodCategory>(
            initialValue: _category,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Catégorie'),
            items: [
              for (final value in FoodCategory.values)
                DropdownMenuItem(value: value, child: Text(value.label)),
            ],
            onChanged: (value) =>
                setState(() => _category = value ?? _category),
          ),
          const SizedBox(height: 16),
          const Text('Allergènes'),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final allergen in Allergen.values)
                FilterChip(
                  label: Text(allergen.label),
                  selected: _allergens.contains(allergen),
                  onSelected: (on) => setState(
                    () => on
                        ? _allergens.add(allergen)
                        : _allergens.remove(allergen),
                  ),
                ),
            ],
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Annuler'),
      ),
      FilledButton(
        onPressed: () {
          final name = _controller.text.trim();
          if (name.isEmpty) return;
          Navigator.pop<CustomFoodInput>(context, (
            name: name,
            category: _category,
            allergens: {..._allergens},
          ));
        },
        child: Text(widget.food == null ? 'Ajouter' : 'Enregistrer'),
      ),
    ],
  );
}
