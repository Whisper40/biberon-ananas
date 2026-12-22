import 'package:biberon_ananas/models/baby_event.dart';
import 'package:biberon_ananas/screens/event_editor_page.dart';
import 'package:biberon_ananas/services/pumping_guide.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeGuide extends PumpingGuide {
  _FakeGuide({this.active, this.babyId, this.sideName});

  DateTime? active;
  DateTime? stoppedAt;
  String? babyId;
  String? sideName;
  PumpingPlan? plan;
  final calls = <String>[];

  @override
  Future<PumpingSession?> activeSession() async => active == null
      ? null
      : PumpingSession(
          startedAt: active!,
          babyId: babyId,
          sideName: sideName,
          stoppedAt: stoppedAt,
        );

  @override
  Future<void> start(
    DateTime startedAt,
    PumpingPlan plan, {
    String? babyId,
    String? sideName,
  }) async {
    active = startedAt;
    this.babyId = babyId;
    this.sideName = sideName;
    this.plan = plan;
    calls.add('start');
  }

  @override
  Future<void> adjust(DateTime startedAt, PumpingPlan plan) async {
    this.plan = plan;
    calls.add('adjust:${plan.pumping.inMinutes}');
  }

  @override
  Future<void> updateSide(String sideName) async => this.sideName = sideName;

  @override
  Future<void> forget() async {
    active = null;
    calls.add('forget');
  }

  @override
  Future<void> stop(DateTime stoppedAt) async {
    this.stoppedAt = stoppedAt;
    calls.add('stop');
  }

  @override
  Future<void> cancel() async {
    active = null;
    calls.add('cancel');
  }

  @override
  Future<void> keepScreenOn(bool enabled) async => calls.add('screen:$enabled');
}

Future<void> _openEditor(
  WidgetTester tester,
  _FakeGuide guide,
  PumpingPlan plan,
  void Function(BabyEvent?) onSaved,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              onSaved(
                await Navigator.of(context).push<BabyEvent>(
                  MaterialPageRoute(
                    builder: (_) => EventEditorPage(
                      babyId: 'baby-1',
                      type: BabyEventType.pumping,
                      pumpingGuide: guide,
                      pumpingPlanFor: (_) => plan,
                    ),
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
}

Future<void> _wait(WidgetTester tester, int millis) async {
  await tester.runAsync(
    () => Future<void>.delayed(Duration(milliseconds: millis)),
  );
  await tester.pump(const Duration(milliseconds: 600));
}

void _tallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  group('PumpingProgress', () {
    const plan = PumpingPlan();
    final start = DateTime(2026, 12, 11, 15);

    test('préparation pendant les 2 premières minutes', () {
      final progress = PumpingProgress(
        plan,
        start,
        start.add(const Duration(seconds: 90)),
      );
      expect(progress.phase, PumpingPhase.preparation);
      expect(progress.remainingInPhase, const Duration(seconds: 30));
      expect(progress.pumpingElapsed, Duration.zero);
    });

    test('tirage ensuite', () {
      final progress = PumpingProgress(
        const PumpingPlan(pumping: Duration(minutes: 20)),
        start,
        start.add(const Duration(minutes: 13)),
      );
      expect(progress.phase, PumpingPhase.pumping);
      expect(progress.pumpingElapsed, const Duration(minutes: 11));
      expect(progress.remainingInPhase, const Duration(minutes: 9));
    });

    test('tirage de 10 min entre 1 h et 6 h', () {
      expect(
        PumpingPlan.forStart(DateTime(2026, 12, 12, 0, 59)).pumping,
        const Duration(minutes: 15),
      );
      final night = PumpingPlan.forStart(DateTime(2026, 12, 12, 1));
      expect(night.pumping, const Duration(minutes: 10));
      expect(
        PumpingPlan.forStart(DateTime(2026, 12, 12, 5, 59)).pumping,
        const Duration(minutes: 10),
      );
      expect(
        PumpingPlan.forStart(DateTime(2026, 12, 12, 6)).pumping,
        const Duration(minutes: 15),
      );
    });

    test('terminé après 17 minutes, tirage plafonné à 15 minutes', () {
      final progress = PumpingProgress(
        plan,
        start,
        start.add(const Duration(minutes: 40)),
      );
      expect(progress.phase, PumpingPhase.done);
      expect(progress.pumpingElapsed, const Duration(minutes: 15));
      expect(progress.pumpingStartedAt, start.add(const Duration(minutes: 2)));
    });
  });

  test('la séance reprend avec la durée choisie', () {
    final start = DateTime(2026, 12, 12, 3);
    expect(PumpingSession(startedAt: start).plan.pumping.inMinutes, 10);
    final custom = PumpingSession(
      startedAt: start,
      pumping: const Duration(minutes: 18),
    );
    expect(custom.plan.pumping.inMinutes, 18);
    expect(custom.plan.preparation, const Duration(minutes: 2));
  });

  testWidgets('les touches − et + règlent la durée avant de démarrer', (
    tester,
  ) async {
    _tallScreen(tester);
    final guide = _FakeGuide();
    await _openEditor(tester, guide, const PumpingPlan(), (_) {});
    expect(find.text('15'), findsOneWidget);

    await tester.tap(find.byTooltip('Une minute de plus'));
    await tester.tap(find.byTooltip('Une minute de plus'));
    await tester.pump();
    expect(find.text('17'), findsOneWidget);

    await tester.tap(find.byTooltip('Une minute de moins'));
    await tester.pump();
    expect(find.text('16'), findsOneWidget);

    await tester.tap(find.text('Démarrer'));
    await tester.pump();
    expect(guide.plan!.pumping, const Duration(minutes: 16));
    expect(find.text('Tirage · 16 min'), findsOneWidget);
    await tester.tap(find.text('Arrêter'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Arrêter').last);
    await tester.pumpAndSettle();
  });

  testWidgets('la durée est bornée entre 5 et 30 min', (tester) async {
    _tallScreen(tester);
    await _openEditor(tester, _FakeGuide(), const PumpingPlan(), (_) {});
    for (var i = 0; i < 20; i++) {
      await tester.tap(find.byTooltip('Une minute de plus'));
    }
    await tester.pump();
    expect(find.text('30'), findsOneWidget);
    for (var i = 0; i < 30; i++) {
      await tester.tap(find.byTooltip('Une minute de moins'));
    }
    await tester.pump();
    expect(find.text('5'), findsOneWidget);
  });

  testWidgets('pendant la séance, ± 1 min décale la fin du tirage', (
    tester,
  ) async {
    _tallScreen(tester);
    final guide = _FakeGuide();
    await _openEditor(tester, guide, const PumpingPlan(), (_) {});
    await tester.tap(find.text('Démarrer'));
    await tester.pump();

    await tester.tap(find.text('+ 1 min'));
    await tester.pump();
    expect(guide.calls, contains('adjust:16'));
    expect(find.text('Tirage · 16 min'), findsOneWidget);

    await tester.tap(find.text('− 1 min'));
    await tester.tap(find.text('− 1 min'));
    await tester.pump();
    expect(guide.calls, contains('adjust:14'));
    expect(find.text('Tirage · 14 min'), findsOneWidget);

    await tester.tap(find.text('Arrêter'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Arrêter').last);
    await tester.pumpAndSettle();
  });

  testWidgets('le tirage guidé enchaîne les étapes et s’arrête seul', (
    tester,
  ) async {
    _tallScreen(tester);
    final guide = _FakeGuide();
    const plan = PumpingPlan(
      preparation: Duration(seconds: 1),
      pumping: Duration(seconds: 2),
    );
    BabyEvent? saved;
    await _openEditor(tester, guide, plan, (event) => saved = event);

    await tester.tap(find.text('Démarrer'));
    await tester.pump();
    expect(find.text('Préparation'), findsOneWidget);
    expect(guide.calls, containsAll(['start', 'screen:true']));

    await _wait(tester, 1200);
    expect(find.text('Encore'), findsOneWidget);

    await _wait(tester, 2200);
    expect(find.text('Encore'), findsNothing);
    expect(find.text('Préparation'), findsNothing);
    expect(guide.calls, contains('screen:false'));
    expect(guide.calls, isNot(contains('cancel')));
    // La séance reste mémorisée tant qu'elle n'est pas validée.
    expect(guide.calls, isNot(contains('forget')));
    await tester.pumpAndSettle(const Duration(seconds: 5));

    await tester.scrollUntilVisible(
      find.text('Valider et ouvrir le journal'),
      200,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Valider et ouvrir le journal'));
    await tester.pumpAndSettle();
    expect(saved, isNotNull);
    expect(saved!.durationSeconds, 2);
    expect(guide.calls, contains('forget'));
  });

  testWidgets('reprend une séance terminée pendant que l’app était fermée', (
    tester,
  ) async {
    final startedAt = DateTime.now().subtract(const Duration(minutes: 30));
    final guide = _FakeGuide(
      active: startedAt,
      babyId: 'baby-1',
      sideName: 'right',
    );
    BabyEvent? saved;
    await _openEditor(tester, guide, const PumpingPlan(), (e) => saved = e);
    await tester.pumpAndSettle(const Duration(seconds: 5));

    expect(find.text('00:15:00'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Valider et ouvrir le journal'),
      200,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Valider et ouvrir le journal'));
    await tester.pumpAndSettle();
    expect(saved!.durationSeconds, 15 * 60);
    expect(saved!.startedAt, startedAt.add(const Duration(minutes: 2)));
    expect(saved!.breastSide, BreastSide.right);
  });

  testWidgets('quitter l’écran laisse le minuteur continuer', (tester) async {
    _tallScreen(tester);
    final guide = _FakeGuide();
    BabyEvent? saved;
    await _openEditor(tester, guide, const PumpingPlan(), (e) => saved = e);
    await tester.tap(find.text('Démarrer'));
    await tester.pump();

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
    expect(saved, isNull);
    expect(guide.calls, isNot(contains('cancel')));
    expect(guide.active, isNotNull);

    // En revenant, la séance reprend là où elle en est.
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text('Préparation'), findsOneWidget);
  });

  testWidgets('ne reprend pas la séance d’un autre enfant', (tester) async {
    final guide = _FakeGuide(active: DateTime.now(), babyId: 'baby-2');
    await _openEditor(tester, guide, const PumpingPlan(), (_) {});
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Préparation'), findsNothing);
    expect(find.text('Encore'), findsNothing);
    expect(find.text('Démarrer'), findsOneWidget);
  });
}
