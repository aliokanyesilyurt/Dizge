import 'dart:async';

import 'package:dizge/data/app_store.dart';
import 'package:dizge/models/task.dart';
import 'package:dizge/widgets/due_badge.dart';
import 'package:dizge/widgets/quick_add_sheet.dart';
import 'package:dizge/widgets/task_editor_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// T4 — son gün girişi: hızlı ekleme hapı ve düzenleyici satırı.
void main() {
  setUp(TaskRepository.all.clear);

  final today = Task.dayKey(DateTime.now());
  final tomorrow = today.add(const Duration(days: 1));

  Future<(ProviderContainer, BuildContext)> blank(WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    late BuildContext ctx;
    final container = await pumpApp(
      tester,
      Builder(
        builder: (context) {
          ctx = context;
          return const Scaffold(body: SizedBox.shrink());
        },
      ),
    );
    return (container, ctx);
  }

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder inDue(String text) =>
      find.descendant(of: find.byType(DueChoices), matching: find.text(text));

  testWidgets('hızlı eklemede "Son gün" hapı yarını yazar', (tester) async {
    final (container, ctx) = await blank(tester);
    unawaited(showQuickAdd(ctx, date: today));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Son gün'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yarın'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Ne yapacaksın?'),
      'Vergi',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    final task = container.read(appStoreProvider).tasks.single;
    expect(task.dueDate, tomorrow);
  });

  testWidgets('havuza yazılan işe de son gün verilebilir', (tester) async {
    final (container, ctx) = await blank(tester);
    unawaited(showQuickAdd(ctx, date: today, toPool: true));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Son gün'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1 hafta'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Ne yapacaksın?'),
      'Kira',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    final task = container.read(appStoreProvider).tasks.single;
    expect(task.inPool, isTrue);
    expect(task.dueDate, today.add(const Duration(days: 7)));
  });

  testWidgets('düzenleyicide son gün seçilir ve kaldırılır', (tester) async {
    final task = Task(title: 'Rapor', color: Colors.blue, date: today);
    final (container, ctx) = await blank(tester);
    container.read(appStoreProvider).addTask(task);
    unawaited(showTaskEditor(ctx, date: today, existing: task));
    await tester.pumpAndSettle();

    await tapVisible(tester, find.text('Son gün'));
    await tapVisible(tester, inDue('Yarın'));
    await tapVisible(tester, find.text('Kaydet'));
    expect(task.dueDate, tomorrow);

    unawaited(showTaskEditor(ctx, date: today, existing: task));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Son gün'));
    await tapVisible(tester, inDue('Yok'));
    await tapVisible(tester, find.text('Kaydet'));
    expect(task.dueDate, isNull);
  });

  testWidgets('rutinde son gün satırı yok', (tester) async {
    final routine = Task(
      title: 'Koşu',
      color: Colors.blue,
      date: today,
      repeat: const Repeat(RepeatType.daily),
    );
    final (_, ctx) = await blank(tester);
    unawaited(showTaskEditor(ctx, date: today, existing: routine));
    await tester.pumpAndSettle();

    expect(find.text('Son gün'), findsNothing);
  });
}
