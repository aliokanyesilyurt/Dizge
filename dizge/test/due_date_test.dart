import 'package:dizge/models/task.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// T3 — son gün modeli (son-gün planı S3).
void main() {
  final today = DateTime(2026, 9, 27);

  Task task({DateTime? due, Repeat repeat = const Repeat.once()}) => Task(
    title: 'Vergi',
    color: Colors.blue,
    date: today,
    dueDate: due,
    repeat: repeat,
  );

  test('JSON gidiş-dönüşü son günü taşır, saatini atar', () {
    final t = task(due: DateTime(2026, 10, 3, 17, 30));
    final back = Task.fromJson(t.toJson());
    expect(back.dueDate, DateTime(2026, 10, 3));
  });

  test('anahtarı olmayan eski kayıt son günsüz açılır', () {
    final json = task().toJson()..remove('dueDate');
    expect(Task.fromJson(json).dueDate, isNull);
  });

  test('copy taşır, duplicateTo taşımaz', () {
    final t = task(due: DateTime(2026, 10, 3));
    expect(t.copy().dueDate, DateTime(2026, 10, 3));
    expect(t.duplicateTo(today).dueDate, isNull);
  });

  group('dueState', () {
    test('son gün yoksa none', () {
      expect(task().dueState(today), DueState.none);
    });

    test('bugün ve yarın soon, sonrası later', () {
      expect(task(due: today).dueState(today), DueState.soon);
      expect(
        task(due: today.add(const Duration(days: 1))).dueState(today),
        DueState.soon,
      );
      expect(
        task(due: today.add(const Duration(days: 2))).dueState(today),
        DueState.later,
      );
    });

    test('geçen son gün overdue; iş bittiyse none', () {
      final t = task(due: today.subtract(const Duration(days: 1)));
      expect(t.dueState(today), DueState.overdue);
      t.setDone(today, true);
      expect(t.dueState(today), DueState.none);
    });

    test('rutinde son gün yok sayılır', () {
      final r = task(
        due: today.subtract(const Duration(days: 3)),
        repeat: const Repeat(RepeatType.daily),
      );
      expect(r.dueState(today), DueState.none);
    });
  });
}
