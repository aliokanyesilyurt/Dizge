import 'package:dizge/core/holidays.dart';
import 'package:dizge/core/special_days.dart';
import 'package:dizge/models/task.dart';
import 'package:dizge/screens/day_view_screen.dart';
import 'package:dizge/screens/monthly_view_screen.dart';
import 'package:dizge/screens/week/untimed_row.dart';
import 'package:dizge/screens/week_view_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// Gün adı planı (A1–A3): bayram ya da doğum günü olan gün "boş" görünmez,
/// adı ekranda yazar — ipucunda değil.
void main() {
  setUp(TaskRepository.all.clear);

  final today = Task.dayKey(DateTime.now());

  /// Bugüne düşen bir doğum günü (yıllık özel gün).
  Task birthday(String name) => Task(
    title: name,
    date: DateTime(today.year - 1, today.month, today.day),
    color: const Color(0xFF3DD6A3),
    repeat: const Repeat(RepeatType.yearly),
    special: true,
  );

  group('A1 — aylık alt panel', () {
    testWidgets('doğum günü adı yazar, "Bu gün boş" demez', (tester) async {
      useScreenSize(tester, const Size(390, 844));
      await pumpApp(
        tester,
        const MonthlyViewScreen(),
        seed: (store) => store.addTask(birthday('Ece')),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Ece'), findsOneWidget);
      expect(find.text('Bu gün boş. Eklemek için +'), findsNothing);
      expect(find.text('Eklemek için +'), findsOneWidget);
    });

    testWidgets(
      'işaretsiz boş gün eskisi gibi "Bu gün boş"',
      (tester) async {
        useScreenSize(tester, const Size(390, 844));
        await pumpApp(tester, const MonthlyViewScreen());
        expect(find.text('Bu gün boş. Eklemek için +'), findsOneWidget);
        // Bugün gerçek bir bayrama denk gelirse bu sınama anlamsız.
      },
      skip: holidaysOn(today).isNotEmpty,
    );
  });

  group('A2 — haftalık "Saatsiz" şeridi', () {
    testWidgets('iş olmayan günde de doğum günü adıyla görünür', (
      tester,
    ) async {
      useScreenSize(tester, const Size(390, 844));
      await pumpApp(
        tester,
        const WeekViewScreen(),
        seed: (store) => store.addTask(birthday('Ece')),
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(DayMarkChip), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(DayMarkChip),
          matching: find.text('Ece'),
        ),
        findsOneWidget,
      );
    });

    Widget row(List<List<DayMark>> marks, {List<List<Task>>? tasks}) => testApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topCenter,
          child: UntimedRow(
            monday: DateTime(2026, 3, 16),
            tasksByDay: tasks ?? List.generate(7, (_) => <Task>[]),
            marksByDay: marks,
            energyLimit: null,
            onTapTask: (_, _) {},
            onToggle: (_, _) {},
          ),
        ),
      ),
    );

    DayMark holiday(String title) => DayMark(
      title: title,
      color: kOfficialHolidayColor,
      icon: Icons.nightlight_round,
      kind: DayMarkKind.official,
    );

    testWidgets('7 gün, 360 dp: uzun bayram adı taşmaz, iki işaret iki çip', (
      tester,
    ) async {
      useScreenSize(tester, const Size(360, 740));
      final marks = List.generate(7, (_) => <DayMark>[]);
      marks[3] = [holiday('Ramazan Bayramı arifesi')];
      marks[4] = [holiday('Ramazan Bayramı 1. gün'), holiday('Ece')];
      await tester.pumpWidget(row(marks));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(DayMarkChip), findsNWidgets(3));
    });

    testWidgets('ne iş ne işaret varsa şerit hiç çizilmez', (tester) async {
      await tester.pumpWidget(row(List.generate(7, (_) => <DayMark>[])));
      await tester.pumpAndSettle();
      expect(find.text('Saatsiz'), findsNothing);
    });
  });

  group('A3 — günlük', () {
    testWidgets('bayram arifesinde boş gün "İş yok."', (tester) async {
      // 19 Mart 2026: Ramazan Bayramı arifesi (ekran görüntüsündeki gün).
      await pumpApp(tester, DayViewScreen(date: DateTime(2026, 3, 19)));
      expect(find.text('Bu gün boş.'), findsNothing);
      expect(find.text('İş yok.'), findsOneWidget);
      expect(find.textContaining('Ramazan Bayramı'), findsWidgets);
    });
  });
}
