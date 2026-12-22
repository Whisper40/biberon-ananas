import 'dart:async';
import 'dart:convert';

import 'package:biberon_ananas/models/baby.dart';
import 'package:biberon_ananas/models/baby_event.dart';
import 'package:biberon_ananas/models/food.dart';
import 'package:biberon_ananas/screens/event_editor_page.dart';
import 'package:biberon_ananas/screens/home_page.dart';
import 'package:biberon_ananas/services/baby_repository.dart';
import 'package:biberon_ananas/services/feeding_timer.dart';
import 'package:biberon_ananas/services/pumping_guide.dart';
import 'package:biberon_ananas/services/update_checker.dart';
import 'package:biberon_ananas/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _milo = Baby(
  id: 'milo',
  name: 'Milo',
  gender: BabyGender.boy,
  birthDate: DateTime(2026, 6),
);
final _lea = Baby(
  id: 'lea',
  name: 'Léa',
  gender: BabyGender.girl,
  birthDate: DateTime(2026),
);

BabyEvent _event(
  String id,
  BabyEventType type,
  DateTime at, {
  double? measurement,
  int? seconds,
  List<MealFood> foods = const [],
}) => BabyEvent(
  id: id,
  babyId: 'milo',
  type: type,
  startedAt: at,
  createdAt: at,
  measurement: measurement,
  durationSeconds: seconds,
  foods: foods,
);

Future<BabyRepository> _repository([List<BabyEvent> events = const []]) async {
  final repository = BabyRepository(
    preferences: await SharedPreferences.getInstance(),
  );
  await repository.init();
  await repository.addBaby(_milo);
  for (final event in events) {
    await repository.saveEvent(event);
  }
  return repository;
}

void _screen(WidgetTester tester, [Size size = const Size(420, 1400)]) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Widget _app(Widget home, {double textScale = 1}) => MaterialApp(
  theme: buildAnanasTheme(),
  locale: const Locale('fr'),
  supportedLocales: const [Locale('fr')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(textScale)),
    child: child!,
  ),
  home: home,
);

Future<void> _openHome(WidgetTester tester, BabyRepository repository) async {
  await tester.pumpWidget(
    _app(
      HomePage(
        repository: repository,
        updateChannel: UpdateChannel.stable,
        onUpdateChannelChanged: (_) {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _menu(WidgetTester tester, String item) async {
  await _tap(tester, find.byTooltip('Enfants et préférences'));
  await _tap(tester, find.text(item));
}

const _validate = 'Valider et ouvrir le journal';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('biberon/pumping'),
          (_) async => null,
        );
  });

  group('mesures', () {
    testWidgets('accepte tous les poids à deux décimales', (tester) async {
      _screen(tester);
      await tester.pumpWidget(
        _app(const EventEditorPage(babyId: 'milo', type: BabyEventType.weight)),
      );
      String? check(String text) => tester
          .widget<TextFormField>(find.byType(TextFormField))
          .validator!(text);
      for (var cents = 200; cents <= 1500; cents++) {
        final text = (cents / 100).toStringAsFixed(2).replaceAll('.', ',');
        expect(check(text), isNull, reason: text);
      }
      expect(check('4,355'), 'Utilisez au maximum deux décimales.');
      expect(check('4,3,5'), isNotNull);
      expect(check('101'), isNotNull);
    });

    testWidgets('modifier un poids garde sa date', (tester) async {
      _screen(tester);
      final date = DateTime.now().subtract(const Duration(days: 20));
      final repository = await _repository([
        _event('w', BabyEventType.weight, date, measurement: 4.5),
      ]);
      await _openHome(tester, repository);
      await _tap(tester, find.text('Journal'));
      await _tap(tester, find.byTooltip('Actions sur l’événement'));
      await _tap(tester, find.text('Modifier'));
      await tester.enterText(find.byType(TextFormField), '4,35');
      await _tap(tester, find.text(_validate));
      expect(repository.events.single.measurement, 4.35);
      expect(repository.events.single.startedAt, date);
      expect(repository.events.single.createdAt, date);
    });
  });

  group('allaitement minuté', () {
    testWidgets('survit au retour et se valide depuis le bandeau', (
      tester,
    ) async {
      _screen(tester);
      final repository = await _repository();
      await _openHome(tester, repository);
      await _tap(tester, find.text('Allaitement'));
      await tester.tap(find.text('Démarrer'));
      await tester.pump();
      await _tap(tester, find.text('Droit'));
      await _tap(tester, find.byTooltip('Retour'));
      expect(find.text('Allaitement en cours'), findsOneWidget);

      await _tap(tester, find.byType(ActiveFeedingBanner));
      expect(find.text('Arrêter'), findsOneWidget);
      await _tap(tester, find.text('Arrêter'));
      await _tap(tester, find.text('Arrêter').last);
      await _tap(tester, find.text(_validate));
      expect(repository.events.single.breastSide, BreastSide.right);
      expect(find.byType(ActiveFeedingBanner), findsNothing);
      expect(await const FeedingTimer().activeSession(), isNull);
    });

    testWidgets('compte le temps passé application fermée', (tester) async {
      _screen(tester);
      final since = DateTime.now().subtract(const Duration(minutes: 12));
      await const FeedingTimer().save(
        FeedingSession(
          babyId: 'milo',
          sideName: 'left',
          startedAt: since,
          runningSince: since,
        ),
      );
      final repository = await _repository();
      await _openHome(tester, repository);
      expect(find.textContaining('00:12:0'), findsOneWidget);
      await _tap(tester, find.byType(ActiveFeedingBanner));
      await _tap(tester, find.text('Arrêter'));
      await _tap(tester, find.text('Arrêter').last);
      await _tap(tester, find.text(_validate));
      final saved = repository.events.single;
      expect(saved.durationSeconds, inInclusiveRange(720, 730));
      expect(
        saved.startedAt.millisecondsSinceEpoch,
        since.millisecondsSinceEpoch,
      );
    });

    testWidgets('confirme avant de perdre un minuteur en modification', (
      tester,
    ) async {
      _screen(tester);
      final repository = await _repository([
        _event(
          'f',
          BabyEventType.breastfeeding,
          DateTime.now().subtract(const Duration(hours: 1)),
          seconds: 754,
        ),
      ]);
      await _openHome(tester, repository);
      await _tap(tester, find.text('Journal'));
      await _tap(tester, find.byTooltip('Actions sur l’événement'));
      await _tap(tester, find.text('Modifier'));

      // Valider la durée sans la changer garde les secondes.
      await _tap(tester, find.byTooltip('Modifier la durée'));
      await _tap(tester, find.text('Valider'));
      expect(find.text('00:12:34'), findsOneWidget);

      await tester.tap(find.text('Démarrer'));
      await tester.pump();
      await _tap(tester, find.byTooltip('Retour'));
      expect(find.text('Quitter sans valider ?'), findsOneWidget);
      await _tap(tester, find.text('Quitter'));
      expect(repository.events.single.durationSeconds, 754);
      expect(await const FeedingTimer().activeSession(), isNull);
    });
  });

  group('tirage', () {
    testWidgets('une séance terminée depuis des heures reste à valider', (
      tester,
    ) async {
      _screen(tester);
      await const PumpingGuide().start(
        DateTime.now().subtract(const Duration(hours: 9)),
        const PumpingPlan(),
        babyId: 'milo',
        sideName: 'left',
      );
      final repository = await _repository();
      await _openHome(tester, repository);
      expect(find.text('Tirage terminé'), findsOneWidget);
      await _tap(tester, find.byType(ActivePumpingBanner));
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await _tap(tester, find.text(_validate));
      expect(repository.events.single.durationSeconds, 15 * 60);
      expect(find.byType(ActivePumpingBanner), findsNothing);
    });

    testWidgets('une séance arrêtée garde sa durée, puis s’abandonne', (
      tester,
    ) async {
      _screen(tester);
      final start = DateTime.now().subtract(const Duration(minutes: 7));
      await const PumpingGuide().start(
        start,
        const PumpingPlan(),
        babyId: 'milo',
        sideName: 'left',
      );
      final repository = await _repository();
      await _openHome(tester, repository);
      await _tap(tester, find.byType(ActivePumpingBanner));
      await _tap(tester, find.text('Arrêter'));
      await _tap(tester, find.text('Arrêter').last);
      await _tap(tester, find.byTooltip('Retour'));
      expect(find.text('Tirage terminé'), findsOneWidget);

      await _tap(tester, find.byType(ActivePumpingBanner));
      expect(find.textContaining('00:05:0'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Abandonner la séance'));
      await _tap(tester, find.text('Abandonner'));
      expect(find.byType(ActivePumpingBanner), findsNothing);
      expect(repository.events, isEmpty);
    });

    testWidgets('arrêter pendant la préparation ne laisse rien à valider', (
      tester,
    ) async {
      _screen(tester);
      final repository = await _repository();
      await _openHome(tester, repository);
      await _tap(tester, find.text('Tirage'));
      await tester.tap(find.text('Démarrer'));
      await tester.pump();
      // Pas moins de 5 min, même pendant la préparation.
      for (var i = 0; i < 20; i++) {
        await tester.tap(find.text('− 1 min'));
        await tester.pump();
      }
      expect(find.text('Tirage · 5 min'), findsOneWidget);
      await _tap(tester, find.text('Arrêter'));
      expect(find.textContaining('n’a pas encore commencé'), findsOneWidget);
      await _tap(tester, find.text('Arrêter').last);
      await _tap(tester, find.byTooltip('Retour'));
      expect(find.byType(ActivePumpingBanner), findsNothing);
    });

    testWidgets('la séance d’un autre enfant est signalée et protégée', (
      tester,
    ) async {
      _screen(tester);
      final repository = await _repository();
      await repository.addBaby(_lea);
      expect(repository.activeBaby!.id, 'lea');
      await const PumpingGuide().start(
        DateTime.now(),
        const PumpingPlan(),
        babyId: 'milo',
        sideName: 'left',
      );
      await _openHome(tester, repository);
      expect(find.text('Préparation au tirage · Milo'), findsOneWidget);
      await _tap(tester, find.text('Tirage'));
      expect(find.text('Séance en cours pour Milo'), findsOneWidget);
      await _tap(tester, find.text('Ouvrir la séance'));
      expect(repository.activeBaby!.id, 'milo');
      expect(find.text('Arrêter'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('données', () {
    test('un événement illisible n’efface pas les autres', () async {
      final now = DateTime.now();
      await _repository([
        for (var i = 0; i < 5; i++) _event('$i', BabyEventType.bottle, now),
      ]);
      final preferences = await SharedPreferences.getInstance();
      List<dynamic> stored() =>
          jsonDecode(preferences.getString(eventsStorageKey)!) as List<dynamic>;
      final events = stored();
      (events[2] as Map)['startedAt'] = 'illisible';
      (events[3] as Map)['type'] = 'bain';
      await preferences.setString(eventsStorageKey, jsonEncode(events));

      final reloaded = BabyRepository(preferences: preferences);
      await reloaded.init();
      expect(reloaded.events, hasLength(3));
      await reloaded.saveEvent(_event('n', BabyEventType.bottle, now));
      expect(stored(), hasLength(6));
      expect(jsonEncode(stored()), contains('"bain"'));
    });

    test('un stockage entièrement illisible est mis de côté', () async {
      SharedPreferences.setMockInitialValues({eventsStorageKey: '[{"id":'});
      await _repository([_event('n', BabyEventType.bottle, DateTime.now())]);
      final preferences = await SharedPreferences.getInstance();
      expect(preferences.getString('${eventsStorageKey}_illisible'), '[{"id":');
    });

    test('refuse une sauvegarde avec un type inconnu', () async {
      final repository = await _repository([
        _event('a', BabyEventType.bottle, DateTime.now()),
      ]);
      final content = repository.exportJson().replaceAll('"bottle"', '"bain"');
      expect(
        () => repository.parseBackupData(content),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('bain'),
          ),
        ),
      );
    });

    test('modifie et supprime un aliment créé', () async {
      final repository = await _repository();
      final food = await repository.addCustomFood(
        name: 'Crakers',
        category: FoodCategory.starches,
      );
      await repository.updateCustomFood(
        Food(
          id: food.id,
          name: 'Crackers',
          category: FoodCategory.starches,
          allergens: const {Allergen.gluten},
        ),
      );
      expect(repository.foodById(food.id).name, 'Crackers');
      await repository.deleteCustomFood(food.id);
      expect(repository.foodById(food.id).name, 'Aliment supprimé');
    });
  });

  testWidgets('le journal remonte au-delà de 30 jours', (tester) async {
    _screen(tester);
    final repository = await _repository([
      _event(
        'old',
        BabyEventType.weight,
        DateTime.now().subtract(const Duration(days: 100)),
        measurement: 4,
      ),
    ]);
    await _openHome(tester, repository);
    await _tap(tester, find.text('Journal'));
    expect(find.text('Aucun événement'), findsOneWidget);
    await _tap(tester, find.text('Voir plus ancien'));
    expect(find.text('4,00 kg'), findsOneWidget);
    expect(find.text('Voir plus ancien'), findsNothing);
  });

  testWidgets('modifie puis supprime un profil', (tester) async {
    _screen(tester);
    final repository = await _repository([
      _event('b', BabyEventType.bottle, DateTime.now()),
    ]);
    await repository.addBaby(_lea);
    await repository.setActiveBaby('milo');
    await _openHome(tester, repository);
    await _menu(tester, 'Modifier Milo');
    await tester.enterText(find.byType(TextFormField), 'Émile');
    await _tap(tester, find.text('Enregistrer'));
    expect(find.text('Bonjour, Émile'), findsOneWidget);
    expect(repository.eventsForBaby('milo'), hasLength(1));

    await _menu(tester, 'Modifier Émile');
    await _tap(tester, find.text('Supprimer ce profil'));
    await _tap(tester, find.text('Supprimer'));
    expect(find.text('Bonjour, Léa'), findsOneWidget);
    expect(repository.events, isEmpty);
  });

  testWidgets('corrige un aliment créé depuis sa fiche', (tester) async {
    _screen(tester);
    final repository = await _repository();
    await repository.addCustomFood(
      name: 'Zzcrakers',
      category: FoodCategory.starches,
    );
    await _openHome(tester, repository);
    await _tap(tester, find.text('Diversité'));
    await tester.enterText(find.byType(TextField), 'zzcra');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Zzcrakers'));
    await tester.ensureVisible(find.text('Modifier l’aliment'));
    await _tap(tester, find.text('Modifier l’aliment'));
    await tester.enterText(
      find
          .descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextField),
          )
          .first,
      'Zzcrackers',
    );
    await _tap(tester, find.text('Enregistrer'));
    expect(find.text('Zzcrackers'), findsOneWidget);
  });

  testWidgets('l’accueil compte les repas de diversification', (tester) async {
    _screen(tester);
    final repository = await _repository([
      _event(
        'm',
        BabyEventType.meal,
        DateTime.now(),
        foods: const [MealFood(foodId: 'ciqual_20053')],
      ),
    ]);
    await _openHome(tester, repository);
    expect(find.text('À l’instant'), findsOneWidget);
    expect(find.text('Dernier repas il y a'), findsNothing);
    expect(find.text('1'), findsOneWidget);
  });

  for (final scale in [1.0, 1.3, 1.6, 2.0]) {
    testWidgets('rien ne déborde avec un texte à $scale', (tester) async {
      _screen(tester, const Size(360, 740));
      final now = DateTime.now();
      final repository = await _repository();
      final pages = [
        HomePage(
          key: UniqueKey(),
          repository: repository,
          updateChannel: UpdateChannel.stable,
          onUpdateChannelChanged: (_) {},
        ),
        for (final type in BabyEventType.values)
          EventEditorPage(key: UniqueKey(), babyId: 'milo', type: type),
      ];
      for (final page in pages) {
        await tester.pumpWidget(_app(page, textScale: scale));
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull, reason: '$page');
      }
      await const PumpingGuide().start(now, const PumpingPlan());
      for (final page in [
        pages.first,
        EventEditorPage(
          key: UniqueKey(),
          babyId: 'milo',
          type: BabyEventType.pumping,
        ),
      ]) {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(_app(page, textScale: scale));
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull, reason: 'séance, $page');
      }
      await tester.pumpWidget(const SizedBox());
    });
  }

  group('téléchargement', () {
    const release = GitHubRelease(
      tagName: 'v9.0.0+1',
      downloadUrl: 'https://example.com/app.apk',
      body: '',
    );

    Future<void> open(WidgetTester tester, http.Client client) async {
      final checker = UpdateChecker(owner: 'o', repo: 'r', client: client);
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => checker.downloadAndInstall(
                context,
                release,
                onInstallComplete: () {},
              ),
              child: const Text('go'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('go'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('un échec est affiché et peut être réessayé', (tester) async {
      var calls = 0;
      await open(
        tester,
        MockClient((_) async {
          calls++;
          return http.Response('', 500);
        }),
      );
      expect(find.textContaining('a échoué'), findsOneWidget);
      expect(find.text('Téléchargement terminé.'), findsNothing);
      await _tap(tester, find.text('Réessayer'));
      expect(calls, 2);
      await _tap(tester, find.text('Fermer'));
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('annuler coupe la connexion', (tester) async {
      final client = _PendingClient();
      await open(tester, client);
      await tester.tap(find.text('Annuler'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(client.closed, isTrue);
      await tester.pump(const Duration(minutes: 2));
    });
  });
}

class _PendingClient extends http.BaseClient {
  bool closed = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      Completer<http.StreamedResponse>().future;

  @override
  void close() => closed = true;
}
