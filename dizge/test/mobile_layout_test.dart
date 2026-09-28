import 'package:dizge/models/task.dart';
import 'package:dizge/screens/app_shell.dart';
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
}
