import 'package:dizge/core/pool_panel_controller.dart';
import 'package:dizge/data/app_store.dart';
import 'package:dizge/data/local_store.dart';
import 'package:dizge/models/task.dart';
import 'package:dizge/screens/pool_screen.dart';
import 'package:dizge/screens/week_view_screen.dart';
import 'package:dizge/widgets/task_check.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// T2 — havuzdaki iş takvime konmadan "yaptım" diye kapatılabiliyor (S2).
void main() {
  setUp(TaskRepository.all.clear);

  final today = Task.dayKey(DateTime.now());
  final old = DateTime(2026, 8, 5);

  Task pooled() => Task(
    title: 'Kitap iadesi',
    color: Colors.blue,
    date: old,
    startHour: 10,
    inPool: true,
  );

  group('store', () {
    test('havuzdan çıkar, bugüne saatsiz ve tamamlanmış iner', () {
      final store = AppStore();
      final t = pooled();
      store.addTask(t);

      store.completeFromPool(t);

      expect(t.inPool, isFalse);
      expect(t.date, today);
      expect(t.startHour, isNull);
      expect(t.isDoneOn(today), isTrue);
    });

    test('geri alma havuza eski günü ve saatiyle döndürür', () {
      final store = AppStore();
      final t = pooled();
      store.addTask(t);

      store.completeFromPool(t);
      store.undoCompleteFromPool(t, date: old, startHour: 10);

      expect(t.inPool, isTrue);
      expect(t.date, old);
      expect(t.startHour, 10);
      expect(t.completedOn, isEmpty);
    });
  });

  testWidgets('havuz ekranında kutuya dokunmak işi kapatır', (tester) async {
    useScreenSize(tester, const Size(1400, 1000));
    final t = pooled();
    await pumpApp(tester, const PoolScreen(), seed: (s) => s.addTask(t));

    await tester.tap(find.byType(TaskCheck));
    await tester.pumpAndSettle();

    expect(t.inPool, isFalse);
    expect(t.isDoneOn(today), isTrue);
    expect(find.text('Kitap iadesi'), findsNothing, reason: 'havuzdan düştü');
  });

  testWidgets('panel kartındaki "Yaptım" işi havuzdan çıkarır', (tester) async {
    useScreenSize(tester, const Size(1400, 1000));
    final t = pooled();
    await pumpApp(
      tester,
      const WeekViewScreen(),
      overrides: [
        poolPanelOpenProvider.overrideWith(
          (ref) => PoolPanelController(InMemoryStore())..set(true),
        ),
      ],
      seed: (s) => s.addTask(t),
    );

    await tester.tap(find.byTooltip('Yaptım'));
    await tester.pumpAndSettle();

    expect(t.inPool, isFalse);
    expect(t.isDoneOn(today), isTrue);
    expect(find.text('Geri al'), findsOneWidget);
  });
}
