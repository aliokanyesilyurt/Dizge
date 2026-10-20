import 'package:dizge/models/task.dart';
import 'package:dizge/screens/week_view_screen.dart';
import 'package:dizge/theme.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// Kenar planı K1: tutulan iş ekranın kenarında bekletilince sonraki/önceki
/// günlere geçilir ve iş orada bırakılabilir.
void main() {
  setUp(TaskRepository.all.clear);

  const screen = Size(400, 800);
  // Dar ekranda üç sütun; saat sütununun sağından başlar.
  const columnWidth = (400 - kTimeGutterWidth) / 3;
  double columnX(int i) => kTimeGutterWidth + columnWidth * (i + 0.5);

  final today = Task.dayKey(DateTime.now());

  Future<Task> pumpWithTask(WidgetTester tester, {Size size = screen}) async {
    useScreenSize(tester, size);
    late Task task;
    await pumpApp(
      tester,
      const WeekViewScreen(),
      seed: (store) {
        task = Task(
          title: 'Toplantı',
          color: Colors.blue,
          date: today,
          startHour: 12,
        );
        store.addTask(task);
      },
    );
    // Ortaya: üst ya da alt kenarda dikey otomatik kaydırma devreye girer.
    await Scrollable.ensureVisible(
      tester.element(find.text('Toplantı')),
      alignment: 0.5,
    );
    await tester.pumpAndSettle();
    return task;
  }

  /// Bloğu tutar ve parmağı [x]'e götürür.
  Future<TestGesture> grabAndMoveTo(WidgetTester tester, double x) async {
    final start = tester.getCenter(find.text('Toplantı'));
    final gesture = await tester.startGesture(start);
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    for (var i = 1; i <= 4; i++) {
      await gesture.moveTo(Offset(start.dx + (x - start.dx) * i / 4, start.dy));
      await tester.pump(const Duration(milliseconds: 16));
    }
    return gesture;
  }

  /// Sayfanın dönmesi için yeterli; ikinci dönüşe (500 + 900 ms) yetmez.
  Future<void> holdOnce(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 80));
    }
  }

  testWidgets('sağ kenarda beklemek sonraki üç güne geçirir, iş orada kalır', (
    tester,
  ) async {
    final task = await pumpWithTask(tester);

    final gesture = await grabAndMoveTo(tester, screen.width - 8);
    await holdOnce(tester);
    await gesture.moveTo(
      Offset(columnX(1), tester.getCenter(find.byType(PageView)).dy),
    );
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(task.date, today.add(const Duration(days: 4)));
    expect(find.text('İş taşındı'), findsOneWidget);

    await tester.tap(find.text('Geri al'));
    await tester.pumpAndSettle();
    expect(task.date, today);
    expect(task.startHour, 12);
  });

  testWidgets('sol kenarda beklemek önceki üç güne geçirir', (tester) async {
    final task = await pumpWithTask(tester);

    final gesture = await grabAndMoveTo(tester, kTimeGutterWidth / 2);
    await holdOnce(tester);
    await gesture.moveTo(
      Offset(columnX(2), tester.getCenter(find.byType(PageView)).dy),
    );
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(task.date, today.subtract(const Duration(days: 1)));
  });

  testWidgets('kenara değip geçen parmak sayfayı çevirmez', (tester) async {
    final task = await pumpWithTask(tester);

    final gesture = await grabAndMoveTo(tester, screen.width - 8);
    await tester.pump(const Duration(milliseconds: 200));
    await gesture.moveTo(
      Offset(columnX(2), tester.getCenter(find.text('Toplantı').first).dy),
    );
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(task.date, today.add(const Duration(days: 2)));
  });

  testWidgets('sayfa dönüp aynı yere bırakılınca iş kımıldamaz', (
    tester,
  ) async {
    final task = await pumpWithTask(tester);
    final start = tester.getCenter(find.text('Toplantı'));

    final gesture = await grabAndMoveTo(tester, screen.width - 8);
    await holdOnce(tester);
    // Geri dön: sol kenarda bekle, sonra tutulduğu yere.
    await gesture.moveTo(Offset(kTimeGutterWidth / 2, start.dy));
    await holdOnce(tester);
    await gesture.moveTo(start);
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(task.date, today);
    expect(task.startHour, 12);
    expect(find.text('İş taşındı'), findsNothing);
  });

  testWidgets('bilgisayarda (7 gün) sağ kenar sonraki haftaya geçirir', (
    tester,
  ) async {
    final task = await pumpWithTask(tester, size: const Size(1400, 1000));
    final pages = tester.getRect(find.byType(PageView));
    final start = tester.getCenter(find.text('Toplantı'));

    final gesture = await grabAndMoveTo(tester, pages.right - 8);
    await holdOnce(tester);
    // Tutulduğu sütuna dön: aynı gün, bir hafta sonra.
    await gesture.moveTo(start);
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(task.date, today.add(const Duration(days: 7)));
  });
}
