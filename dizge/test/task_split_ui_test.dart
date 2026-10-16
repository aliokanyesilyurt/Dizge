import 'package:dizge/core/gap_label_controller.dart';
import 'package:dizge/core/time_grid.dart';
import 'package:dizge/models/task.dart';
import 'package:dizge/widgets/week_grid/gap_tile.dart';
import 'package:dizge/widgets/week_grid/split_sheets.dart';
import 'package:dizge/widgets/week_time_grid.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// İşi böl — ızgara, uzun basma menüsü ve kartlar (M2–M4).
void main() {
  final monday = DateTime(2026, 10, 12);
  const metrics = GridMetrics(hourHeight: 60.0);

  Task rapor({bool split = true}) {
    final t = Task(
      title: 'Rapor',
      color: const Color(0xFF38BDF8),
      date: monday,
      startHour: 9,
      durationHours: 3,
    );
    if (split) t.splitAt(10.5, 1, keepEnd: false);
    return t;
  }

  Future<void> pumpGrid(
    WidgetTester tester,
    Task t, {
    void Function(Task, DateTime, double)? onSplit,
    void Function(Task, DateTime, double)? onMove,
    void Function(Task, DateTime, int)? onTapGap,
    bool gapLabel = false,
  }) async {
    useScreenSize(tester, const Size(1000, 900));
    final container = await pumpApp(
      tester,
      Scaffold(
        body: WeekTimeGrid(
          monday: monday,
          tasksByDay: List.generate(7, (i) => i == 0 ? [t] : const []),
          metrics: metrics,
          today: monday,
          initialScrollHour: 8,
          onTapTask: (_, _) {},
          onTapEmpty: (_, _) {},
          onToggleDone: (_, _, _) {},
          onMove: onMove ?? (_, _, _) {},
          onResize: (_, _) {},
          onDuplicate: (_, _) {},
          onDelete: (_) {},
          onSplit: onSplit ?? (_, _, _) {},
          onTapGap: onTapGap,
        ),
      ),
    );
    if (gapLabel) {
      await container.read(gapLabelProvider.notifier).set(true);
      await tester.pumpAndSettle();
    }
  }

  testWidgets('bölünmüş iş iki parça ve aradaki boşluk olarak çizilir', (
    tester,
  ) async {
    await pumpGrid(tester, rapor());

    expect(find.text('Rapor'), findsNWidgets(2));
    expect(find.text('09:00 – 10:30'), findsOneWidget);
    expect(find.text('11:30 – 13:00'), findsOneWidget);
    expect(find.byType(GapTile), findsOneWidget);
    // "Arayı yaz" varsayılan kapalı: çizgi var, yazı yok.
    expect(find.text('Ara · 1 sa'), findsNothing);
  });

  testWidgets('"Arayı yaz" açıkken boşlukta süre yazar', (tester) async {
    await pumpGrid(tester, rapor(), gapLabel: true);
    expect(find.text('Ara · 1 sa'), findsOneWidget);
  });

  testWidgets('boşluğa dokunmak arayı bildirir', (tester) async {
    int? tapped;
    await pumpGrid(tester, rapor(), onTapGap: (_, _, i) => tapped = i);
    await tester.tap(find.byType(GapTile));
    expect(tapped, 0);
  });

  testWidgets('uzun bas, oynatmadan bırak → menü → İşi böl', (tester) async {
    double? hour;
    await pumpGrid(
      tester,
      rapor(split: false),
      onSplit: (_, _, h) => hour = h,
    );

    // 09:00–12:00 bloğunun 10:30 hizası: blok tepesinden 90 px aşağı.
    final top = tester.getTopLeft(find.text('Rapor'));
    final at = Offset(top.dx + 10, top.dy + 90);
    final g = await tester.startGesture(at);
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    await g.up();
    await tester.pumpAndSettle();

    expect(find.text('İşi böl'), findsOneWidget);
    await tester.tap(find.text('İşi böl'));
    await tester.pumpAndSettle();

    expect(hour, isNotNull);
    expect(hour, closeTo(10.5, 0.25));
  });

  testWidgets('uzun basıp sürüklemek taşır, menü açmaz', (tester) async {
    double? movedTo;
    await pumpGrid(
      tester,
      rapor(split: false),
      onMove: (_, _, h) => movedTo = h,
    );

    final at = tester.getCenter(find.text('Rapor'));
    final g = await tester.startGesture(at);
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    await g.moveBy(const Offset(0, 60));
    await tester.pump();
    await g.up();
    await tester.pumpAndSettle();

    expect(find.text('İşi böl'), findsNothing);
    expect(movedTo, 10);
  });

  testWidgets('Böl kartı: varsayılan 30 dk, bitiş kalsın seçilebilir', (
    tester,
  ) async {
    SplitChoice? choice;
    final ders = Task(
      title: 'Ders',
      color: const Color(0xFF38BDF8),
      date: monday,
      startHour: 9,
      durationHours: 6,
    );
    await pumpApp(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                choice = await showSplitSheet(context, task: ders, hour: 12),
            child: const Text('aç'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('aç'));
    await tester.pumpAndSettle();

    expect(find.text("12:00'den böl"), findsOneWidget);
    // Esnek iş: varsayılan "kaysın", 30 dk.
    expect(
      find.text('09:00–12:00 · 12:30–15:30 · 6 sa çalışma'),
      findsOneWidget,
    );

    await tester.tap(find.text('1 sa'));
    await tester.tap(find.text("15:00'te kalsın"));
    await tester.pumpAndSettle();
    expect(
      find.text('09:00–12:00 · 13:00–15:00 · 5 sa çalışma'),
      findsOneWidget,
    );

    await tester.tap(find.text('Böl'));
    await tester.pumpAndSettle();
    expect(choice, (hour: 12.0, length: 1.0, keepEnd: true));
    // Kart işi değiştirmiyor; kaydetmek ekranın işi.
    expect(ders.gaps, isEmpty);
  });

  testWidgets('ayar ilk kurulumda kapalı', (tester) async {
    final container = await pumpApp(tester, const SizedBox());
    expect(container.read(gapLabelProvider), isFalse);
  });
}
