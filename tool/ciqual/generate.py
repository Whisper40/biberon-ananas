"""Génère lib/data/food_catalog.dart à partir de la table Ciqual (ANSES).

Chaque aliment de foods.txt est rattaché à sa fiche Ciqual (code et libellé
officiel). Le script s'arrête si un libellé n'existe pas dans Ciqual.

Usage : python3 tool/ciqual/generate.py
"""

import json
import pathlib
import sys
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parents[2]
SEARCH_URL = 'https://ciqual.anses.fr/esearch/aliments/_search'
CATEGORIES = [
    'vegetables', 'fruits', 'starches', 'legumes', 'meats', 'fish', 'eggs',
    'dairy', 'nuts', 'fats', 'herbs',
]
ALLERGENS = {
    'gluten', 'crustaces', 'oeufs', 'poissons', 'arachide', 'soja', 'lait',
    'fruitsACoque', 'celeri', 'moutarde', 'sesame', 'lupin', 'mollusques',
}
PROCESSED = (
    'sec', 'sèche', 'séch', 'poudre', 'appertis', 'fumé', 'surgel', 'préemballé',
    'mariné', 'sirop', 'frit', 'pané', 'confit', 'jus', 'bio', 'salé', 'grillé',
)


def fetch_ciqual():
    body = json.dumps({
        'from': 0, 'size': 10000, 'query': {'match_all': {}},
        '_source': ['code', 'nomFr'],
    }).encode()
    request = urllib.request.Request(
        SEARCH_URL, body, {'Content-Type': 'application/json'})
    with urllib.request.urlopen(request) as response:
        hits = json.load(response)['hits']['hits']
    return sorted(
        ((h['_source']['code'], h['_source']['nomFr']) for h in hits),
        key=lambda item: int(item[0]),
    )


def find(foods, label):
    exact = [f for f in foods if f[1] == label]
    if exact:
        return exact[0]
    prefixed = [f for f in foods if f[1].startswith(label + ',')]
    # Préférer l'aliment frais (cru ou cuit simplement) au libellé le plus
    # court, plutôt qu'un produit séché, en conserve ou transformé.
    def score(food):
        label = food[1].lower()
        processed = any(w in label for w in PROCESSED)
        fresh = any(w in label for w in (' cru', ' crue', 'nature'))
        return (processed, not fresh, len(label))
    return min(prefixed, key=score) if prefixed else None


def dart(text):
    return "'" + text.replace('\\', '\\\\').replace("'", "\\'") + "'"


def main():
    foods = fetch_ciqual()
    lines = (ROOT / 'tool/ciqual/foods.txt').read_text(encoding='utf-8')
    entries, missing, seen = [], [], set()
    for raw in lines.splitlines():
        if not raw.strip() or raw.startswith('#'):
            continue
        category, name, label, allergens = (p.strip() for p in raw.split('|'))
        assert category in CATEGORIES, raw
        tags = [a for a in allergens.split(',') if a]
        assert all(a in ALLERGENS for a in tags), raw
        match = find(foods, label)
        if match is None:
            missing.append(label)
            continue
        food_id = 'ciqual_' + match[0]
        assert food_id not in seen, raw
        seen.add(food_id)
        entries.append((food_id, name, category, match[1], tags))
    if missing:
        sys.exit('Absents de Ciqual : ' + ', '.join(missing))

    out = [
        '// Fichier généré par tool/ciqual/generate.py : ne pas modifier.',
        '// Source : table de composition nutritionnelle Ciqual, ANSES',
        '// (https://ciqual.anses.fr), licence ouverte Etalab.',
        '',
        "import '../models/food.dart';",
        '',
        'const ciqualFoods = <Food>[',
    ]
    for food_id, name, category, label, tags in entries:
        allergen_list = ', '.join(f'Allergen.{a}' for a in tags)
        out.append(
            f'  Food(id: {dart(food_id)}, name: {dart(name)}, '
            f'category: FoodCategory.{category}, ciqualName: {dart(label)}'
            + (f', allergens: {{{allergen_list}}}' if tags else '') + '),')
    out.append('];')
    target = ROOT / 'lib/data/food_catalog.dart'
    target.parent.mkdir(exist_ok=True)
    target.write_text('\n'.join(out) + '\n', encoding='utf-8')
    print(f'{len(entries)} aliments écrits dans {target.relative_to(ROOT)}')


if __name__ == '__main__':
    main()
