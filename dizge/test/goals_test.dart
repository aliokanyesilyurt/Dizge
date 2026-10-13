import 'package:dizge/core/goal_progress.dart';
import 'package:dizge/data/app_store.dart';
import 'package:dizge/models/node.dart';
import 'package:dizge/models/task.dart';
import 'package:dizge/screens/goals_screen.dart';
import 'package:dizge/widgets/goal_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// Hedefler (renk-bolum-hedef planı H0–H3): adımı programa yazmak doluluğu
/// artırır, takvimde tamamlamak adımı bitirir.
void main() {
  setUp(TaskRepository.all.clear);

  Task stepTask(Note goal, GoalStep step, {bool pool = false}) => Task(
    title: stepTaskTitle(goal, step),
    color: Colors.teal,
    date: DateTime(2026, 10, 14),
    startHour: 14,
    inPool: pool,
    goalId: goal.id,
    stepId: step.id,
  );

  group('H0 — model', () {
    test('yapıştırılan satırlardan adımlar; madde işaretleri atılır', () {
      final steps = Goal.parseLines(
        '1. Vektörler\n- Kuvvet\n\n  • Newton\n[ ] Enerji\n2) İş',
      );
      expect(steps.map((s) => s.title), [
        'Vektörler',
        'Kuvvet',
        'Newton',
        'Enerji',
        'İş',
      ]);
      expect(steps.map((s) => s.id).toSet().length, 5);
    });

    test('hedef not olarak gidip gelir; gövde adımların listesi', () {
      final goal = Goal(
        color: const Color(0xFF38BDF8),
        steps: [
          GoalStep(title: 'A'),
          GoalStep(title: 'B'),
        ],
      );
      final note = Note(title: 'Fizik', body: goal.bodyFor(), goal: goal);

      final back = Note.fromJson(note.toJson());
      expect(back.isGoal, isTrue);
      expect(back.goal!.steps, goal.steps);
      expect(back.goal!.color, goal.color);
      expect(back.body, '- A\n- B');
      expect(Note.fromJson(Note(title: 'düz').toJson()).isGoal, isFalse);
    });

    test('işin hedef bağı JSON\'da kalır, kopyaya geçmez', () {
      final t = Task(
        title: 'x',
        color: Colors.teal,
        date: DateTime(2026, 10, 14),
        goalId: 'g',
        stepId: 's',
      );
      final back = Task.fromJson(t.toJson());
      expect((back.goalId, back.stepId), ('g', 's'));
      expect(t.copy().stepId, 's');
      expect(t.duplicateTo(DateTime(2026, 10, 15)).stepId, isNull);
    });
  });

  group('H3 — doluluk', () {
    late Note goal;
    late List<GoalStep> steps;

    setUp(() {
      steps = [
        for (final t in ['A', 'B', 'C', 'D']) GoalStep(title: t),
      ];
      goal = Note(
        title: 'Fizik',
        goal: Goal(color: Colors.teal, steps: steps),
      );
    });

    test('yazılmamış hedef boş; sıradaki ilk adım', () {
      final p = progressOf(goal, const []);
      expect((p.done, p.planned, p.total), (0, 0, 4));
      expect(p.next, steps[0]);
      expect(p.finished, isFalse);
    });

    test('programa yazılan adım çizgili, biten dolu; sıradaki ilerler', () {
      final a = stepTask(goal, steps[0])
        ..completedOn.add(DateTime(2026, 10, 14));
      final b = stepTask(goal, steps[1]);
      final p = progressOf(goal, [a, b]);

      expect(p.steps.map((s) => s.state), [
        GoalStepState.done,
        GoalStepState.planned,
        GoalStepState.waiting,
        GoalStepState.waiting,
      ]);
      expect(p.doneFraction, 0.25);
      expect(p.plannedFraction, 0.25);
      expect(p.next, steps[2]);
    });

    test('havuzdaki iş adımı programa yazılmış saymaz', () {
      final p = progressOf(goal, [stepTask(goal, steps[0], pool: true)]);
      expect(p.steps.first.state, GoalStepState.waiting);
    });

    test('başka hedefin işi sayılmaz', () {
      final other = Note(
        title: 'Kimya',
        goal: const Goal(color: Colors.red),
      );
      final t = stepTask(other, steps[0]);
      expect(progressOf(goal, [t]).planned, 0);
    });

    test('bütün adımlar bitince hedef tamamlanır', () {
      final tasks = [
        for (final s in steps)
          stepTask(goal, s)..completedOn.add(DateTime(2026, 10, 14)),
      ];
      expect(progressOf(goal, tasks).finished, isTrue);
    });
  });

  group('H1 — depo', () {
    test('hedef notlar listesinde değil, hedefler listesinde', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final store = container.read(appStoreProvider);

      store.addNote(Note(title: 'Düz not'));
      final g = store.addGoal(
        ' Fizik ',
        Goal(
          color: Colors.teal,
          steps: [GoalStep(title: 'A')],
        ),
      );

      expect(container.read(notesProvider).map((n) => n.title), ['Düz not']);
      expect(container.read(goalsProvider).single.id, g.id);
      expect(g.title, 'Fizik');
      expect(g.body, '- A');
    });
  });

  group('H1–H2 — ekran', () {
    Finder next(String title) =>
        find.text('Sıradaki: $title', findRichText: true);

    Future<ProviderContainer> pumpGoals(
      WidgetTester tester, {
      void Function(AppStore)? seed,
    }) async {
      useScreenSize(tester, const Size(420, 900));
      return pumpApp(tester, const GoalsScreen(), seed: seed);
    }

    testWidgets('boş ekranda hedef kurulur, adımlar sırayla görünür', (
      tester,
    ) async {
      final container = await pumpGoals(tester);

      await tester.tap(find.text('Hedef kur'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('goal-title')),
        'YKS Fizik',
      );
      await tester.enterText(
        find.byKey(const ValueKey('goal-steps')),
        'Vektörler\nKuvvet\nNewton',
      );
      await tester.pump();
      await tester.tap(find.text('Kur'));
      await tester.pumpAndSettle();

      expect(container.read(goalsProvider).single.goal!.steps.length, 3);
      expect(find.text('YKS Fizik'), findsOneWidget);
      expect(find.text('0 / 3'), findsOneWidget);
      expect(next('Vektörler'), findsOneWidget);
    });

    testWidgets('"Programa ekle" adımı başlığıyla yazar, sıradaki ilerler, '
        'tamamlanınca dolar', (tester) async {
      late Note goal;
      final container = await pumpGoals(
        tester,
        seed: (store) => goal = store.addGoal(
          'Fizik',
          Goal(
            color: Colors.teal,
            steps: [
              GoalStep(title: 'Vektörler'),
              GoalStep(title: 'Kuvvet'),
            ],
          ),
        ),
      );
      final store = container.read(appStoreProvider);

      await tester.tap(find.text('Programa ekle'));
      await tester.pumpAndSettle();
      // Başlık hazır geliyor; Enter kaydeder.
      expect(find.text('Fizik · Vektörler'), findsOneWidget);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      final task = store.tasks.single;
      expect(task.goalId, goal.id);
      expect(task.stepId, goal.goal!.steps.first.id);
      expect(task.color, Colors.teal);
      expect(next('Kuvvet'), findsOneWidget); // sıradaki ilerledi
      expect(find.text('0 / 2'), findsOneWidget);

      store.setTaskDone(task, task.date, true);
      await tester.pumpAndSettle();
      expect(find.text('1 / 2'), findsOneWidget);

      // İş silinirse adım yeniden bekliyor olur.
      store.removeTask(task);
      await tester.pumpAndSettle();
      expect(find.text('0 / 2'), findsOneWidget);
      expect(next('Vektörler'), findsOneWidget);
    });

    testWidgets('biten hedef gizlenir, anahtarla görünür', (tester) async {
      await pumpGoals(
        tester,
        seed: (store) {
          final g = store.addGoal(
            'Bitti',
            Goal(
              color: Colors.teal,
              steps: [GoalStep(title: 'A')],
            ),
          );
          store.addTask(
            stepTask(g, g.goal!.steps.single)
              ..completedOn.add(DateTime(2026, 10, 14)),
          );
        },
      );

      expect(find.text('Bitti'), findsNothing);
      await tester.tap(find.textContaining('Biten hedefleri göster'));
      await tester.pumpAndSettle();
      expect(find.text('Bitti'), findsOneWidget);
      expect(find.text('Tamamlandı'), findsOneWidget);
    });

    testWidgets('düzenlemede adı değişmeyen adım kimliğini korur', (
      tester,
    ) async {
      late Note goal;
      final container = await pumpGoals(
        tester,
        seed: (store) => goal = store.addGoal(
          'Fizik',
          Goal(
            color: Colors.teal,
            steps: [
              GoalStep(title: 'A'),
              GoalStep(title: 'B'),
            ],
          ),
        ),
      );
      final ids = {for (final s in goal.goal!.steps) s.title: s.id};

      await tester.tap(find.text('Fizik')); // kartı aç
      await tester.pumpAndSettle();
      await tester.tap(find.text('Düzenle'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('goal-steps')),
        'B\nA\nC',
      );
      await tester.pump();
      await tester.tap(find.text('Kaydet'));
      await tester.pumpAndSettle();

      final steps = container.read(goalsProvider).single.goal!.steps;
      expect(steps.map((s) => s.title), ['B', 'A', 'C']);
      expect(steps[0].id, ids['B']);
      expect(steps[1].id, ids['A']);
      expect(ids.values, isNot(contains(steps[2].id)));
    });
  });

  testWidgets('GoalSheet boş başlıkla kaydetmez', (tester) async {
    await pumpApp(tester, const Scaffold(body: GoalSheet()));
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNull);
  });
}
