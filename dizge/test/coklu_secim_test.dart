import 'dart:math' as math;

import 'package:dizge/core/task_selection.dart';
import 'package:dizge/core/time_grid.dart';
import 'package:dizge/data/app_store.dart';
import 'package:dizge/models/task.dart';
import 'package:dizge/screens/day_view_screen.dart';
import 'package:dizge/screens/monthly_view_screen.dart';
import 'package:dizge/screens/week_view_screen.dart';
import 'package:dizge/widgets/day_pie_chart.dart';
import 'package:dizge/widgets/selection/selection_scope.dart';
import 'package:dizge/widgets/week_grid/event_block.dart';
import 'package:dizge/widgets/week_time_grid.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// Çoklu seçim planı (18 Aralık): Ctrl + tık, kutu çizme, seçim çubuğu,
/// kısayollar ve seçilenleri birlikte taşıma.
void main() {
  setUp(TaskRepository.all.clear);

  Task task(
    String title,
    DateTime date, {
    double? start = 1.0,
    double duration = 1.0,
    Repeat repeat = const Repeat.once(),
  }) => Task(
    title: title,
    color: const Color(0xFF38BDF8),
    date: date,
    startHour: start,
    durationHours: duration,
    repeat: repeat,
  );

  Future<void> withCtrl(
    WidgetTester tester,
    Future<void> Function() body,
  ) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await body();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  }

  /// Fareyle [from]'dan [to]'ya adım adım sürükler (sol tuş).
  Future<void> mouseDrag(WidgetTester tester, Offset from, Offset to) async {
    final g = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
    for (var i = 1; i <= 10; i++) {
      await g.moveTo(Offset.lerp(from, to, i / 10)!);
      await tester.pump();
    }
    await g.up();
    await tester.pumpAndSettle();
  }

  // --- Model -----------------------------------------------------------------

  group('TaskSelection', () {
    final day = DateTime(2026, 7, 20);

    test(
      'Ctrl + tık ekler, ikincisi çıkarır; aynı rutin günlere göre ayrı',
      () {
        final sel = TaskSelection();
        final routine = task(
          'Koşu',
          day,
          repeat: const Repeat(RepeatType.daily),
        );

        sel.toggle(routine, day);
        sel.toggle(routine, day.add(const Duration(days: 1)));
        expect(sel.length, 2);
        expect(sel.taskIds, {routine.id});

        sel.toggle(routine, day);
        expect(sel.contains(routine, day), isFalse);
        expect(sel.length, 1);
      },
    );

    test('aynı küme yeniden yazılınca haber vermez', () {
      final sel = TaskSelection();
      final a = task('A', day);
      var notified = 0;
      sel.addListener(() => notified++);

      sel.replaceWith([(task: a, day: day)]);
      sel.replaceWith([(task: a, day: DateTime(2026, 7, 20, 15))]);
      expect(notified, 1, reason: 'gün saatten bağımsız aynı anahtar');

      sel.clear();
      sel.clear();
      expect(notified, 2);
    });

    test('prune görünmeyenleri düşürür', () {
      final sel = TaskSelection();
      final a = task('A', day);
      final b = task('B', day);
      sel.replaceWith([(task: a, day: day), (task: b, day: day)]);

      sel.prune((t, _) => t.id == a.id);
      expect(sel.taskIds, {a.id});
    });
  });

  // --- Birlikte kaydırma (S4) ------------------------------------------------

  group('shiftTasks', () {
    final mon = DateTime(2026, 7, 20);
    final tue = DateTime(2026, 7, 21);
    final wed = DateTime(2026, 7, 22);

    test('tek günlük işler gün ve saatçe aynı farkla kayar', () {
      final store = AppStore();
      final a = task('A', mon, start: 9);
      final b = task('B', tue, start: null); // saatsiz
      store
        ..addTask(a)
        ..addTask(b);

      final changed = store.shiftTasks(
        [(task: a, day: mon), (task: b, day: tue)],
        dayDelta: 1,
        hourDelta: 2,
      );

      expect(changed, hasLength(2));
      expect(a.date, tue);
      expect(a.startHour, 11);
      expect(b.date, wed);
      expect(b.startHour, isNull, reason: 'saatsiz iş saatsiz kalır');
    });

    test('saat gün sonunu taşmaz', () {
      final store = AppStore();
      final a = task('A', mon, start: 22, duration: 1);
      store.addTask(a);

      store.shiftTasks([(task: a, day: mon)], dayDelta: 0, hourDelta: 5);

      expect(a.startHour, 23);
    });

    test('haftalık rutinde yalnız seçilen haftagünleri kayar', () {
      final store = AppStore();
      final r = task(
        'Ders',
        mon,
        start: 9,
        repeat: const Repeat(RepeatType.weekly, weekdays: {1, 3, 5}),
      );
      store.addTask(r);

      store.shiftTasks(
        [(task: r, day: mon), (task: r, day: wed)],
        dayDelta: 1,
        hourDelta: 1,
      );

      expect(r.repeat.weekdays, {2, 4, 5});
      expect(r.startHour, 10, reason: 'saat bir kez kayar, iki kez değil');
    });

    test('günlük rutinde gün kayması yok sayılır, saat kayar', () {
      final store = AppStore();
      final r = task(
        'Koşu',
        mon,
        start: 7,
        repeat: const Repeat(RepeatType.daily),
      );
      store.addTask(r);

      store.shiftTasks([(task: r, day: tue)], dayDelta: 2, hourDelta: 1);

      expect(r.date, mon);
      expect(r.startHour, 8);
    });

    test('aylıktaki gibi rutinler dışarıda bırakılabilir', () {
      final store = AppStore();
      final r = task(
        'Ders',
        mon,
        start: 9,
        repeat: const Repeat(RepeatType.weekly, weekdays: {1}),
      );
      final a = task('A', mon, start: 9);
      store
        ..addTask(r)
        ..addTask(a);

      final changed = store.shiftTasks(
        [(task: r, day: mon), (task: a, day: mon)],
        dayDelta: 2,
        hourDelta: 0,
        includeRoutines: false,
      );

      expect(changed, [a]);
      expect(r.repeat.weekdays, {1});
      expect(a.date, wed);
    });

    test('gün içinde birkaç kez olan işin saatine dokunulmaz', () {
      final store = AppStore();
      final m = task('İlaç', mon, start: 8)..timesOfDay = [8, 14, 20];
      store.addTask(m);

      store.shiftTasks([(task: m, day: mon)], dayDelta: 1, hourDelta: 1);

      expect(m.date, tue);
      expect(m.startHour, 8);
    });
  });

  // --- Haftalık ızgara (S2, S4) ---------------------------------------------

  group('haftalık ızgara', () {
    final monday = DateTime(2026, 7, 20);
    const metrics = GridMetrics(hourHeight: 60);

    Future<_Rec> pumpGrid(
      WidgetTester tester,
      TaskSelection sel,
      Map<int, List<Task>> byDay,
    ) async {
      useScreenSize(tester, const Size(800, 600));
      final rec = _Rec();
      await tester.pumpWidget(
        testApp(
          home: Scaffold(
            body: SelectionScope(
              selection: sel,
              child: WeekTimeGrid(
                monday: monday,
                tasksByDay: List.generate(7, (i) => byDay[i] ?? const []),
                metrics: metrics,
                today: monday,
                onTapTask: (_, _) {},
                onTapEmpty: (d, h) => rec.emptyTap = (d, h),
                onToggleDone: (_, _, _) {},
                onMove: (t, d, h) => rec.moved = (t, d, h),
                onResize: (_, _) {},
                onDuplicate: (_, _) {},
                onDelete: (_, _) {},
                onMoveGroup: (t, from, to, h) => rec.group = (t, from, to, h),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return rec;
    }

    Rect blockRect(WidgetTester tester, String title) => tester.getRect(
      find.ancestor(of: find.text(title), matching: find.byType(EventBlock)),
    );

    testWidgets('Ctrl + tık seçer, önizleme açmaz', (tester) async {
      final sel = TaskSelection();
      final a = task('A', monday);
      await pumpGrid(tester, sel, {
        0: [a],
      });

      await withCtrl(tester, () async {
        await tester.tap(find.text('A'));
        await tester.pumpAndSettle();
      });

      expect(sel.contains(a, monday), isTrue);
      expect(find.text('Düzenle'), findsNothing);
      expect(find.byKey(const ValueKey('selected-mark')), findsOneWidget);

      // Düz tık eskisi gibi önizleme.
      await tester.tap(find.text('A'));
      await tester.pumpAndSettle();
      expect(find.text('Düzenle'), findsOneWidget);
    });

    testWidgets('boş alandan çizilen kutu değdiği blokları seçer', (
      tester,
    ) async {
      final sel = TaskSelection();
      final a = task('A', monday, start: 2);
      final b = task('B', monday.add(const Duration(days: 1)), start: 3);
      final c = task('C', monday.add(const Duration(days: 4)), start: 2);
      final rec = await pumpGrid(tester, sel, {
        0: [a],
        1: [b],
        4: [c],
      });

      final ra = blockRect(tester, 'A');
      final rb = blockRect(tester, 'B');
      // A'nın üstündeki boş saatten B'nin içine.
      await mouseDrag(
        tester,
        Offset(ra.left + 4, ra.top - 40),
        Offset(rb.left + 10, rb.top + 10),
      );

      expect(sel.length, 2);
      expect(sel.contains(a, monday), isTrue);
      expect(sel.contains(b, monday.add(const Duration(days: 1))), isTrue);
      expect(rec.emptyTap, isNull, reason: 'kutunun bitişi iş eklemez');
      expect(find.byKey(const ValueKey('marquee-rect')), findsNothing);
    });

    testWidgets('Ctrl ile çizilen kutu seçime ekler', (tester) async {
      final sel = TaskSelection();
      final a = task('A', monday, start: 2);
      final c = task('C', monday.add(const Duration(days: 4)), start: 2);
      await pumpGrid(tester, sel, {
        0: [a],
        4: [c],
      });
      sel.toggle(c, monday.add(const Duration(days: 4)));
      await tester.pump();

      final ra = blockRect(tester, 'A');
      await withCtrl(
        tester,
        () => mouseDrag(
          tester,
          Offset(ra.left + 4, ra.top - 40),
          Offset(ra.left + 10, ra.top + 10),
        ),
      );

      expect(sel.length, 2);
    });

    testWidgets('kısa sürükleme kutu değil tık: o saate iş ekler', (
      tester,
    ) async {
      final sel = TaskSelection();
      final a = task('A', monday, start: 2);
      final rec = await pumpGrid(tester, sel, {
        0: [a],
      });

      final ra = blockRect(tester, 'A');
      await mouseDrag(
        tester,
        Offset(ra.left + 4, ra.top - 40),
        Offset(ra.left + 7, ra.top - 40),
      );

      expect(sel.isEmpty, isTrue);
      expect(rec.emptyTap, isNotNull);
    });

    testWidgets('seçim varken boş alana tık yalnız seçimi bırakır', (
      tester,
    ) async {
      final sel = TaskSelection();
      final a = task('A', monday, start: 2);
      final rec = await pumpGrid(tester, sel, {
        0: [a],
      });
      sel.toggle(a, monday);
      await tester.pump();

      final ra = blockRect(tester, 'A');
      await tester.tapAt(Offset(ra.left + 4, ra.top - 40));
      await tester.pumpAndSettle();

      expect(sel.isEmpty, isTrue);
      expect(rec.emptyTap, isNull);
    });

    testWidgets('seçili blok sürüklenince grup taşıması bildirilir', (
      tester,
    ) async {
      final sel = TaskSelection();
      final a = task('A', monday, start: 2);
      final b = task('B', monday.add(const Duration(days: 1)), start: 4);
      final rec = await pumpGrid(tester, sel, {
        0: [a],
        1: [b],
      });
      sel
        ..toggle(a, monday)
        ..toggle(b, monday.add(const Duration(days: 1)));
      await tester.pump();

      final ra = blockRect(tester, 'A');
      final rb = blockRect(tester, 'B');
      final column = rb.left - ra.left;
      final g = await tester.startGesture(ra.center);
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      await g.moveBy(Offset(column * 2, 60));
      await tester.pump();
      // İkinci bloğun hayaleti de çiziliyor.
      expect(find.text('B'), findsNWidgets(2));
      await g.up();
      await tester.pumpAndSettle();

      expect(rec.moved, isNull, reason: 'tek iş taşıması değil');
      expect(rec.group, isNotNull);
      final (anchor, from, to, hour) = rec.group!;
      expect(anchor, a);
      expect(from, monday);
      expect(to, monday.add(const Duration(days: 2)));
      expect(hour, 3);
    });

    testWidgets('seçimde olmayan blok tek başına taşınır', (tester) async {
      final sel = TaskSelection();
      final a = task('A', monday, start: 2);
      final b = task('B', monday.add(const Duration(days: 1)), start: 4);
      final c = task('C', monday.add(const Duration(days: 2)), start: 4);
      final rec = await pumpGrid(tester, sel, {
        0: [a],
        1: [b],
        2: [c],
      });
      sel
        ..toggle(b, monday.add(const Duration(days: 1)))
        ..toggle(c, monday.add(const Duration(days: 2)));
      await tester.pump();

      final g = await tester.startGesture(blockRect(tester, 'A').center);
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      await g.moveBy(const Offset(0, 60));
      await tester.pump();
      await g.up();
      await tester.pumpAndSettle();

      expect(rec.group, isNull);
      expect(rec.moved, isNotNull);
    });
  });

  // --- Ekranlar: çubuk ve kısayollar -----------------------------------------

  group('haftalık ekran', () {
    final monday = mondayOf(DateTime.now());
    final tuesday = monday.add(const Duration(days: 1));

    Future<(Task, Task)> pumpWeek(WidgetTester tester) async {
      useScreenSize(tester, const Size(1400, 1000));
      final a = task('Rapor yaz', monday, start: 10);
      final b = task('Fatura öde', tuesday, start: 11);
      await pumpApp(
        tester,
        const WeekViewScreen(),
        seed: (s) => s
          ..addTask(a)
          ..addTask(b),
      );
      return (a, b);
    }

    Future<void> selectBoth(WidgetTester tester) => withCtrl(tester, () async {
      await tester.tap(find.text('Rapor yaz'));
      await tester.pump();
      await tester.tap(find.text('Fatura öde'));
      await tester.pumpAndSettle();
    });

    Finder inBar(String text) => find.descendant(
      of: find.byKey(const ValueKey('selection-bar')),
      matching: find.text(text),
    );

    testWidgets('çubuk sayıyı gösterir, Tamamla hepsini bitirir', (
      tester,
    ) async {
      final (a, b) = await pumpWeek(tester);
      expect(find.byKey(const ValueKey('selection-bar')), findsNothing);

      await selectBoth(tester);
      expect(inBar('2 iş seçildi'), findsOneWidget);

      await tester.tap(inBar('Tamamla'));
      await tester.pumpAndSettle();

      expect(a.isDoneOn(monday), isTrue);
      expect(b.isDoneOn(tuesday), isTrue);
      expect(find.byKey(const ValueKey('selection-bar')), findsNothing);

      // Tek bildirim, tek geri alma.
      await tester.tap(find.text('Geri al'));
      await tester.pumpAndSettle();
      expect(a.isDoneOn(monday), isFalse);
      expect(b.isDoneOn(tuesday), isFalse);
    });

    testWidgets('Delete seçilenleri siler, geri alınır', (tester) async {
      final (a, b) = await pumpWeek(tester);
      await selectBoth(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();

      expect(TaskRepository.all.where((t) => t.id == a.id), isEmpty);
      expect(TaskRepository.all.where((t) => t.id == b.id), isEmpty);
      expect(find.text('2 iş silindi'), findsOneWidget);

      await tester.tap(find.text('Geri al'));
      await tester.pumpAndSettle();
      expect(TaskRepository.all.where((t) => t.id == a.id), hasLength(1));
    });

    testWidgets('Esc seçimi bırakır, Ctrl+A haftanın hepsini seçer', (
      tester,
    ) async {
      await pumpWeek(tester);
      await selectBoth(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('selection-bar')), findsNothing);

      await withCtrl(tester, () async {
        await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
        await tester.pumpAndSettle();
      });
      expect(inBar('2 iş seçildi'), findsOneWidget);
    });

    testWidgets('İptal et tek günlük işleri havuza alır', (tester) async {
      final (a, b) = await pumpWeek(tester);
      await selectBoth(tester);

      await tester.tap(inBar('İptal et'));
      await tester.pumpAndSettle();

      expect(a.inPool, isTrue);
      expect(b.inPool, isTrue);
      expect(find.text('2 iş iptal edildi'), findsOneWidget);
    });

    testWidgets('seçilenleri birlikte sürüklemek hepsini kaydırır', (
      tester,
    ) async {
      final (a, b) = await pumpWeek(tester);
      await selectBoth(tester);

      final ra = tester.getRect(
        find.ancestor(
          of: find.text('Rapor yaz'),
          matching: find.byType(EventBlock),
        ),
      );
      final rb = tester.getRect(
        find.ancestor(
          of: find.text('Fatura öde'),
          matching: find.byType(EventBlock),
        ),
      );
      final column = rb.left - ra.left;
      final g = await tester.startGesture(ra.center);
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      for (var i = 1; i <= 5; i++) {
        await g.moveBy(Offset(column * 2 / 5, 0));
        await tester.pump();
      }
      await g.up();
      await tester.pumpAndSettle();

      expect(a.date, monday.add(const Duration(days: 2)));
      expect(b.date, tuesday.add(const Duration(days: 2)));
      expect(a.startHour, 10);
      expect(b.startHour, 11);
      expect(find.text('2 iş taşındı'), findsOneWidget);
    });
  });

  group('aylık ekran', () {
    final aug3 = DateTime(2026, 8, 3);
    final aug5 = DateTime(2026, 8, 5);

    Future<(Task, Task)> pumpMonth(WidgetTester tester) async {
      useScreenSize(tester, const Size(1400, 1000));
      final a = task('Fatura öde', aug3, start: 14);
      final b = task('Rapor yaz', aug5, start: 9);
      await pumpApp(
        tester,
        MonthlyViewScreen(initialMonth: aug3),
        seed: (s) => s
          ..addTask(a)
          ..addTask(b),
      );
      return (a, b);
    }

    testWidgets(
      'Ctrl + tık satırı seçer, tamamlamaz',
      (tester) async {
        final (a, _) = await pumpMonth(tester);

        await withCtrl(tester, () async {
          await tester.tap(find.text('Fatura öde'));
          await tester.pumpAndSettle();
        });

        expect(a.isDoneOn(aug3), isFalse);
        expect(find.text('1 iş seçildi'), findsOneWidget);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );

    testWidgets(
      'hücre boşluğundan kutu çizip seçilenleri sürüklemek ikisini taşır',
      (tester) async {
        final (a, b) = await pumpMonth(tester);

        // 3 Ağustos hücresinin boş alt kısmından 5 Ağustos'un satırına.
        final cell3 = tester.getCenter(find.text('3'));
        await mouseDrag(
          tester,
          cell3 + const Offset(30, 70),
          tester.getCenter(find.text('Rapor yaz')),
        );
        expect(find.text('2 iş seçildi'), findsOneWidget);
        expect(a.isDoneOn(aug3), isFalse);

        // Birini bir gün sonraya sürükle: ikisi de bir gün kayar.
        final from = tester.getCenter(find.text('Fatura öde'));
        final to = tester.getCenter(find.text('4')) + const Offset(0, 30);
        await mouseDrag(tester, from, to);

        expect(a.date, DateTime(2026, 8, 4));
        expect(b.date, DateTime(2026, 8, 6));
        expect(a.startHour, 14, reason: 'saat yerinde');
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );
  });

  group('günlük ekran', () {
    final day = DateTime(2026, 7, 20);

    testWidgets('saat diskinde dilime Ctrl + tık işi seçer', (tester) async {
      useScreenSize(tester, const Size(1000, 1200));
      final a = task('Toplantı', day, start: 10, duration: 2);
      await pumpApp(
        tester,
        DayViewScreen(date: day),
        seed: (s) => s.addTask(a),
      );

      final disk = tester.getRect(find.byType(DayPieChart));
      // 11:00 yönü, kadranın yarıçapının yarısı kadar içeride.
      const angle = 11 / 24 * 2 * math.pi;
      final r = math.min(disk.width, disk.height) / 4;
      final point =
          disk.center + Offset(math.sin(angle) * r, -math.cos(angle) * r);

      await withCtrl(tester, () async {
        await tester.tapAt(point);
        await tester.pumpAndSettle();
      });

      expect(find.text('1 iş seçildi'), findsOneWidget);
      expect(find.text('Yeni iş'), findsNothing, reason: 'çubuk köşeyi alır');
    });

    test('taskAtHour üst üste binende kısa olanı seçer', () {
      final long = task('Uzun', day, start: 9, duration: 4);
      final short = task('Kısa', day, start: 10, duration: 1);
      expect(DayPieChart.taskAtHour([long, short], 10.5), short);
      expect(DayPieChart.taskAtHour([long, short], 12.5), long);
      expect(DayPieChart.taskAtHour([long, short], 15), isNull);
    });
  });
}

class _Rec {
  (DateTime, double)? emptyTap;
  (Task, DateTime, double)? moved;
  (Task, DateTime, DateTime, double)? group;
}
