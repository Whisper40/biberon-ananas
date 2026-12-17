import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../models/baby.dart';
import '../models/baby_event.dart';
import '../models/food.dart';
import '../services/baby_repository.dart';
import '../services/pumping_guide.dart';
import '../services/update_checker.dart';
import '../theme.dart';
import '../widgets/pineapple_mark.dart';
import 'baby_form_page.dart';
import 'diversity_page.dart';
import 'event_editor_page.dart';
import 'food_picker_page.dart';
import 'journal_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({
    required this.repository,
    required this.updateChannel,
    required this.onUpdateChannelChanged,
    this.pumpingGuide = const PumpingGuide(),
    super.key,
  });

  final PumpingGuide pumpingGuide;

  final BabyRepository repository;
  final UpdateChannel updateChannel;
  final ValueChanged<UpdateChannel> onUpdateChannelChanged;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _tab = 0;
  BabyEventType? _journalFilter;
  int _journalRevision = 0;
  bool _isBackupBusy = false;
  PumpingSession? _pumpingSession;

  @override
  void initState() {
    super.initState();
    _refreshPumpingSession();
  }

  Future<void> _refreshPumpingSession() async {
    final session = await widget.pumpingGuide.activeSession();
    if (mounted) setState(() => _pumpingSession = session);
  }

  Baby? get _activeBaby => widget.repository.activeBaby;

  Future<void> _saveBaby(Baby baby) async {
    await widget.repository.addBaby(baby);
    if (mounted) setState(() {});
  }

  Future<void> _addBaby() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => BabyFormPage(
          onSaved: (baby) async {
            await widget.repository.addBaby(baby);
            if (mounted) Navigator.of(context).pop();
          },
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<Food?> _createFood(BuildContext context) async {
    final input = await showCustomFoodDialog(context);
    if (input == null) return null;
    final food = await widget.repository.addCustomFood(
      name: input.name,
      category: input.category,
      allergens: input.allergens,
    );
    if (mounted) setState(() {});
    return food;
  }

  Future<void> _openEvent(
    BabyEventType type, {
    BabyEvent? event,
    List<String> foodIds = const [],
  }) async {
    final baby = _activeBaby;
    if (baby == null) return;
    final fromDiversity = _tab == 2;
    final result = await Navigator.of(context).push<BabyEvent>(
      MaterialPageRoute(
        builder: (_) => EventEditorPage(
          babyId: baby.id,
          type: type,
          event: event,
          pumpingGuide: widget.pumpingGuide,
          foods: widget.repository.foods,
          onCreateFood: _createFood,
          initialFoodIds: foodIds,
        ),
      ),
    );
    await _refreshPumpingSession();
    if (result == null || !mounted) return;
    await widget.repository.saveEvent(result);
    if (!mounted) return;
    setState(() {
      if (fromDiversity) return;
      _tab = 1;
      if (event == null) {
        _journalFilter = null;
        _journalRevision++;
      }
    });
  }

  Future<void> _deleteEvent(BabyEvent event) async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Supprimer cet événement ?'),
        content: const Text('Cette action est définitive.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Annuler'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (shouldDelete == true) {
      await widget.repository.deleteEvent(event.id);
      if (mounted) setState(() {});
    }
  }

  Future<void> _exportBackup() async {
    if (_isBackupBusy) return;
    setState(() => _isBackupBusy = true);
    try {
      final now = DateTime.now();
      String two(int value) => value.toString().padLeft(2, '0');
      final timestamp =
          '${now.year}${two(now.month)}${two(now.day)}_${two(now.hour)}${two(now.minute)}${two(now.second)}';
      final saved = await FilePicker.saveFile(
        dialogTitle: 'Exporter la sauvegarde Biberon Ananas',
        fileName: 'biberon_ananas_$timestamp.json',
        mimeType: 'application/json',
        type: FileType.custom,
        allowedExtensions: const ['json'],
        bytes: Uint8List.fromList(utf8.encode(widget.repository.exportJson())),
      );
      if (mounted && saved != null) {
        _showBackupMessage('Sauvegarde exportée.');
      }
    } catch (error) {
      if (mounted) _showBackupMessage('Export impossible : $error');
    } finally {
      if (mounted) setState(() => _isBackupBusy = false);
    }
  }

  Future<void> _restoreBackup() async {
    if (_isBackupBusy) return;
    setState(() => _isBackupBusy = true);
    try {
      final picked = await FilePicker.pickFile(
        dialogTitle: 'Choisir une sauvegarde Biberon Ananas',
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      if (picked == null || !mounted) return;
      final backup = widget.repository.parseBackupData(
        utf8.decode(await picked.readAsBytes()),
      );
      if (!mounted) return;

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          icon: const Icon(Icons.warning_amber_rounded),
          title: const Text('Remplacer les données actuelles ?'),
          content: Text(
            'Cette restauration va remplacer ${widget.repository.babies.length} profil(s) et ${widget.repository.events.length} événement(s) par ${backup.babies.length} profil(s) et ${backup.events.length} événement(s). Cette action est irréversible.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Restaurer'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;

      await widget.repository.restoreBackup(backup);
      if (!mounted) return;
      setState(() {
        _tab = 0;
        _journalFilter = null;
        _journalRevision++;
      });
      _showBackupMessage(
        '${backup.babies.length} profil(s) et ${backup.events.length} événement(s) restauré(s).',
      );
    } on FormatException catch (error) {
      if (mounted) _showBackupMessage('Sauvegarde invalide : ${error.message}');
    } catch (error) {
      if (mounted) _showBackupMessage('Restauration impossible : $error');
    } finally {
      if (mounted) setState(() => _isBackupBusy = false);
    }
  }

  void _showBackupMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _selectMenuItem(String? value) async {
    if (value == null) return;
    if (value.startsWith('baby:')) {
      await widget.repository.setActiveBaby(value.substring(5));
      if (mounted) setState(() => _journalRevision++);
    } else if (value == 'add-baby') {
      await _addBaby();
    } else if (value == 'export-backup') {
      await _exportBackup();
    } else if (value == 'restore-backup') {
      await _restoreBackup();
    } else if (value.startsWith('channel:')) {
      final channel = UpdateChannel.values.firstWhere(
        (candidate) => candidate.name == value.substring(8),
      );
      widget.onUpdateChannelChanged(channel);
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final baby = _activeBaby;
    if (baby == null) {
      return BabyFormPage(onboarding: true, onSaved: _saveBaby);
    }
    final events = widget.repository.eventsForBaby(baby.id);
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: _tab == 0 ? 84 : kToolbarHeight,
        titleSpacing: 20,
        title: _tab == 0
            ? TodayHeader(baby: baby)
            : Text(_tab == 1 ? 'Journal' : 'Diversité'),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Enfants et préférences',
            onSelected: _selectMenuItem,
            icon: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(Icons.person_outline_rounded),
            ),
            itemBuilder: (context) => [
              for (final child in widget.repository.babies)
                PopupMenuItem<String>(
                  value: 'baby:${child.id}',
                  child: Row(
                    children: [
                      Icon(
                        child.id == baby.id
                            ? Icons.radio_button_checked_rounded
                            : Icons.radio_button_off_rounded,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Text(child.name),
                    ],
                  ),
                ),
              const PopupMenuDivider(),
              const PopupMenuItem<String>(
                value: 'add-baby',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.person_add_alt_1_rounded),
                  title: Text('Ajouter un enfant'),
                ),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem<String>(
                value: 'export-backup',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.save_alt_rounded),
                  title: Text('Exporter mes données'),
                ),
              ),
              const PopupMenuItem<String>(
                value: 'restore-backup',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.settings_backup_restore_rounded),
                  title: Text('Restaurer une sauvegarde'),
                ),
              ),
              const PopupMenuDivider(),
              for (final channel in UpdateChannel.values)
                PopupMenuItem<String>(
                  value: 'channel:${channel.name}',
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      channel == widget.updateChannel
                          ? Icons.check_circle_rounded
                          : Icons.circle_outlined,
                    ),
                    title: Text('Mises à jour ${channel.label}'),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: Column(
        children: [
          if (_pumpingSession != null &&
              (_pumpingSession!.babyId == null ||
                  _pumpingSession!.babyId == baby.id))
            ActivePumpingBanner(
              session: _pumpingSession!,
              onTap: () => _openEvent(BabyEventType.pumping),
            ),
          Expanded(
            child: IndexedStack(
              index: _tab,
              children: [
                TodayPage(
                  baby: baby,
                  events: events,
                  onAddEvent: (type) => _openEvent(type),
                  onOpenJournal: () => setState(() => _tab = 1),
                  onOpenDiversity: () => setState(() => _tab = 2),
                  foodName: (id) => widget.repository.foodById(id).name,
                ),
                JournalPage(
                  key: ValueKey(
                    '${baby.id}-${_journalFilter?.name}-$_journalRevision',
                  ),
                  events: events,
                  initialFilter: _journalFilter,
                  onEdit: (event) => _openEvent(event.type, event: event),
                  onDelete: _deleteEvent,
                  foodName: (id) => widget.repository.foodById(id).name,
                ),
                DiversityPage(
                  key: ValueKey('diversity-${baby.id}'),
                  foods: widget.repository.foods,
                  events: events,
                  onAddMeal: (foodIds) =>
                      _openEvent(BabyEventType.meal, foodIds: foodIds),
                  onCreateFood: () => _createFood(context),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (index) => setState(() => _tab = index),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'Aujourd’hui',
            ),
            NavigationDestination(
              icon: Icon(Icons.auto_stories_outlined),
              selectedIcon: Icon(Icons.auto_stories_rounded),
              label: 'Journal',
            ),
            NavigationDestination(
              icon: Icon(Icons.restaurant_menu_outlined),
              selectedIcon: Icon(Icons.restaurant_menu_rounded),
              label: 'Diversité',
            ),
          ],
        ),
      ),
    );
  }
}

class TodayPage extends StatefulWidget {
  const TodayPage({
    required this.baby,
    required this.events,
    required this.onAddEvent,
    required this.onOpenJournal,
    required this.onOpenDiversity,
    required this.foodName,
    super.key,
  });

  final Baby baby;
  final List<BabyEvent> events;
  final ValueChanged<BabyEventType> onAddEvent;
  final VoidCallback onOpenJournal;
  final VoidCallback onOpenDiversity;
  final String Function(String foodId) foodName;

  @override
  State<TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends State<TodayPage> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(
      const Duration(seconds: 30),
      (_) => mounted ? setState(() {}) : null,
    );
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  static bool _isFeed(BabyEvent event) =>
      event.type == BabyEventType.breastfeeding ||
      event.type == BabyEventType.bottle;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final events = widget.events;
    final todayEvents = events
        .where((event) => _sameDay(event.startedAt, now))
        .toList();
    int countToday(bool Function(BabyEvent) test) =>
        todayEvents.where(test).length;
    final lastFeed = events.where(_isFeed).firstOrNull;
    final meals = events.where((e) => e.type == BabyEventType.meal).toList();
    final tastedFoods = {
      for (final meal in meals)
        for (final food in meal.foods) food.foodId,
    };
    final lastFoodId = meals.firstOrNull?.foods.firstOrNull?.foodId;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        _LastFeedCard(lastFeed: lastFeed, now: now),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _SummaryCard(
                value: '${countToday(_isFeed)}',
                label: 'repas',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _SummaryCard(
                value: '${countToday((e) => e.type == BabyEventType.diaper)}',
                label: 'couches',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _SummaryCard(
                value: '${countToday((e) => e.type == BabyEventType.pumping)}',
                label: 'tirages',
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Ajouter', style: Theme.of(context).textTheme.titleLarge),
            TextButton(
              onPressed: widget.onOpenJournal,
              child: const Text('Voir le journal'),
            ),
          ],
        ),
        const SizedBox(height: 4),
        GridView.builder(
          itemCount: BabyEventType.values.length,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            mainAxisExtent: 96,
          ),
          itemBuilder: (context, index) {
            final type = BabyEventType.values[index];
            return _EventActionCard(
              type: type,
              onTap: () => widget.onAddEvent(type),
            );
          },
        ),
        const SizedBox(height: 16),
        Material(
          color: const Color(0xFFE6F4D7),
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onOpenDiversity,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
              child: Row(
                children: [
                  const Icon(
                    Icons.restaurant_menu_rounded,
                    color: AnanasColors.leafDark,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Diversification',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          tastedFoods.isEmpty
                              ? 'Aucun aliment goûté pour l’instant'
                              : '${tastedFoods.length} aliment${tastedFoods.length == 1 ? '' : 's'} goûté${tastedFoods.length == 1 ? '' : 's'}${lastFoodId == null ? '' : ' · dernier : ${widget.foodName(lastFoodId).toLowerCase()}'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AnanasColors.leafDark,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// En-tête de l'écran Aujourd'hui : ananas, date et salutation.
class TodayHeader extends StatelessWidget {
  const TodayHeader({required this.baby, super.key});

  final Baby baby;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Row(
      children: [
        const PineappleMark(),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${_weekdays[now.weekday - 1]} ${now.day} ${_months[now.month - 1]} · ${_ageLabel(baby.birthDate, now)}',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AnanasColors.inkMuted,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                'Bonjour, ${baby.name}',
                style: Theme.of(context).textTheme.headlineSmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LastFeedCard extends StatelessWidget {
  const _LastFeedCard({required this.lastFeed, required this.now});

  final BabyEvent? lastFeed;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final feed = lastFeed;
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              feed == null ? 'Dernier repas' : 'Dernier repas il y a',
              style: theme.textTheme.titleSmall?.copyWith(
                color: AnanasColors.inkMuted,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              feed == null
                  ? '—'
                  : _elapsedLabel(now.difference(feed.startedAt)),
              style: theme.textTheme.displayMedium?.copyWith(
                color: AnanasColors.ink,
                height: 1.1,
              ),
            ),
            const SizedBox(height: 6),
            if (feed == null)
              const Text('Aucun repas enregistré pour l’instant.')
            else
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _eventStyle(feed.type).tint,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      _feedLabel(feed),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  Text(_whenLabel(feed.startedAt, now)),
                ],
              ),
          ],
        ),
      ),
    );
  }

  static String _feedLabel(BabyEvent feed) => switch (feed.type) {
    BabyEventType.bottle when feed.amountMl != null =>
      'Biberon ${feed.amountMl} ml',
    BabyEventType.breastfeeding when feed.breastSide != null =>
      'Allaitement · ${feed.breastSide == BreastSide.both ? 'les deux seins' : 'sein ${feed.breastSide!.label.toLowerCase()}'}',
    _ => feed.type.label,
  };
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Card(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: Theme.of(context).textTheme.headlineMedium),
          Text(
            '$label aujourd’hui',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AnanasColors.inkMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    ),
  );
}

class _EventActionCard extends StatelessWidget {
  const _EventActionCard({required this.type, required this.onTap});

  final BabyEventType type;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = _eventStyle(type);
    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 10),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: style.tint,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(style.icon, color: AnanasColors.ink, size: 22),
              ),
              const SizedBox(height: 6),
              Text(
                type == BabyEventType.pumping ? 'Tirage' : type.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

({IconData icon, Color tint}) _eventStyle(BabyEventType type) => switch (type) {
  BabyEventType.breastfeeding => (
    icon: Icons.child_care_rounded,
    tint: const Color(0xFFFCE3E2),
  ),
  BabyEventType.bottle => (
    icon: Icons.local_drink_rounded,
    tint: const Color(0xFFE2F0FF),
  ),
  BabyEventType.pumping => (
    icon: Icons.water_drop_rounded,
    tint: const Color(0xFFE8E2FF),
  ),
  BabyEventType.diaper => (
    icon: Icons.baby_changing_station_rounded,
    tint: const Color(0xFFFFF4C7),
  ),
  BabyEventType.meal => (
    icon: Icons.restaurant_rounded,
    tint: const Color(0xFFE6F4D7),
  ),
  BabyEventType.weight => (
    icon: Icons.monitor_weight_rounded,
    tint: const Color(0xFFFFEBCD),
  ),
  BabyEventType.height => (
    icon: Icons.height_rounded,
    tint: const Color(0xFFE1F2E8),
  ),
};

const _weekdays = [
  'Lundi',
  'Mardi',
  'Mercredi',
  'Jeudi',
  'Vendredi',
  'Samedi',
  'Dimanche',
];
const _months = [
  'janvier',
  'février',
  'mars',
  'avril',
  'mai',
  'juin',
  'juillet',
  'août',
  'septembre',
  'octobre',
  'novembre',
  'décembre',
];

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String _two(int value) => value.toString().padLeft(2, '0');

String _timeLabel(DateTime date) => '${_two(date.hour)}:${_two(date.minute)}';

String _whenLabel(DateTime date, DateTime now) {
  if (_sameDay(date, now)) return 'à ${_timeLabel(date)}';
  if (_sameDay(date, now.subtract(const Duration(days: 1)))) {
    return 'hier à ${_timeLabel(date)}';
  }
  return 'le ${_two(date.day)}/${_two(date.month)} à ${_timeLabel(date)}';
}

String _elapsedLabel(Duration elapsed) {
  if (elapsed.isNegative || elapsed.inMinutes < 1) return 'à l’instant';
  if (elapsed.inHours < 1) return '${elapsed.inMinutes} min';
  if (elapsed.inDays < 1) {
    return '${elapsed.inHours} h ${_two(elapsed.inMinutes % 60)}';
  }
  return '${elapsed.inDays} j ${elapsed.inHours % 24} h';
}

String _ageLabel(DateTime birth, DateTime now) {
  final months =
      (now.year - birth.year) * 12 +
      now.month -
      birth.month -
      (now.day < birth.day ? 1 : 0);
  if (months <= 0) {
    final days = now.difference(birth).inDays;
    return '${days < 0 ? 0 : days} jour${days == 1 ? '' : 's'}';
  }
  final years = months ~/ 12;
  final remainingMonths = months % 12;
  if (years == 0) return '$months mois';
  if (remainingMonths == 0) return '$years an${years == 1 ? '' : 's'}';
  return '$years an${years == 1 ? '' : 's'} et $remainingMonths mois';
}

/// Rappel du tirage guidé en cours, visible partout dans l'application.
class ActivePumpingBanner extends StatefulWidget {
  const ActivePumpingBanner({
    required this.session,
    required this.onTap,
    super.key,
  });

  final PumpingSession session;
  final VoidCallback onTap;

  @override
  State<ActivePumpingBanner> createState() => _ActivePumpingBannerState();
}

class _ActivePumpingBannerState extends State<ActivePumpingBanner> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(
      const Duration(seconds: 1),
      (_) => mounted ? setState(() {}) : null,
    );
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final progress = PumpingProgress(
      PumpingPlan.forStart(widget.session.startedAt),
      widget.session.startedAt,
      DateTime.now(),
    );
    final remaining = progress.remainingInPhase;
    String clock(Duration value) {
      final seconds = (value.inMilliseconds / 1000).ceil();
      return '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
    }

    final done = progress.phase == PumpingPhase.done;
    final title = switch (progress.phase) {
      PumpingPhase.preparation => 'Préparation au tirage',
      PumpingPhase.pumping => 'Tirage en cours',
      PumpingPhase.done => 'Tirage terminé',
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
      child: Material(
        color: AnanasColors.leafSoft,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Row(
              children: [
                Icon(
                  done ? Icons.check_circle_rounded : Icons.timer_outlined,
                  color: AnanasColors.leaf,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      if (done)
                        const Text('Touchez pour valider la séance')
                      else
                        ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: LinearProgressIndicator(
                            value: progress.phaseFraction
                                .clamp(0, 1)
                                .toDouble(),
                            minHeight: 6,
                            color: AnanasColors.leaf,
                            backgroundColor: AnanasColors.leafTrack,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                if (done)
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AnanasColors.leafDark,
                  )
                else
                  Text(
                    clock(remaining),
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: AnanasColors.leafDark,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
