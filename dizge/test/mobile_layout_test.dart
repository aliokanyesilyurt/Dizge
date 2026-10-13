import 'package:dizge/models/task.dart';
import 'package:dizge/screens/app_shell.dart';
import 'package:dizge/screens/monthly_view_screen.dart';
import 'package:dizge/screens/week/daily_habit_strip.dart';
import 'package:dizge/screens/week/pool_panel.dart';
import 'package:dizge/widgets/week_time_grid.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// Telefondaki düzen (mobil düzen planı). Yatay telefon ~850 × 390.
void main() {
  setUp(TaskRepository.all.clear);

  group('M2: yatay telefonda haftalık', () {
    testWidgets('taşma yok, ızgaraya en az 200 dp kalıyor', (tester) async {
      useScreenSize(tester, const Size(850, 390));
      await pumpApp(tester, const AppShell());

      expect(tester.takeException(), isNull);
      final grid = tester.getSize(find.byType(WeekTimeGrid).first);
      expect(grid.height, greaterThanOrEqualTo(200));
    });

    testWidgets('havuz altta şerit değil, yanda ray', (tester) async {
      useScreenSize(tester, const Size(850, 390));
      await pumpApp(tester, const AppShell());

      expect(find.byType(PoolDrawer), findsNothing);
      expect(
        find.byType(PoolRail).evaluate().length +
            find.byType(PoolPanel).evaluate().length,
        1,
      );
    });

    testWidgets('hafta adı kısa ve yılsız, alışkanlık şeridi yok', (
      tester,
    ) async {
      useScreenSize(tester, const Size(850, 390));
      await pumpApp(tester, const AppShell());

      final now = DateTime.now();
      expect(find.textContaining('${now.year}'), findsNothing);
      expect(find.byType(DailyHabitStrip), findsNothing);
    });
  });

  testWidgets('dikey telefonda haftalık eskisi gibi: havuz altta', (
    tester,
  ) async {
    useScreenSize(tester, const Size(390, 850));
    await pumpApp(tester, const AppShell());
    // Açılış bölümü takvim; dikeyde haftalığa elle geçiliyor olabilir, bu
    // yüzden yalnız taşmanın olmadığına ve rayın gelmediğine bakılıyor.
    expect(tester.takeException(), isNull);
    expect(find.byType(NavigationRail), findsNothing);
  });

  group('aylık', () {
    Task task(String title, DateTime day, {double? hour}) => Task(
      title: title,
      color: Colors.teal,
      date: Task.dayKey(day),
      startHour: hour,
    );

    testWidgets('M3: telefonda ipucu satırı yok, genişte var', (tester) async {
      useScreenSize(tester, const Size(390, 844));
      await pumpApp(tester, const MonthlyViewScreen());
      expect(find.text('kaydırarak ayları gez'), findsNothing);

      useScreenSize(tester, const Size(1400, 1000));
      await tester.pumpAndSettle();
      expect(find.text('kaydırarak ayları gez'), findsOneWidget);
    });

    testWidgets('M4: genişte sığmayan işler "+N" olur', (tester) async {
      useScreenSize(tester, const Size(1400, 1000));
      final today = DateTime.now();
      await pumpApp(
        tester,
        const MonthlyViewScreen(),
        seed: (store) {
          for (var i = 0; i < 12; i++) {
            store.addTask(task('İş $i', today, hour: 8.0 + i * 0.5));
          }
        },
      );

      expect(tester.takeException(), isNull);
      expect(find.textContaining(RegExp(r'^\+\d+$')), findsOneWidget);
      expect(find.text('İş 11'), findsNothing);
    });

    testWidgets('M5: telefonda seçili günün işleri altta tam adıyla', (
      tester,
    ) async {
      useScreenSize(tester, const Size(390, 844));
      final today = DateTime.now();
      late Task math;
      final container = await pumpApp(
        tester,
        const MonthlyViewScreen(),
        seed: (store) {
          math = task('Matematik çalış', today, hour: 9);
          store.addTask(math);
        },
      );
      expect(container, isNotNull);

      // Bugün kendiliğinden seçili; ad hücrede değil listede, saatiyle.
      expect(find.text('Matematik çalış'), findsOneWidget);
      expect(find.text('09:00'), findsOneWidget);

      // Satıra dokunmak işi tamamlar.
      await tester.tap(find.text('Matematik çalış'));
      await tester.pumpAndSettle();
      expect(math.isDoneOn(Task.dayKey(today)), isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('M5: başka güne dokununca liste o güne geçer', (tester) async {
      useScreenSize(tester, const Size(390, 844));
      final today = DateTime.now();
      // Bugünden farklı, aynı ayda bir gün.
      final other = DateTime(
        today.year,
        today.month,
        today.day == 15 ? 16 : 15,
      );
      await pumpApp(
        tester,
        const MonthlyViewScreen(),
        seed: (store) => store.addTask(task('Kira öde', other)),
      );
      expect(find.text('Kira öde'), findsNothing);

      await tester.tap(find.text('${other.day}'));
      await tester.pumpAndSettle();
      expect(find.text('Kira öde'), findsOneWidget);
    });

    for (final size in const [Size(390, 844), Size(360, 740)]) {
      testWidgets('M5: ${size.width.toInt()} dp telefonda kalabalık gün '
          '"+N" ve son gün işareti taşmaz', (tester) async {
        useScreenSize(tester, size);
        final today = DateTime.now();
        await pumpApp(
          tester,
          const MonthlyViewScreen(),
          seed: (store) {
            for (var i = 0; i < 14; i++) {
              store.addTask(task('İş $i', today, hour: 8.0 + i));
            }
            // Başka günde duran, son günü bugün olan iş: ⚑ işareti.
            store.addTask(
              task('Ödev', today.add(const Duration(days: 40)))
                ..dueDate = Task.dayKey(today),
            );
          },
        );
        expect(tester.takeException(), isNull);
        expect(find.text('+11'), findsOneWidget);
      });
    }
  });

  testWidgets('dikey telefonda menü çekmecesinde boş şerit yok', (
    tester,
  ) async {
    useScreenSize(tester, const Size(390, 844));
    await pumpApp(tester, const AppShell());

    final scaffold = tester.firstState<ScaffoldState>(find.byType(Scaffold));
    scaffold.openDrawer();
    await tester.pumpAndSettle();

    final drawer = tester.getRect(find.byType(Drawer));
    final content = tester.getRect(
      find
          .descendant(
            of: find.byType(Drawer),
            matching: find.byType(AnimatedContainer),
          )
          .first,
    );
    expect(content.width, drawer.width);
  });
}
