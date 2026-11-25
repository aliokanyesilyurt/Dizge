import 'package:dizge/data/app_store.dart';
import 'package:dizge/models/habit.dart';
import 'package:dizge/models/task.dart';
import 'package:dizge/widgets/week_grid/event_block.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// Alışkanlığın haftalık hedefini takvimde yere koymak (H4–H6) ve bağlı işin
/// köşesindeki ince "1/3".
void main() {
  setUp(TaskRepository.all.clear);

  // Çarşamba: haftanın ortası, geçmiş ve gelecek günler var.
  final wed = DateTime(2026, 10, 14);
  final mon = DateTime(2026, 10, 12);

  Habit guitar({int target = 3}) => Habit(
    title: 'Gitar',
    color: const Color(0xFFE5C04B),
    targetPerWeek: target,
  );

  List<Task> titled(String title) =>
      TaskRepository.all.where((t) => t.title == title).toList();

  group('Habit.weekdays', () {
    test('JSON gidiş-dönüşte korunur; eski kayıt boş okunur', () {
      final h = guitar()..weekdays.addAll({1, 3});
      expect(Habit.fromJson(h.toJson()).weekdays, {1, 3});

      final old = guitar().toJson()..remove('weekdays');
      expect(Habit.fromJson(old).weekdays, isEmpty);
    });
  });

  group('H4 gün seçimi', () {
    test('gün seçilince saatsiz haftalık rutin yazılır', () {
      final store = AppStore();
      final h = guitar();
      store.addHabit(h);

      store.setHabitWeekdays(h, {1, 3, 5}, now: wed);

      final routine = titled('Gitar').single;
      expect(routine.repeat.type, RepeatType.weekly);
      expect(routine.repeat.weekdays, {1, 3, 5});
      expect(routine.scheduled, isFalse);
      expect(routine.date, wed);
      expect(h.weekdays, {1, 3, 5});
    });

    test('seçilen gün sayısı hedefi aşarsa hedef ona çekilir', () {
      final store = AppStore();
      final h = guitar(target: 2);
      store.addHabit(h);

      store.setHabitWeekdays(h, {1, 2, 3, 4}, now: wed);

      expect(h.targetPerWeek, 4);
    });

    test('aynı gün değişirse rutin yerinde güncellenir', () {
      final store = AppStore();
      final h = guitar();
      store.addHabit(h);
      store.setHabitWeekdays(h, {1, 3}, now: wed);

      store.setHabitWeekdays(h, {2, 4}, now: wed);

      expect(titled('Gitar').single.repeat.weekdays, {2, 4});
    });

    test('sonraki gün değişirse eski rutin dünden kapanır, yenisi başlar', () {
      final store = AppStore();
      final h = guitar();
      store.addHabit(h);
      store.setHabitWeekdays(h, {1, 3}, now: mon);

      store.setHabitWeekdays(h, {5}, now: wed);

      final all = titled('Gitar');
      expect(all, hasLength(2));
      final old = all.firstWhere((t) => t.date == mon);
      expect(old.repeat.until, DateTime(2026, 10, 13));
      // Geçmiş yerinde: pazartesi hâlâ görünür.
      expect(old.occursOn(mon), isTrue);
      expect(all.firstWhere((t) => t.date == wed).repeat.weekdays, {5});
    });

    test('hepsi kaldırılınca rutin silinmez, gizlenir', () {
      final store = AppStore();
      final h = guitar();
      store.addHabit(h);
      store.setHabitWeekdays(h, {3}, now: wed);

      store.setHabitWeekdays(h, {}, now: wed);

      final routine = titled('Gitar').single;
      expect(routine.occursOn(wed), isFalse);
      expect(store.habitRoutine(h, now: wed), isNull);
    });
  });

  group('H6 havuza ekle', () {
    test('hedef − yapılan − takvimdeki kadar iş havuza düşer', () {
      final store = AppStore();
      final h = guitar(target: 4)..setDone(mon, true);
      store.addHabit(h);
      // Cuma takvimde bir tane duruyor.
      store.addTask(
        Task(title: 'Gitar', color: h.color, date: DateTime(2026, 10, 16)),
      );

      expect(store.habitPoolGap(h, now: wed), 2);
      final added = store.addHabitToPool(h, now: wed);

      expect(added, hasLength(2));
      expect(added.every((t) => t.inPool), isTrue);
      // İkinci basış bir şey eklemez: havuzdakiler de sayılıyor.
      expect(store.habitPoolGap(h, now: wed), 0);
    });

    test('geçmiş günde yapılmadan kalan iş açığı kapatmaz', () {
      final store = AppStore();
      final h = guitar(target: 2);
      store.addHabit(h);
      store.addTask(Task(title: 'Gitar', color: h.color, date: mon));

      expect(store.habitPoolGap(h, now: wed), 2);
    });

    test('count parametresi verilince açık ne olursa olsun tam o kadar ekler', () {
      final store = AppStore();
      final h = guitar(target: 5);
      store.addHabit(h);

      expect(store.habitPoolGap(h, now: wed), 5);

      // Tek tek ekleme: count = 1
      final added1 = store.addHabitToPool(h, now: wed, count: 1);
      expect(added1, hasLength(1));
      expect(added1.first.title, 'Gitar');
      expect(added1.first.inPool, isTrue);

      // Açık 4'e indi
      expect(store.habitPoolGap(h, now: wed), 4);

      // Tekrar tek ekle
      final added2 = store.addHabitToPool(h, now: wed, count: 1);
      expect(added2, hasLength(1));
      expect(store.habitPoolGap(h, now: wed), 3);
    });

    test('açık 0 iken de count: 1 ile havuza eklenebilir', () {
      final store = AppStore();
      final h = guitar(target: 1)..setDone(mon, true);
      store.addHabit(h);

      expect(store.habitPoolGap(h, now: wed), 0);
      final added = store.addHabitToPool(h, now: wed, count: 1);
      expect(added, hasLength(1));
      expect(added.first.title, 'Gitar');
      expect(added.first.inPool, isTrue);
    });
  });

  group('Alışkanlık düzenleme ve takvime tekil yerleştirme', () {
    test('updateHabit başlık ve hedef günceller', () {
      final store = AppStore();
      final h = guitar(target: 3);
      store.addHabit(h);

      h.title = 'Elektro Gitar';
      h.targetPerWeek = 4;
      store.updateHabit(h);

      final found = store.habitDraft(h);
      expect(found.title, 'Elektro Gitar');
    });

    test('placeHabitDraft takvime yerleştirir ve görevi döner', () {
      final store = AppStore();
      final h = guitar();
      store.addHabit(h);

      final draft = store.habitDraft(h);
      final placed = store.placeHabitDraft(draft, wed, startHour: 14);

      expect(placed.id, draft.id);
      expect(placed.inPool, isFalse);
      expect(placed.date, wed);
      expect(placed.startHour, 14);
      expect(store.taskById(placed.id), isNotNull);
    });
  });

  group('H5 şeritten sürükleme', () {
    test('taslak depoda yok; bırakılınca o gün o saate yazılır', () {
      final store = AppStore();
      final h = guitar();
      store.addHabit(h);

      final draft = store.habitDraft(h);
      expect(store.taskById(draft.id), isNull);
      expect(draft.inPool, isTrue);

      store.placeHabitDraft(draft, wed, startHour: 18);

      final placed = store.taskById(draft.id)!;
      expect(placed.inPool, isFalse);
      expect(placed.date, wed);
      expect(placed.startHour, 18);
    });

    test('aynı alışkanlıktan iki iş birbirini bozmaz', () {
      final store = AppStore();
      final h = guitar();
      store.addHabit(h);

      store.placeHabitDraft(store.habitDraft(h), wed);
      store.placeHabitDraft(store.habitDraft(h), wed, startHour: 9);

      expect(
        store.tasksForDate(wed).where((t) => t.title == 'Gitar').length,
        2,
      );
    });
  });

  group('ince tamamlanma yazısı', () {
    test('haftalık hedefte yapılan/hedef; her günde yok; bağsız işte yok', () {
      final store = AppStore();
      final h = guitar()..setDone(mon, true);
      store.addHabit(h);
      final task = Task(title: 'gitar ', color: h.color, date: wed);

      expect(store.habitProgressLabel(task, wed), '1/3');

      h.targetPerWeek = 7;
      expect(store.habitProgressLabel(task, wed), isNull);

      final other = Task(title: 'Koşu', color: h.color, date: wed);
      expect(store.habitProgressLabel(other, wed), isNull);
    });

    testWidgets('blok köşesinde görünür', (tester) async {
      final task = Task(title: 'Gitar', color: Colors.amber, date: wed);
      await pumpApp(
        tester,
        Scaffold(
          body: SizedBox(
            width: 140,
            height: 60,
            child: EventBlock(
              task: task,
              day: wed,
              done: false,
              skipped: false,
              compact: false,
              habitProgress: '1/3',
              onEdit: () {},
              onToggleDone: () {},
              onDuplicate: () {},
              onDelete: () {},
              onLongPressStart: (_) {},
              onLongPressMoveUpdate: (_) {},
              onLongPressEnd: (_) {},
              onResizeStart: () {},
              onResizeUpdate: (_) {},
              onResizeEnd: () {},
            ),
          ),
        ),
      );
      expect(find.text('1/3'), findsOneWidget);
    });
  });
}
