import 'package:dizge/data/app_store.dart';
import 'package:dizge/models/task.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';



void main() {
  setUp(TaskRepository.all.clear);

  group('Rutin haftalık ve günlük silme / gizleme (excludedOn)', () {
    test('tek gün silinen rutin o gün görünmez, sonraki hafta görünür', () {
      final mon = DateTime(2026, 11, 2); // Pazartesi
      final wed = DateTime(2026, 11, 4); // Çarşamba
      final nextWed = DateTime(2026, 11, 11); // Gelecek Çarşamba

      final task = Task(
        title: 'Matematik Dersi',
        date: mon,
        color: const Color(0xFF00FF00),
        repeat: const Repeat(RepeatType.weekly, weekdays: {1, 3, 5}),
      );

      expect(task.occursOn(wed), isTrue);
      expect(task.occursOn(nextWed), isTrue);

      // Çarşamba gününü sil
      task.setExcluded(wed, true);

      expect(task.isExcludedOn(wed), isTrue);
      expect(task.occursOn(wed), isFalse); // Takvimde görünmez!
      expect(task.occursOn(mon), isTrue); // Aynı haftanın Pazartesi günü durur
      expect(task.occursOn(nextWed), isTrue); // Gelecek hafta Çarşamba bozulmaz!
    });

    test('vize haftasında tüm hafta silinen rutin o hafta görünmez, haftaya geri gelir', () {
      final mon = DateTime(2026, 11, 2);
      final wed = DateTime(2026, 11, 4);
      final fri = DateTime(2026, 11, 6);

      final nextMon = DateTime(2026, 11, 9);
      final nextWed = DateTime(2026, 11, 11);
      final nextFri = DateTime(2026, 11, 13);

      final task = Task(
        title: 'Fizik Dersi',
        date: mon,
        color: const Color(0xFF0000FF),
        repeat: const Repeat(RepeatType.weekly, weekdays: {1, 3, 5}),
      );

      final store = AppStore();
      store.addTask(task);

      // Vize haftası için (herhangi bir gününden) bu haftayı sil
      store.excludeRoutineForWeek(task, wed, true);

      // Bu hafta hiçbir gün görünmemeli
      expect(task.occursOn(mon), isFalse);
      expect(task.occursOn(wed), isFalse);
      expect(task.occursOn(fri), isFalse);

      // Gelecek hafta aynen görünmeli (haftaya bozulmadan!)
      expect(task.occursOn(nextMon), isTrue);
      expect(task.occursOn(nextWed), isTrue);
      expect(task.occursOn(nextFri), isTrue);

      // Geri alma testi
      store.excludeRoutineForWeek(task, wed, false);
      expect(task.occursOn(mon), isTrue);
      expect(task.occursOn(wed), isTrue);
      expect(task.occursOn(fri), isTrue);
    });

    test('JSON serileştirmede excludedOn korunur', () {
      final task = Task(
        title: 'Ders',
        date: DateTime(2026, 11, 2),
        color: const Color(0xFF00FF00),
        repeat: const Repeat(RepeatType.daily),
        excludedOn: {DateTime(2026, 11, 3), DateTime(2026, 11, 4)},
      );

      final json = task.toJson();
      expect(json['excludedOn'], isNotNull);
      expect((json['excludedOn'] as List).length, 2);

      final back = Task.fromJson(json);
      expect(back.isExcludedOn(DateTime(2026, 11, 3)), isTrue);
      expect(back.isExcludedOn(DateTime(2026, 11, 4)), isTrue);
      expect(back.isExcludedOn(DateTime(2026, 11, 5)), isFalse);
    });

    test('clearRoutineExclusions tüm istisnaları temizler', () {
      final task = Task(
        title: 'Ders',
        date: DateTime(2026, 11, 2),
        color: const Color(0xFF00FF00),
        repeat: const Repeat(RepeatType.daily),
        excludedOn: {DateTime(2026, 11, 3), DateTime(2026, 11, 4)},
      );

      final store = AppStore();
      store.addTask(task);

      expect(task.excludedOn.length, 2);
      store.clearRoutineExclusions(task);
      expect(task.excludedOn.isEmpty, isTrue);
      expect(task.occursOn(DateTime(2026, 11, 3)), isTrue);
    });
  });
}
