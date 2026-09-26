import 'package:dizge/core/time_grid.dart';
import 'package:dizge/data/app_store.dart';
import 'package:dizge/models/task.dart';
import 'package:dizge/services/productivity_report.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// T1 — Yapılacaklar geçmiş haftaların bitenlerini gizler, silmez (S1).
void main() {
  setUp(TaskRepository.all.clear);

  final monday = mondayOf(DateTime.now());
  final lastWeek = monday.subtract(const Duration(days: 3));

  Task todo(String title, DateTime date, {bool done = false}) {
    final t = Task(title: title, color: Colors.blue, date: date);
    if (done) t.setDone(date, true);
    return t;
  }

  List<String> titles(ProviderContainer c) =>
      c.read(todosProvider).map((t) => t.title).toList();

  test('geçen haftanın biteni gizli, açığı ve bu haftanın biteni görünür', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final store = container.read(appStoreProvider);

    store.addTask(todo('Eski biten', lastWeek, done: true));
    store.addTask(todo('Eski açık', lastWeek));
    store.addTask(todo('Yeni biten', monday, done: true));

    expect(titles(container), ['Eski açık', 'Yeni biten']);
    // Silinmedi: depoda ve takvimde duruyor.
    expect(store.tasks.map((t) => t.title), contains('Eski biten'));
    expect(
      store.tasksForDate(lastWeek).map((t) => t.title),
      contains('Eski biten'),
    );
  });

  test('gizlenen iş raporda sayılmaya devam eder', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final store = container.read(appStoreProvider);
    store.addTask(todo('Eski biten', lastWeek, done: true));

    final report = ProductivityReport.build(store.tasks, days: 30);

    expect(isFinishedBefore(store.tasks.single, monday), isTrue);
    expect(report.completed, 1, reason: 'liste gizler, rapor saymaya devam');
  });
}
