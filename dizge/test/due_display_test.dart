import 'package:dizge/core/due_labels.dart';
import 'package:dizge/core/time_grid.dart';
import 'package:dizge/data/app_store.dart';
import 'package:dizge/models/task.dart';
import 'package:dizge/screens/monthly_view_screen.dart';
import 'package:dizge/screens/todos_screen.dart';
import 'package:dizge/screens/week_view_screen.dart';
import 'package:dizge/theme.dart';
import 'package:dizge/widgets/due_badge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// T5 — son gün her ekranda görünür (son-gün planı S4).
void main() {
  setUp(TaskRepository.all.clear);

  final today = Task.dayKey(DateTime.now());

  Task task(
    String title, {
    DateTime? date,
    DateTime? due,
    bool inPool = false,
    Repeat repeat = const Repeat.once(),
  }) => Task(
    title: title,
    color: Colors.blue,
    date: date ?? today,
    dueDate: due,
    inPool: inPool,
    repeat: repeat,
  );

  group('metinler', () {
    test('bugün, yarın, tarih ve gecikme', () {
      final d = DateTime(2026, 9, 27);
      expect(dueShortLabel(d, d), 'Bugün');
      expect(dueShortLabel(d.add(const Duration(days: 1)), d), 'Yarın');
      expect(dueShortLabel(DateTime(2026, 10, 3), d), '3 Eki');
      final late = task('x', due: DateTime(2026, 9, 25));
      expect(dueBadgeLabel(late, d), '2 gün geçti');
    });
  });

  group('tasksDueOn', () {
    test('havuzdakini sayar; biteni ve rutini saymaz', () {
      final store = AppStore()..activeGroupId = '*all*';
      final due = today.add(const Duration(days: 3));
      final pooled = task('Havuzda', due: due, inPool: true);
      final done = task('Bitti', due: due)..setDone(today, true);
      final routine = task(
        'Rutin',
        due: due,
        repeat: const Repeat(RepeatType.daily),
      );
      for (final t in [pooled, done, routine]) {
        store.addTask(t);
      }

      expect(store.tasksDueOn(due).map((t) => t.title), ['Havuzda']);
    });
  });

  testWidgets('rozet: geçen son gün tehlike renginde ve metinle', (
    tester,
  ) async {
    final late = task('Rapor', due: today.subtract(const Duration(days: 2)));
    await pumpApp(tester, Scaffold(body: DueBadge(task: late)));

    final text = tester.widget<Text>(find.text('2 gün geçti'));
    final ctx = tester.element(find.byType(DueBadge));
    expect(text.style!.color, ctx.colors.danger);
  });

  testWidgets('rozet: son gün yoksa hiçbir şey çizmez', (tester) async {
    await pumpApp(tester, Scaffold(body: DueBadge(task: task('Boş'))));
    expect(find.byIcon(Ic.flagFill), findsNothing);
  });

  testWidgets('Yapılacaklar satırında son gün yazar', (tester) async {
    useScreenSize(tester, const Size(1400, 1000));
    await pumpApp(
      tester,
      const TodosScreen(),
      seed: (s) =>
          s.addTask(task('Vergi', due: today.add(const Duration(days: 1)))),
    );
    expect(find.text('Yarın'), findsOneWidget);
  });

  testWidgets('aylık hücre havuzdaki işin son gününü gösterir', (tester) async {
    useScreenSize(tester, const Size(1400, 1000));
    final pooled = task('Kira', due: DateTime(2026, 8, 12), inPool: true);
    await pumpApp(
      tester,
      MonthlyViewScreen(initialMonth: DateTime(2026, 8, 1)),
      seed: (s) => s.addTask(pooled),
    );

    // Havuz paneli kapalı; görünen tek "Kira" hücredeki ⚑ satırı.
    expect(find.text('Kira'), findsOneWidget);
    // Bayrak simgesi bayram işaretinde de var (aylık hücre artık bayramı
    // simge + adla gösteriyor); son gün bayrağı "Kira" satırının içinde.
    expect(
      find.descendant(
        of: find
            .ancestor(of: find.text('Kira'), matching: find.byType(Row))
            .first,
        matching: find.byIcon(Ic.flagFill),
      ),
      findsOneWidget,
    );
  });

  testWidgets('haftalık başlık son günü olan günde ⚑ gösterir', (tester) async {
    useScreenSize(tester, const Size(1400, 1000));
    final wed = mondayOf(DateTime.now()).add(const Duration(days: 2));
    await pumpApp(
      tester,
      const WeekViewScreen(),
      seed: (s) => s.addTask(task('Beyanname', due: wed, inPool: true)),
    );

    expect(find.byIcon(Ic.flagFill), findsOneWidget);
    expect(find.byTooltip('⚑ Beyanname'), findsOneWidget);
  });
}
