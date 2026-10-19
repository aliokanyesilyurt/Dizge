import 'dart:async';

import 'package:dizge/data/app_store.dart';
import 'package:dizge/models/task.dart';
import 'package:dizge/widgets/quick_add_sheet.dart';
import 'package:dizge/widgets/task_editor_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// Rutin kutusunun ikinci yarısı: alışkanlık. İş olarak sürekli eklenen şey
/// alışkanlığa dönüşebilsin, geçmiş tikleriyle birlikte.
void main() {
  setUp(TaskRepository.all.clear);

  Task reading(DateTime day, {bool done = false}) {
    final t = Task(
      title: 'Kitap Okuma',
      color: const Color(0xFFE5C04B),
      date: day,
    );
    if (done) t.setDone(day, true);
    return t;
  }

  Future<(ProviderContainer, BuildContext)> pumpBlank(
    WidgetTester tester, {
    void Function(AppStore)? seed,
  }) async {
    late BuildContext ctx;
    final container = await pumpApp(
      tester,
      Builder(
        builder: (context) {
          ctx = context;
          return const Scaffold(body: SizedBox.shrink());
        },
      ),
      seed: seed,
    );
    return (container, ctx);
  }

  test('alışkanlık aynı adlı işlerin tamamlanan günleriyle doğar', () {
    final store = AppStore();
    final now = DateTime.now();
    final d1 = DateTime(now.year, now.month, now.day - 3);
    final d2 = DateTime(now.year, now.month, now.day - 1);
    store
      ..addTask(reading(d1, done: true))
      ..addTask(reading(d2))
      ..addTask(
        Task(title: ' kitap okuma ', color: Colors.red, date: d2)
          ..setDone(d2, true),
      );

    expect(store.countTasksTitled('Kitap Okuma'), 3);

    final h = store.addHabitFromHistory(
      title: 'Kitap Okuma',
      color: Colors.amber,
      targetPerWeek: 4,
    );
    expect(h.isDoneOn(d1), isTrue);
    expect(h.isDoneOn(d2), isTrue);
    expect(store.hasHabitTitled('kitap okuma'), isTrue);
    // İşler takvimde yerinde kalır.
    expect(store.countTasksTitled('Kitap Okuma'), 3);
  });

  test('iş tamamlanınca aynı adlı alışkanlık da o gün işaretlenir', () {
    final store = AppStore();
    final now = DateTime.now();
    final day = DateTime(now.year, now.month, now.day);
    final t = reading(day);
    store.addTask(t);
    final h = store.addHabitFromHistory(
      title: 'kitap okuma',
      color: Colors.amber,
      targetPerWeek: 4,
    );
    expect(h.isDoneOn(day), isFalse);

    store.setTaskDone(t, day, true);
    expect(h.isDoneOn(day), isTrue);

    store.setTaskDone(t, day, false);
    expect(h.isDoneOn(day), isFalse);
  });

  testWidgets('düzenleyicide Alışkanlık seçilince alışkanlık açılır, güne de '
      'saatiyle eklenir', (tester) async {
    useScreenSize(tester, const Size(1400, 1000));
    final (container, ctx) = await pumpBlank(tester);
    unawaited(
      showTaskEditor(
        ctx,
        date: DateTime(2026, 10, 11),
        presetStart: const TimeOfDay(hour: 19, minute: 30),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'Gitar Çalma');
    await tester.tap(find.text('Tür'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tur-aliskanlik')));
    await tester.pumpAndSettle();
    // Hedef satırı açılır; gün ve saat seçilebilir kalır.
    expect(find.text('Hedef'), findsOneWidget);
    expect(find.text('Saat'), findsOneWidget);
    await tester.tap(find.text('3'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ekle'));
    await tester.pumpAndSettle();

    final store = container.read(appStoreProvider);
    expect(store.habits.single.title, 'Gitar Çalma');
    expect(store.habits.single.targetPerWeek, 3);
    final task = store.tasks.single;
    expect(task.title, 'Gitar Çalma');
    expect(task.date, DateTime(2026, 10, 11));
    expect(task.startHour, 19.5);
  });

  testWidgets('kopyalanan iş düzenleyicide alışkanlık yapılabilir, '
      'ikinci iş yazılmaz', (tester) async {
    useScreenSize(tester, const Size(1400, 1000));
    late Task copy;
    final (container, ctx) = await pumpBlank(
      tester,
      seed: (s) {
        final src = Task(
          title: 'Gitar Çalma',
          color: Colors.amber,
          date: DateTime(2026, 10, 10),
          startHour: 19,
        );
        s.addTask(src);
        copy = src.duplicateTo(DateTime(2026, 10, 11));
        s.addTask(copy);
      },
    );
    unawaited(
      showTaskEditor(
        ctx,
        date: DateTime(2026, 10, 11),
        existing: copy,
        copy: true,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tür'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tur-aliskanlik')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();

    final store = container.read(appStoreProvider);
    expect(store.habits.single.title, 'Gitar Çalma');
    expect(store.countTasksTitled('Gitar Çalma'), 2);
    expect(copy.date, DateTime(2026, 10, 11));
    expect(copy.startHour, 19);
  });

  testWidgets('var olan alışkanlık yeniden eklenince ikincisi açılmaz', (
    tester,
  ) async {
    useScreenSize(tester, const Size(1400, 1000));
    final (container, ctx) = await pumpBlank(
      tester,
      seed: (s) => s.addHabitFromHistory(
        title: 'Gitar Çalma',
        color: Colors.amber,
        targetPerWeek: 3,
      ),
    );
    unawaited(showTaskEditor(ctx, date: DateTime(2026, 10, 12)));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'gitar çalma');
    await tester.tap(find.text('Tür'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tur-aliskanlik')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ekle'));
    await tester.pumpAndSettle();

    final store = container.read(appStoreProvider);
    expect(store.habits, hasLength(1));
    expect(store.tasks.single.date, DateTime(2026, 10, 12));
  });

  testWidgets('aynı işi sık ekleyene hızlı eklemede alışkanlık önerilir', (
    tester,
  ) async {
    useScreenSize(tester, const Size(1400, 1000));
    final now = DateTime.now();
    final (container, ctx) = await pumpBlank(
      tester,
      seed: (s) {
        for (var i = 1; i <= 3; i++) {
          s.addTask(
            reading(DateTime(now.year, now.month, now.day - i), done: true),
          );
        }
      },
    );
    unawaited(showQuickAdd(ctx, date: now));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('aliskanlik-yap')), findsNothing);
    await tester.enterText(find.byType(TextField).first, 'Kitap Okuma');
    await tester.pump();
    expect(find.byKey(const ValueKey('aliskanlik-yap')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('aliskanlik-yap')));
    await tester.pumpAndSettle();

    final store = container.read(appStoreProvider);
    expect(store.habits.single.title, 'Kitap Okuma');
    expect(store.habits.single.doneDates, hasLength(3));
    // Girilen iş de o güne yazıldı.
    expect(store.countTasksTitled('Kitap Okuma'), 4);
    expect(
      store.tasks.where(
        (t) =>
            t.title == 'Kitap Okuma' &&
            t.date.year == now.year &&
            t.date.month == now.month &&
            t.date.day == now.day,
      ),
      hasLength(1),
    );
  });

  test('şeritte alışkanlık işaretlenince o günkü aynı adlı iş de tiklenir', () {
    final store = AppStore();
    final now = DateTime.now();
    final day = DateTime(now.year, now.month, now.day);
    final a = reading(day);
    final b = reading(day);
    store
      ..addTask(a)
      ..addTask(b);
    final h = store.addHabitFromHistory(
      title: 'Kitap Okuma',
      color: Colors.amber,
      targetPerWeek: 4,
    );

    store.toggleHabit(h, day);
    expect(h.isDoneOn(day), isTrue);
    // Yalnız biri: ikinci okuma hâlâ yapılabilir.
    expect([a, b].where((t) => t.isDoneOn(day)), hasLength(1));

    store.toggleHabit(h, day);
    expect(a.isDoneOn(day) || b.isDoneOn(day), isFalse);
  });

  testWidgets('var olan rutin düzenleyicide alışkanlığa bağlanır, rutin '
      'bozulmaz', (tester) async {
    useScreenSize(tester, const Size(1400, 1000));
    late Task routine;
    final (container, ctx) = await pumpBlank(
      tester,
      seed: (s) {
        routine = Task(
          title: 'Gitar Çalma',
          color: Colors.amber,
          date: DateTime(2026, 10, 5),
          startHour: 19,
          repeat: const Repeat(RepeatType.weekly, weekdays: {1, 3}),
        );
        s.addTask(routine);
      },
    );
    unawaited(
      showTaskEditor(ctx, date: DateTime(2026, 10, 12), existing: routine),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tür'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tur-aliskanlik')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tur-aliskanlik')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();

    final store = container.read(appStoreProvider);
    expect(store.habits.single.title, 'Gitar Çalma');
    expect(store.tasks.single, same(routine));
    expect(routine.repeat.type, RepeatType.weekly);
    expect(routine.repeat.weekdays, {1, 3});
    expect(routine.startHour, 19);
  });
}
