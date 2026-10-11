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

  testWidgets('düzenleyicide Alışkanlık seçilince iş değil alışkanlık açılır', (
    tester,
  ) async {
    useScreenSize(tester, const Size(1400, 1000));
    final (container, ctx) = await pumpBlank(tester);
    unawaited(showTaskEditor(ctx, date: DateTime(2026, 10, 11)));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'Gitar Çalma');
    await tester.tap(find.text('Tür'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tur-aliskanlik')));
    await tester.pumpAndSettle();
    // Saat, süre gibi iş satırları gizlenir; hedef satırı açılır.
    expect(find.text('Hedef'), findsOneWidget);
    await tester.tap(find.text('3'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ekle'));
    await tester.pumpAndSettle();

    final store = container.read(appStoreProvider);
    expect(store.tasks, isEmpty);
    expect(store.habits.single.title, 'Gitar Çalma');
    expect(store.habits.single.targetPerWeek, 3);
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
    // Yeni iş eklenmedi.
    expect(store.countTasksTitled('Kitap Okuma'), 3);
  });
}
