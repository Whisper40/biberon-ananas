import 'package:flutter/material.dart';

import '../models/baby_event.dart';
import '../utils/labels.dart';
import '../widgets/event_style.dart';

class JournalPage extends StatefulWidget {
  const JournalPage({
    required this.events,
    required this.onEdit,
    required this.onDelete,
    this.foodName = _unknownFood,
    super.key,
  });

  /// Nom affiché d'un aliment à partir de son identifiant.
  final String Function(String foodId) foodName;

  final List<BabyEvent> events;
  final ValueChanged<BabyEvent> onEdit;
  final ValueChanged<BabyEvent> onDelete;

  @override
  State<JournalPage> createState() => _JournalPageState();
}

class _JournalPageState extends State<JournalPage> {
  BabyEventType? _filter;

  /// Période affichée, allongée à la demande.
  int _days = _step;
  static const _step = 30;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final firstDateTime = now.subtract(Duration(days: _days));
    final matching =
        widget.events
            .where(
              (event) =>
                  !event.startedAt.isAfter(now) &&
                  (_filter == null || event.type == _filter),
            )
            .toList()
          ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    final filtered = matching
        .where((event) => !event.startedAt.isBefore(firstDateTime))
        .toList();
    // Remonter jusqu'au prochain événement plus ancien, par tranches de 30 jours.
    final older = matching.elementAtOrNull(filtered.length);
    final showOlder = older == null
        ? null
        : TextButton.icon(
            onPressed: () => setState(
              () => _days =
                  (now.difference(older.startedAt).inDays ~/ _step + 1) * _step,
            ),
            icon: const Icon(Icons.history_rounded),
            label: const Text('Voir plus ancien'),
          );

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '$_days derniers jours',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _FilterChip(
                      label: 'Tout',
                      selected: _filter == null,
                      onSelected: () => setState(() => _filter = null),
                    ),
                    const SizedBox(width: 8),
                    for (final type in BabyEventType.values) ...[
                      _FilterChip(
                        label: type.label,
                        selected: _filter == type,
                        onSelected: () => setState(() => _filter = type),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? _EmptyJournal(
                  filter: _filter,
                  days: _days,
                  showOlder: showOlder,
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  itemCount: filtered.length + (showOlder == null ? 0 : 1),
                  separatorBuilder: (context, index) =>
                      index + 1 == filtered.length
                      ? const SizedBox(height: 12)
                      : _TimelineGap(
                          newerEvent: filtered[index],
                          olderEvent: filtered[index + 1],
                        ),
                  itemBuilder: (context, index) => index == filtered.length
                      ? showOlder
                      : _EventTile(
                          event: filtered[index],
                          foodName: widget.foodName,
                          onEdit: () => widget.onEdit(filtered[index]),
                          onDelete: () => widget.onDelete(filtered[index]),
                        ),
                ),
        ),
      ],
    );
  }
}

class _TimelineGap extends StatelessWidget {
  const _TimelineGap({required this.newerEvent, required this.olderEvent});

  final BabyEvent newerEvent;
  final BabyEvent olderEvent;

  @override
  Widget build(BuildContext context) {
    final elapsed = newerEvent.startedAt.difference(olderEvent.startedAt);
    return SizedBox(
      height: 54,
      child: Row(
        children: [
          SizedBox(
            width: 50,
            child: Center(
              child: Container(
                width: 2,
                height: 32,
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
          ),
          Icon(
            Icons.schedule_rounded,
            size: 16,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              '${_durationLabel(elapsed.inSeconds)} depuis ${dateTimeLabel(olderEvent.startedAt)}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) => FilterChip(
    label: Text(label),
    selected: selected,
    onSelected: (_) => onSelected(),
    showCheckmark: false,
  );
}

class _EventTile extends StatelessWidget {
  const _EventTile({
    required this.event,
    required this.foodName,
    required this.onEdit,
    required this.onDelete,
  });

  final BabyEvent event;
  final String Function(String foodId) foodName;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final details = switch (event.type) {
      BabyEventType.breastfeeding || BabyEventType.pumping =>
        '${event.breastSide?.label ?? 'Sein non précisé'} · ${_durationLabel(event.durationSeconds ?? 0)}',
      BabyEventType.bottle =>
        event.amountMl == null ? 'Quantité : N/A' : '${event.amountMl} mL',
      BabyEventType.diaper => event.diaperKind?.label ?? 'Couche',
      BabyEventType.meal => _mealDetails(event, foodName),
      BabyEventType.weight =>
        '${event.measurement?.toStringAsFixed(2).replaceAll('.', ',') ?? '—'} kg',
      BabyEventType.height =>
        '${event.measurement?.toStringAsFixed(0) ?? '—'} cm',
    };
    final style = eventStyle(event.type);
    return Card(
      key: ValueKey('journal-event-${event.id}'),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: style.tint,
              child: Icon(style.icon, color: const Color(0xFF49352F)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    event.type.label,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(details, style: Theme.of(context).textTheme.bodyMedium),
                  const SizedBox(height: 3),
                  Text(
                    dateTimeLabel(event.startedAt),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            PopupMenuButton<String>(
              tooltip: 'Actions sur l’événement',
              onSelected: (value) => value == 'edit' ? onEdit() : onDelete(),
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'edit',
                  child: ListTile(
                    leading: Icon(Icons.edit_outlined),
                    title: Text('Modifier'),
                  ),
                ),
                PopupMenuItem(
                  value: 'delete',
                  child: ListTile(
                    leading: Icon(Icons.delete_outline),
                    title: Text('Supprimer'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyJournal extends StatelessWidget {
  const _EmptyJournal({
    required this.filter,
    required this.days,
    required this.showOlder,
  });

  final BabyEventType? filter;
  final int days;
  final Widget? showOlder;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(36),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.event_note_rounded,
            size: 56,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 16),
          Text(
            'Aucun événement',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            filter == null
                ? 'Aucun événement enregistré au cours des $days derniers jours.'
                : 'Aucun événement « ${filter!.label.toLowerCase()} » au cours des $days derniers jours.',
            textAlign: TextAlign.center,
          ),
          if (showOlder != null) ...[const SizedBox(height: 12), showOlder!],
        ],
      ),
    ),
  );
}

String _durationLabel(int seconds) {
  final hours = seconds ~/ 3600;
  final minutes = (seconds ~/ 60) % 60;
  final remainder = seconds % 60;
  if (hours > 0) return '$hours h ${minutes.toString().padLeft(2, '0')} min';
  if (minutes > 0) return '$minutes min${remainder > 0 ? ' $remainder s' : ''}';
  return '$remainder s';
}

String _unknownFood(String foodId) => 'Aliment';

String _mealDetails(BabyEvent event, String Function(String) foodName) {
  final foods = event.foods
      .map((item) {
        final name = foodName(item.foodId);
        return item.liking == FoodLiking.liked
            ? name
            : '$name (${item.liking.label.toLowerCase()})';
      })
      .join(', ');
  final parts = [
    if (foods.isNotEmpty) foods,
    ?event.texture?.label,
    if (event.amountGrams != null) '${event.amountGrams} g',
  ];
  final details = parts.join(' · ');
  if (!event.hadReaction) return details;
  final note = event.reactionNote?.trim() ?? '';
  return '$details\n⚠ Réaction${note.isEmpty ? '' : ' : $note'}';
}
