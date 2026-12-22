import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/food_catalog.dart';
import '../models/baby_event.dart';
import '../models/food.dart';
import '../services/feeding_timer.dart';
import '../services/pumping_guide.dart';
import '../theme.dart';
import '../utils/labels.dart';
import '../widgets/ambient_noise_line.dart';
import 'food_picker_page.dart';

class EventEditorPage extends StatefulWidget {
  const EventEditorPage({
    required this.babyId,
    required this.type,
    this.event,
    this.pumpingGuide = const PumpingGuide(),
    this.feedingTimer = const FeedingTimer(),
    this.pumpingPlanFor = PumpingPlan.forStart,
    this.foods = ciqualFoods,
    this.onCreateFood,
    this.initialFoodIds = const [],
    super.key,
  });

  /// Repas : catalogue proposé, création d'aliment et aliments pré-cochés.
  final List<Food> foods;
  final CreateFood? onCreateFood;
  final List<String> initialFoodIds;

  final String babyId;
  final BabyEventType type;
  final BabyEvent? event;
  final PumpingGuide pumpingGuide;
  final FeedingTimer feedingTimer;

  /// Déroulé du tirage selon l'heure de lancement (plus court la nuit).
  final PumpingPlan Function(DateTime startedAt) pumpingPlanFor;

  @override
  State<EventEditorPage> createState() => _EventEditorPageState();
}

class _EventEditorPageState extends State<EventEditorPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _measurementController;
  late DateTime _startedAt;
  late BreastSide _side;
  late int? _amountMl;
  late DiaperKind _diaperKind;
  late int _durationSeconds;
  late List<Food> _foods;
  late List<MealFood> _mealFoods;
  late MealTexture _texture;
  late int? _amountGrams;
  late bool _hadReaction;
  late final TextEditingController _reactionController;
  int _durationBase = 0;

  /// Heure du dernier démarrage du minuteur d'allaitement. On compte à partir
  /// de l'heure, qui avance même quand le téléphone est en veille.
  DateTime? _runningSince;
  Timer? _ticker;
  bool _running = false;
  bool _saving = false;
  bool _startedAtChosen = false;
  DateTime? _guidedStart;
  DateTime? _guidedStoppedAt;

  /// Déroulé de la séance guidée en cours (durée éventuellement ajustée).
  PumpingPlan? _guidedPlan;

  /// Durée de tirage choisie avant de démarrer (null : durée par défaut).
  Duration? _chosenPumping;

  /// La séance mémorisée (tirage ou allaitement) appartient à cet écran : à
  /// oublier une fois l'événement validé ou la séance abandonnée.
  bool _sessionOwned = false;

  bool get _isGuided => widget.type == BabyEventType.pumping;
  bool get _isNew => widget.event == null;

  /// Un tirage déjà enregistré se corrige à la main : on ne relance pas de
  /// séance guidée par-dessus.
  bool get _hasTimer => _isNew || !_isGuided;
  PumpingProgress? get _progress => _guidedStart == null
      ? null
      : PumpingProgress(
          _guidedPlan ?? widget.pumpingPlanFor(_guidedStart!),
          _guidedStart!,
          _guidedStoppedAt ?? DateTime.now(),
        );

  /// Durée de tirage affichée avant de démarrer.
  Duration get _plannedPumping =>
      _chosenPumping ?? widget.pumpingPlanFor(DateTime.now()).pumping;

  void _changePlannedPumping(int minutes) {
    final next = Duration(minutes: _plannedPumping.inMinutes + minutes);
    if (next < PumpingPlan.minPumping || next > PumpingPlan.maxPumping) return;
    setState(() => _chosenPumping = next);
  }

  /// Ajoute ou retire des minutes au tirage en cours ; la fin et l'annonce
  /// vocale sont replanifiées.
  bool _canAdjustRunning(int minutes) {
    final progress = _progress;
    if (progress == null) return false;
    final next = progress.plan.pumping + Duration(minutes: minutes);
    if (next < PumpingPlan.minPumping || next > PumpingPlan.maxPumping) {
      return false;
    }
    // Garder au moins une minute avant la fin.
    return progress.plan.preparation + next - progress.elapsed >=
        const Duration(minutes: 1);
  }

  void _adjustRunning(int minutes) {
    if (!_canAdjustRunning(minutes)) return;
    final plan = _progress!.plan;
    final next = plan.withPumping(plan.pumping + Duration(minutes: minutes));
    widget.pumpingGuide.adjust(_guidedStart!, next);
    setState(() => _guidedPlan = next);
  }

  bool get _isTimed =>
      widget.type == BabyEventType.breastfeeding ||
      widget.type == BabyEventType.pumping;
  bool get _isMeasurement =>
      widget.type == BabyEventType.weight ||
      widget.type == BabyEventType.height;

  @override
  void initState() {
    super.initState();
    final existing = widget.event;
    _startedAt = existing?.startedAt ?? DateTime.now();
    _side = existing?.breastSide ?? BreastSide.left;
    _amountMl = existing?.amountMl;
    _diaperKind = existing?.diaperKind ?? DiaperKind.pee;
    _durationSeconds = existing?.durationSeconds ?? 0;
    _foods = [...widget.foods];
    _mealFoods = existing != null
        ? [...existing.foods]
        : [for (final id in widget.initialFoodIds) MealFood(foodId: id)];
    _texture = existing?.texture ?? MealTexture.smooth;
    _amountGrams = existing?.amountGrams;
    _hadReaction = existing?.hadReaction ?? false;
    _reactionController = TextEditingController(
      text: existing?.reactionNote ?? '',
    );
    _measurementController = TextEditingController(
      text: existing?.measurement == null
          ? ''
          : widget.type == BabyEventType.weight
          ? existing!.measurement!.toStringAsFixed(2)
          : existing!.measurement!.toStringAsFixed(0),
    );
    if (_isGuided && _isNew) _restoreGuidedSession();
    if (widget.type == BabyEventType.breastfeeding && _isNew) {
      _restoreFeeding();
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    if (_guidedStart != null) widget.pumpingGuide.keepScreenOn(false);
    _measurementController.dispose();
    _reactionController.dispose();
    super.dispose();
  }

  Future<void> _chooseDateTime() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final date = await showDatePicker(
      context: context,
      initialDate: _startedAt.isAfter(now) ? today : _startedAt,
      firstDate: DateTime(2000),
      lastDate: today,
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_startedAt),
    );
    if (time == null || !mounted) return;
    final selected = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    if (selected.isAfter(now)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Un événement ne peut pas être daté dans le futur.'),
        ),
      );
      return;
    }
    setState(() {
      _startedAt = selected;
      _startedAtChosen = true;
    });
    _rememberFeeding();
  }

  Future<void> _restoreFeeding() async {
    final session = await widget.feedingTimer.activeSession();
    if (session == null || !mounted || _running) return;
    if (session.babyId != widget.babyId) return;
    setState(() {
      _sessionOwned = true;
      _startedAt = session.startedAt;
      _startedAtChosen = true;
      _side =
          BreastSide.values
              .where((value) => value.name == session.sideName)
              .firstOrNull ??
          _side;
      _durationBase = session.baseSeconds;
      _runningSince = session.runningSince;
      _running = session.running;
      _durationSeconds = session.secondsAt(DateTime.now());
    });
    if (_running) _startFeedingTicker();
  }

  /// Mémorise l'allaitement minuté, pour le retrouver après avoir quitté
  /// l'écran ou l'application.
  void _rememberFeeding() {
    if (!_sessionOwned || widget.type != BabyEventType.breastfeeding) return;
    widget.feedingTimer.save(
      FeedingSession(
        babyId: widget.babyId,
        sideName: _side.name,
        startedAt: _startedAt,
        baseSeconds: _running ? _durationBase : _durationSeconds,
        runningSince: _running ? _runningSince : null,
      ),
    );
  }

  void _startFeedingTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _durationSeconds = _currentDuration);
    });
  }

  Future<void> _restoreGuidedSession() async {
    final session = await widget.pumpingGuide.activeSession();
    if (session == null || !mounted || _running) return;
    if (session.babyId != null && session.babyId != widget.babyId) return;
    _guidedStart = session.startedAt;
    _guidedPlan = session.planFrom(widget.pumpingPlanFor);
    _sessionOwned = true;
    final side = BreastSide.values
        .where((value) => value.name == session.sideName)
        .firstOrNull;
    if (side != null) _side = side;
    _guidedStoppedAt = session.stoppedAt;
    if (session.stoppedAt != null || _progress!.phase == PumpingPhase.done) {
      _completeGuided();
      return;
    }
    widget.pumpingGuide.keepScreenOn(true);
    _startGuidedTicker();
    setState(() => _running = true);
  }

  void _startGuided() {
    final startedAt = DateTime.now();
    final base = widget.pumpingPlanFor(startedAt);
    final plan = _chosenPumping == null
        ? base
        : base.withPumping(_chosenPumping!);
    _guidedStart = startedAt;
    _guidedStoppedAt = null;
    _guidedPlan = plan;
    _sessionOwned = true;
    widget.pumpingGuide.start(
      startedAt,
      plan,
      babyId: widget.babyId,
      sideName: _side.name,
    );
    widget.pumpingGuide.keepScreenOn(true);
    _startGuidedTicker();
    setState(() {
      _durationSeconds = 0;
      _running = true;
    });
  }

  void _startGuidedTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (!mounted || _guidedStart == null) return;
      if (_progress!.phase == PumpingPhase.done) {
        _completeGuided();
      } else {
        setState(() => _durationSeconds = _progress!.pumpingElapsed.inSeconds);
      }
    });
  }

  /// Fin automatique : la durée du tirage est renseignée sans intervention.
  void _completeGuided() {
    final progress = _progress;
    if (progress == null) return;
    _ticker?.cancel();
    widget.pumpingGuide.keepScreenOn(false);
    setState(() {
      _running = false;
      _guidedStart = null;
      _durationSeconds = progress.pumpingElapsed.inSeconds;
      _startedAt = progress.pumpingStartedAt;
    });
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(
          'Tirage terminé : ${_formatDuration(_durationSeconds)} renseignées.',
        ),
      ),
    );
  }

  void _stopGuided() {
    final progress = _progress;
    if (progress == null) return;
    _ticker?.cancel();
    final pumped = progress.phase != PumpingPhase.preparation;
    if (pumped) {
      widget.pumpingGuide.stop(DateTime.now());
    } else {
      // Rien n'a encore été tiré : il n'y a rien à valider.
      widget.pumpingGuide.cancel();
      _sessionOwned = false;
    }
    widget.pumpingGuide.keepScreenOn(false);
    setState(() {
      _running = false;
      _guidedStart = null;
      _durationSeconds = progress.pumpingElapsed.inSeconds;
      if (pumped) _startedAt = progress.pumpingStartedAt;
    });
  }

  void _startTimer() {
    if (_isGuided) {
      _startGuided();
      return;
    }
    final now = DateTime.now();
    setState(() {
      if (_isNew) {
        _sessionOwned = true;
        // Le début est l'appui sur Démarrer, sauf heure choisie à la main.
        if (!_startedAtChosen && _durationSeconds == 0) _startedAt = now;
      }
      _durationBase = _durationSeconds;
      _runningSince = now;
      _running = true;
    });
    _startFeedingTicker();
    _rememberFeeding();
  }

  Future<bool> _confirm({
    required String title,
    required String message,
    required String cancel,
    required String confirm,
  }) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(confirm),
            ),
          ],
        ),
      ) ??
      false;

  /// Abandonne la séance mémorisée : rien n'est enregistré.
  Future<void> _abandonSession() async {
    final confirmed = await _confirm(
      title: 'Abandonner cette séance ?',
      message: 'Elle ne sera pas enregistrée dans le journal.',
      cancel: 'Garder',
      confirm: 'Abandonner',
    );
    if (!confirmed || !mounted) return;
    await _forgetSession(abandon: true);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _forgetSession({bool abandon = false}) async {
    if (!_sessionOwned) return;
    if (!_isGuided) {
      await widget.feedingTimer.forget();
    } else if (abandon) {
      await widget.pumpingGuide.cancel();
    } else {
      await widget.pumpingGuide.forget();
    }
  }

  /// Modification d'un allaitement enregistré, minuteur en marche.
  Future<void> _confirmLeave() async {
    final confirmed = await _confirm(
      title: 'Quitter sans valider ?',
      message: 'Le minuteur en cours sera perdu.',
      cancel: 'Rester',
      confirm: 'Quitter',
    );
    if (confirmed && mounted) Navigator.of(context).pop();
  }

  Future<void> _stopTimer() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.timer_off_rounded),
        title: const Text('Terminer cette session ?'),
        content: Text(
          _progress?.phase == PumpingPhase.preparation
              ? 'Le tirage n’a pas encore commencé : la séance sera annulée.'
              : 'Durée : ${_formatDuration(_currentDuration)}. Il restera à valider la séance.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Continuer'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Arrêter'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (_guidedStart != null) {
      _stopGuided();
      return;
    }
    _ticker?.cancel();
    setState(() {
      _durationSeconds = _currentDuration;
      _running = false;
      _runningSince = null;
    });
    _rememberFeeding();
  }

  int get _currentDuration => _guidedStart != null
      ? _progress!.pumpingElapsed.inSeconds
      : _runningSince != null
      ? _durationBase +
            DateTime.now()
                .difference(_runningSince!)
                .inSeconds
                .clamp(0, 1 << 31)
      : _durationSeconds;

  Future<void> _editDuration() async {
    if (_running) return;
    final duration = Duration(seconds: _durationSeconds);
    final hours = TextEditingController(text: duration.inHours.toString());
    final minutes = TextEditingController(
      text: (duration.inMinutes % 60).toString().padLeft(2, '0'),
    );
    final result = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Modifier la durée'),
        content: Row(
          children: [
            Expanded(
              child: TextField(
                controller: hours,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'Heures'),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Text(':'),
            ),
            Expanded(
              child: TextField(
                controller: minutes,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'Minutes'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () {
              final h = int.tryParse(hours.text) ?? 0;
              final m = int.tryParse(minutes.text) ?? 0;
              final unchanged =
                  h == duration.inHours && m == duration.inMinutes % 60;
              // Les secondes ne sont pas affichées : ne pas les perdre.
              Navigator.pop(
                dialogContext,
                unchanged ? duration.inSeconds : h * 3600 + m * 60,
              );
            },
            child: const Text('Valider'),
          ),
        ],
      ),
    );
    hours.dispose();
    minutes.dispose();
    if (result == null || !mounted) return;
    setState(() => _durationSeconds = result);
    _rememberFeeding();
  }

  Food _food(String id) =>
      _foods.where((food) => food.id == id).firstOrNull ??
      Food(id: id, name: 'Aliment supprimé', category: FoodCategory.other);

  Future<void> _pickFoods() async {
    final onCreate = widget.onCreateFood;
    final result = await Navigator.of(context).push<Set<String>>(
      MaterialPageRoute(
        builder: (_) => FoodPickerPage(
          foods: _foods,
          selected: {for (final item in _mealFoods) item.foodId},
          onCreateFood: onCreate == null
              ? null
              : (pickerContext) async {
                  final food = await onCreate(pickerContext);
                  if (food != null) _foods.add(food);
                  return food;
                },
        ),
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _mealFoods = [
        for (final item in _mealFoods)
          if (result.contains(item.foodId)) item,
        for (final id in result)
          if (!_mealFoods.any((item) => item.foodId == id))
            MealFood(foodId: id),
      ];
    });
  }

  Future<void> _save() async {
    if (_running || _saving) return;
    final isMeal = widget.type == BabyEventType.meal;
    if (isMeal && _mealFoods.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Choisissez au moins un aliment.')),
      );
      return;
    }
    if (_isMeasurement && !_formKey.currentState!.validate()) return;
    final now = DateTime.now();
    // Une nouvelle mesure est datée de sa saisie ; une modification garde sa date.
    if (_isMeasurement && _isNew) _startedAt = now;
    final event = BabyEvent(
      id: widget.event?.id ?? now.microsecondsSinceEpoch.toString(),
      babyId: widget.babyId,
      type: widget.type,
      startedAt: _startedAt,
      createdAt: widget.event?.createdAt ?? now,
      durationSeconds: _isTimed ? _durationSeconds : null,
      breastSide: _isTimed ? _side : null,
      amountMl: widget.type == BabyEventType.bottle ? _amountMl : null,
      diaperKind: widget.type == BabyEventType.diaper ? _diaperKind : null,
      foods: isMeal ? _mealFoods : const [],
      texture: isMeal ? _texture : null,
      amountGrams: isMeal ? _amountGrams : null,
      hadReaction: isMeal && _hadReaction,
      reactionNote: isMeal && _hadReaction
          ? _reactionController.text.trim()
          : null,
      measurement: _isMeasurement
          ? double.parse(_measurementController.text.replaceAll(',', '.'))
          : null,
    );
    _saving = true;
    await _forgetSession();
    if (mounted) Navigator.of(context).pop(event);
  }

  List<Widget> _mealSection(BuildContext context) => [
    const _SectionTitle(
      title: 'Aliments goûtés',
      subtitle: 'Indiquez comment bébé a accueilli chaque aliment.',
    ),
    const SizedBox(height: 12),
    for (final item in _mealFoods)
      _MealFoodTile(
        key: ValueKey('meal-food-${item.foodId}'),
        food: _food(item.foodId),
        liking: item.liking,
        onLiking: (liking) => setState(() {
          _mealFoods = [
            for (final other in _mealFoods)
              other.foodId == item.foodId
                  ? other.copyWith(liking: liking)
                  : other,
          ];
        }),
        onRemove: () => setState(
          () => _mealFoods = [
            for (final other in _mealFoods)
              if (other.foodId != item.foodId) other,
          ],
        ),
      ),
    OutlinedButton.icon(
      onPressed: _pickFoods,
      icon: const Icon(Icons.add_rounded),
      label: Text(
        _mealFoods.isEmpty ? 'Choisir des aliments' : 'Modifier les aliments',
      ),
    ),
    const SizedBox(height: 24),
    const _SectionTitle(title: 'Texture', subtitle: 'Texture proposée.'),
    const SizedBox(height: 12),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final texture in MealTexture.values)
          ChoiceChip(
            label: Text(texture.label),
            selected: _texture == texture,
            onSelected: (_) => setState(() => _texture = texture),
          ),
      ],
    ),
    const SizedBox(height: 24),
    const _SectionTitle(
      title: 'Quantité mangée',
      subtitle: 'En grammes (g), environ.',
    ),
    const SizedBox(height: 12),
    DropdownButtonFormField<int?>(
      initialValue: _amountGrams,
      decoration: const InputDecoration(
        labelText: 'Quantité',
        prefixIcon: Icon(Icons.scale_outlined),
      ),
      items: [
        const DropdownMenuItem<int?>(value: null, child: Text('N/A')),
        for (final grams in mealAmountChoices)
          DropdownMenuItem<int?>(value: grams, child: Text('$grams g')),
      ],
      onChanged: (value) => setState(() => _amountGrams = value),
    ),
    const SizedBox(height: 24),
    const _SectionTitle(
      title: 'Réaction',
      subtitle: 'Rougeurs, boutons, vomissements, gonflement…',
    ),
    const SizedBox(height: 4),
    SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: const Text('Réaction observée'),
      value: _hadReaction,
      onChanged: (value) => setState(() => _hadReaction = value),
    ),
    if (_hadReaction)
      TextField(
        controller: _reactionController,
        maxLines: 3,
        minLines: 1,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          labelText: 'Description de la réaction',
          prefixIcon: Icon(Icons.warning_amber_rounded),
        ),
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final progress = _progress;
    return PopScope<Object?>(
      canPop: _isNew || !_running,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: _buildPage(context, progress),
    );
  }

  Widget _buildPage(BuildContext context, PumpingProgress? progress) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${_isNew ? 'Ajouter' : 'Modifier'} · ${widget.type.label}',
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            if (!_isMeasurement) ...[
              _DateTimeCard(startedAt: _startedAt, onTap: _chooseDateTime),
              const SizedBox(height: 20),
            ],
            if (_isTimed) ...[
              _SectionTitle(
                title: widget.type == BabyEventType.breastfeeding
                    ? 'Quel sein ?'
                    : 'Sein utilisé',
                subtitle: 'Vous pourrez modifier ces informations plus tard.',
              ),
              const SizedBox(height: 12),
              SegmentedButton<BreastSide>(
                segments: BreastSide.values
                    .map(
                      (side) =>
                          ButtonSegment(value: side, label: Text(side.label)),
                    )
                    .toList(),
                selected: {_side},
                onSelectionChanged: (selection) {
                  setState(() => _side = selection.first);
                  if (_guidedStart != null) {
                    widget.pumpingGuide.updateSide(_side.name);
                  }
                  _rememberFeeding();
                },
              ),
              const SizedBox(height: 24),
              _SectionTitle(
                title: _isGuided ? 'Durée du tirage' : 'Durée',
                subtitle: !_hasTimer
                    ? 'Ajustez la durée avec le crayon.'
                    : _isGuided
                    ? _guidedDescription(widget.pumpingPlanFor(DateTime.now()))
                    : 'Lancez le minuteur, ou ajustez la durée manuellement.',
              ),
              const SizedBox(height: 12),
              Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      if (progress != null) ...[
                        _GuidedStatus(
                          progress: progress,
                          guide: widget.pumpingGuide,
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 12,
                          runSpacing: 8,
                          children: [
                            FilledButton.tonal(
                              onPressed: _canAdjustRunning(-1)
                                  ? () => _adjustRunning(-1)
                                  : null,
                              style: FilledButton.styleFrom(
                                backgroundColor: AnanasColors.pineappleSoft,
                                foregroundColor: AnanasColors.ink,
                              ),
                              child: const Text('− 1 min'),
                            ),
                            FilledButton.tonal(
                              onPressed: _canAdjustRunning(1)
                                  ? () => _adjustRunning(1)
                                  : null,
                              style: FilledButton.styleFrom(
                                backgroundColor: AnanasColors.pineapple,
                                foregroundColor: AnanasColors.ink,
                              ),
                              child: const Text('+ 1 min'),
                            ),
                          ],
                        ),
                      ] else if (_isGuided &&
                          !_running &&
                          _durationSeconds == 0 &&
                          _isNew)
                        _PumpingStepper(
                          preparation: widget
                              .pumpingPlanFor(DateTime.now())
                              .preparation,
                          minutes: _plannedPumping.inMinutes,
                          onLess: _plannedPumping > PumpingPlan.minPumping
                              ? () => _changePlannedPumping(-1)
                              : null,
                          onMore: _plannedPumping < PumpingPlan.maxPumping
                              ? () => _changePlannedPumping(1)
                              : null,
                        )
                      else
                        Text(
                          clockLabel(_currentDuration),
                          style: Theme.of(context).textTheme.displayMedium
                              ?.copyWith(
                                color: AnanasColors.ink,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                        ),
                      const SizedBox(height: 16),
                      Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (_hasTimer)
                            FilledButton.icon(
                              onPressed: _running ? _stopTimer : _startTimer,
                              icon: Icon(
                                _running
                                    ? Icons.stop_rounded
                                    : Icons.play_arrow_rounded,
                              ),
                              label: Text(_running ? 'Arrêter' : 'Démarrer'),
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(160, 56),
                                backgroundColor: _running
                                    ? AnanasColors.cream
                                    : null,
                                foregroundColor: _running
                                    ? AnanasColors.danger
                                    : null,
                              ),
                            ),
                          IconButton.outlined(
                            tooltip: 'Modifier la durée',
                            onPressed: _running ? null : _editDuration,
                            icon: const Icon(Icons.edit_rounded),
                          ),
                        ],
                      ),
                      if (_running) ...[
                        const SizedBox(height: 8),
                        Text(
                          _isNew
                              ? !_isGuided
                                    ? 'Vous pouvez quitter cet écran : le minuteur continue.'
                                    : 'Vous pouvez quitter cet écran : le minuteur et les annonces continuent.'
                              : 'Le minuteur est en cours.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                      if (_isGuided && _hasTimer) ...[
                        const SizedBox(height: 8),
                        TextButton.icon(
                          onPressed: widget.pumpingGuide.playTestAnnouncement,
                          icon: const Icon(Icons.volume_up_rounded),
                          label: const Text('Tester le son des annonces'),
                        ),
                        if (progress == null)
                          AmbientNoiseLine(guide: widget.pumpingGuide),
                      ],
                    ],
                  ),
                ),
              ),
            ],
            if (widget.type == BabyEventType.diaper) ...[
              const _SectionTitle(
                title: 'Contenu de la couche',
                subtitle: 'Choisissez ce que contenait la couche.',
              ),
              const SizedBox(height: 12),
              SegmentedButton<DiaperKind>(
                segments: DiaperKind.values
                    .map(
                      (kind) =>
                          ButtonSegment(value: kind, label: Text(kind.label)),
                    )
                    .toList(),
                selected: {_diaperKind},
                onSelectionChanged: (selection) =>
                    setState(() => _diaperKind = selection.first),
              ),
            ],
            if (widget.type == BabyEventType.meal) ..._mealSection(context),
            if (widget.type == BabyEventType.bottle) ...[
              const _SectionTitle(
                title: 'Quantité bue',
                subtitle: 'En millilitres (mL)',
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int?>(
                initialValue: _amountMl,
                decoration: const InputDecoration(
                  labelText: 'Quantité',
                  prefixIcon: Icon(Icons.local_drink_outlined),
                ),
                items: [
                  const DropdownMenuItem<int?>(value: null, child: Text('N/A')),
                  for (var ml = 10; ml <= 300; ml += 10)
                    DropdownMenuItem<int?>(value: ml, child: Text('$ml mL')),
                ],
                onChanged: (value) => setState(() => _amountMl = value),
              ),
            ],
            if (_isMeasurement) ...[
              _SectionTitle(
                title: 'Mesure',
                subtitle: _isNew
                    ? 'La mesure sera datée à l’heure de saisie.'
                    : 'Mesure du ${dateTimeLabel(_startedAt)}.',
              ),
              const SizedBox(height: 12),
              Form(
                key: _formKey,
                child: TextFormField(
                  controller: _measurementController,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9,.]')),
                  ],
                  decoration: InputDecoration(
                    labelText: widget.type == BabyEventType.weight
                        ? 'Poids'
                        : 'Taille',
                    suffixText: widget.type == BabyEventType.weight
                        ? 'kg'
                        : 'cm',
                    prefixIcon: Icon(
                      widget.type == BabyEventType.weight
                          ? Icons.monitor_weight_outlined
                          : Icons.height_rounded,
                    ),
                  ),
                  validator: (value) {
                    final number = double.tryParse(
                      (value ?? '').replaceAll(',', '.'),
                    );
                    // Vérifier le texte : 4,35 × 100 ne tombe pas juste en calcul.
                    final decimals = (value ?? '').split(RegExp('[,.]'));
                    if (number == null || number <= 0) {
                      return 'Saisissez une valeur valide.';
                    }
                    if (widget.type == BabyEventType.weight && number > 100) {
                      return 'Le poids semble trop élevé.';
                    }
                    if (widget.type == BabyEventType.height &&
                        (number > 250 || number != number.roundToDouble())) {
                      return 'Saisissez une taille en centimètres entiers.';
                    }
                    if (widget.type == BabyEventType.weight &&
                        decimals.length > 1 &&
                        decimals[1].length > 2) {
                      return 'Utilisez au maximum deux décimales.';
                    }
                    return null;
                  },
                ),
              ),
            ],
            const SizedBox(height: 28),
            FilledButton.icon(
              onPressed: _running ? null : _save,
              icon: const Icon(Icons.check_rounded),
              label: Padding(
                padding: const EdgeInsets.symmetric(vertical: 13),
                child: Text(
                  _running
                      ? 'Arrêtez le minuteur pour valider'
                      : 'Valider et ouvrir le journal',
                ),
              ),
            ),
            if (_sessionOwned && !_running) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: _abandonSession,
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Abandonner la séance'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Quantités proposées pour un repas : par 5 g jusqu'à 50 g, puis par 10 g.
final mealAmountChoices = [
  for (var g = 5; g <= 50; g += 5) g,
  for (var g = 60; g <= 300; g += 10) g,
];

class _MealFoodTile extends StatelessWidget {
  const _MealFoodTile({
    required this.food,
    required this.liking,
    required this.onLiking,
    required this.onRemove,
    super.key,
  });

  final Food food;
  final FoodLiking liking;
  final ValueChanged<FoodLiking> onLiking;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 10),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: food.category.tint,
                child: Icon(
                  food.category.icon,
                  size: 18,
                  color: const Color(0xFF49352F),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  food.name,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Retirer ${food.name}',
                onPressed: onRemove,
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: SegmentedButton<FoodLiking>(
              showSelectedIcon: false,
              segments: FoodLiking.values
                  .map((l) => ButtonSegment(value: l, label: Text(l.label)))
                  .toList(),
              selected: {liking},
              onSelectionChanged: (selection) => onLiking(selection.first),
            ),
          ),
        ],
      ),
    ),
  );
}

class _GuidedStatus extends StatelessWidget {
  const _GuidedStatus({required this.progress, required this.guide});

  final PumpingProgress progress;
  final PumpingGuide guide;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final preparing = progress.phase == PumpingPhase.preparation;
    final plan = progress.plan;
    final remaining = progress.remainingInPhase;
    final hint = preparing
        ? 'puis tirage automatique'
        : 'fin prévue à ${timeLabel(DateTime.now().add(remaining))}';
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _PhaseChip(
                label: 'Prépa · ${plan.preparation.inMinutes} min',
                active: preparing,
                done: !preparing,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _PhaseChip(
                label: 'Tirage · ${plan.pumping.inMinutes} min',
                active: !preparing,
                done: false,
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        SizedBox.square(
          dimension: 240,
          child: Stack(
            fit: StackFit.expand,
            children: [
              CircularProgressIndicator(
                value: progress.phaseFraction.clamp(0, 1).toDouble(),
                strokeWidth: 18,
                strokeCap: StrokeCap.round,
                color: preparing ? AnanasColors.leaf : AnanasColors.pineapple,
                backgroundColor: AnanasColors.pineappleSoft,
              ),
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      preparing ? 'Préparation' : 'Encore',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: AnanasColors.inkMuted,
                      ),
                    ),
                    Text(
                      countdownLabel(remaining),
                      style: theme.textTheme.displayLarge?.copyWith(
                        color: AnanasColors.ink,
                        fontSize: 56,
                        height: 1.1,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text(
                      hint,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: AnanasColors.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (!preparing) ...[
          const SizedBox(height: 12),
          Text(
            'Tirage : ${clockLabel(progress.pumpingElapsed.inSeconds)}',
            style: theme.textTheme.bodyMedium,
          ),
        ],
        const SizedBox(height: 4),
        AmbientNoiseLine(guide: guide),
      ],
    );
  }
}

/// Réglage de la durée du tirage avant de démarrer.
class _PumpingStepper extends StatelessWidget {
  const _PumpingStepper({
    required this.preparation,
    required this.minutes,
    required this.onLess,
    required this.onMore,
  });

  final Duration preparation;
  final int minutes;
  final VoidCallback? onLess;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final end = DateTime.now().add(preparation + Duration(minutes: minutes));
    Widget button(
      IconData icon,
      String tooltip,
      VoidCallback? onTap,
      Color color,
    ) => IconButton.filled(
      tooltip: tooltip,
      onPressed: onTap,
      iconSize: 28,
      style: IconButton.styleFrom(
        fixedSize: const Size(64, 64),
        backgroundColor: color,
        foregroundColor: AnanasColors.ink,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      ),
      icon: Icon(icon),
    );
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            button(
              Icons.remove_rounded,
              'Une minute de moins',
              onLess,
              AnanasColors.pineappleSoft,
            ),
            Expanded(
              child: Column(
                children: [
                  Text(
                    '$minutes',
                    style: theme.textTheme.displayLarge?.copyWith(
                      color: AnanasColors.ink,
                      fontSize: 64,
                      height: 1,
                    ),
                  ),
                  Text(
                    'minutes de tirage',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: AnanasColors.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
            button(
              Icons.add_rounded,
              'Une minute de plus',
              onMore,
              AnanasColors.pineapple,
            ),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: AnanasColors.leafSoft,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            'Fin prévue à ${timeLabel(end)}',
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: AnanasColors.leafDark,
            ),
          ),
        ),
      ],
    );
  }
}

class _PhaseChip extends StatelessWidget {
  const _PhaseChip({
    required this.label,
    required this.active,
    required this.done,
  });

  final String label;
  final bool active;
  final bool done;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: active
          ? AnanasColors.pineapple
          : done
          ? AnanasColors.leafSoft
          : AnanasColors.cream,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        if (done)
          const Icon(
            Icons.check_rounded,
            size: 18,
            color: AnanasColors.leafDark,
          )
        else
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: active ? AnanasColors.ink : AnanasColors.inkMuted,
              shape: BoxShape.circle,
            ),
          ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              fontWeight: active ? FontWeight.w800 : FontWeight.w700,
              color: done ? AnanasColors.leafDark : AnanasColors.ink,
            ),
          ),
        ),
      ],
    ),
  );
}

class _DateTimeCard extends StatelessWidget {
  const _DateTimeCard({required this.startedAt, required this.onTap});

  final DateTime startedAt;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    child: ListTile(
      onTap: onTap,
      leading: const CircleAvatar(child: Icon(Icons.calendar_month_rounded)),
      title: const Text('Date et heure de début'),
      subtitle: Text(dateTimeLabel(startedAt)),
      trailing: const Icon(Icons.edit_calendar_rounded),
    ),
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: Theme.of(
          context,
        ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 4),
      Text(
        subtitle,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    ],
  );
}

String _guidedDescription(PumpingPlan plan) {
  final base =
      '${plan.preparation.inMinutes} min de préparation, puis le tirage. Annonce vocale à la fin de chaque étape';
  if (plan == PumpingPlan.night) {
    return '$base. Tirage de nuit (1 h - 6 h) : 10 min par défaut.';
  }
  return '$base. Durée réglable avec − et +, même pendant la séance.';
}

String _formatDuration(int seconds) {
  final hours = seconds ~/ 3600;
  final minutes = (seconds ~/ 60) % 60;
  if (hours > 0) return '$hours h ${minutes.toString().padLeft(2, '0')} min';
  return '$minutes min ${seconds % 60} s';
}
