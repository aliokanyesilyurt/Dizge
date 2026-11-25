import 'dart:async';

import 'package:dizge/core/holidays.dart';
import 'package:dizge/core/reminders.dart';
import 'package:dizge/core/special_days.dart';

import 'package:dizge/models/task.dart';
import 'package:dizge/theme/icons.dart';
import 'package:dizge/widgets/task_editor_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// G1–G3 — yıllık tekrar, özel gün, hazır bayramlar.
void main() {
  Task yearly(DateTime date, {DateTime? until}) => Task(
    title: 'Doğum günü',
    date: date,
    color: const Color(0xFFFF3D8B),
    categoryName: 'Sosyal',
    repeat: Repeat(RepeatType.yearly, until: until),
  );

  group('G1 — yıllık tekrar', () {
    test('her yıl aynı gün ve ayda görünür', () {
      final t = yearly(DateTime(2026, 3, 14));
      expect(t.occursOn(DateTime(2026, 3, 14)), isTrue);
      expect(t.occursOn(DateTime(2027, 3, 14)), isTrue);
      expect(t.occursOn(DateTime(2027, 4, 14)), isFalse);
      expect(t.occursOn(DateTime(2027, 3, 15)), isFalse);
      expect(t.occursOn(DateTime(2025, 3, 14)), isFalse);
    });

    test('29 Şubat artık olmayan yılda 28 Şubat\'a düşer', () {
      final t = yearly(DateTime(2028, 2, 29));
      expect(t.occursOn(DateTime(2029, 2, 28)), isTrue);
      expect(t.occursOn(DateTime(2032, 2, 29)), isTrue);
      expect(t.occursOn(DateTime(2032, 2, 28)), isFalse);
    });

    test('bitiş gününden sonra görünmez', () {
      final t = yearly(DateTime(2026, 3, 14), until: DateTime(2027, 12, 31));
      expect(t.occursOn(DateTime(2027, 3, 14)), isTrue);
      expect(t.occursOn(DateTime(2028, 3, 14)), isFalse);
    });

    test('özeti ve JSON turu', () {
      final t = yearly(DateTime(2026, 3, 14));
      expect(t.repeat.describe(t.date), 'Her yıl 14 Mart');
      final back = Task.fromJson(t.toJson());
      expect(back.repeat.type, RepeatType.yearly);
    });
  });

  group('G2 — özel gün', () {
    Task birthday() => Task(
      title: 'Ayşe',
      date: DateTime(2026, 3, 14),
      color: const Color(0xFFFF3D8B),
      repeat: const Repeat(RepeatType.yearly),
      special: true,
      birthYear: 1996,
    );

    test('iş listelerine girmez, başlıkta görünür', () {
      final t = birthday();
      expect(t.occursOn(DateTime(2027, 3, 14)), isFalse);
      expect(t.occursAsSpecialOn(DateTime(2027, 3, 14)), isTrue);
      expect(t.ageOn(DateTime(2027, 3, 14)), 31);
    });

    test('işaret başlığı yaşı yazar', () {
      final marks = dayMarksOn(
        DateTime(2027, 3, 14),
        tasks: [birthday()],
        holidays: const HolidayPrefs(),
      );
      expect(marks.single.title, 'Ayşe · 31 yaşında');
      expect(marks.single.task, isNotNull);
    });

    test('JSON turunda bayrak ve doğum yılı korunur', () {
      final back = Task.fromJson(birthday().toJson());
      expect(back.special, isTrue);
      expect(back.birthYear, 1996);
      expect(Task.fromJson(yearly(DateTime(2026)).toJson()).special, isFalse);
    });

    testWidgets('düzenleyicide "Özel Gün" seçilince özel gün kaydolur', (
      tester,
    ) async {
      TaskRepository.all.clear();
      addTearDown(TaskRepository.all.clear);
      tester.view.physicalSize = const Size(900, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      late BuildContext ctx;
      await pumpApp(
        tester,
        Builder(
          builder: (context) {
            ctx = context;
            return const Scaffold(body: SizedBox.shrink());
          },
        ),
      );
      unawaited(showTaskEditor(ctx, date: DateTime(2026, 10, 7)));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'Annem');
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await tap(find.text('Tür'));
      await tap(find.byKey(const ValueKey('ozel-gun-birthday')));
      expect(find.text('Saat'), findsNothing);
      await tap(find.text('Doğum yılı'));
      await tester.enterText(find.byKey(const ValueKey('dogum-yili')), '1970');
      await tap(find.text('Ekle'));

      final t = TaskRepository.all.single;
      expect(t.special, isTrue);
      expect(t.birthYear, 1970);
      expect(t.repeat.type, RepeatType.yearly);
      expect(t.startHour, isNull);
    });

    testWidgets('düzenleyicide "Milli bayram" seçilir, doğum yılı sorulmaz', (
      tester,
    ) async {
      TaskRepository.all.clear();
      addTearDown(TaskRepository.all.clear);
      tester.view.physicalSize = const Size(900, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      late BuildContext ctx;
      await pumpApp(
        tester,
        Builder(
          builder: (context) {
            ctx = context;
            return const Scaffold(body: SizedBox.shrink());
          },
        ),
      );
      unawaited(showTaskEditor(ctx, date: DateTime(2026, 7, 4)));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'Bağımsızlık Günü');
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await tap(find.text('Tür'));
      await tap(find.byKey(const ValueKey('ozel-gun-national')));
      expect(find.text('Doğum yılı'), findsNothing);
      await tap(find.text('Ekle'));

      final t = TaskRepository.all.single;
      expect(t.special, isTrue);
      expect(t.specialKind, SpecialKind.national);
      expect(t.birthYear, isNull);
    });
  });

  group('G3 — hazır bayramlar', () {
    List<String> on(int y, int m, int d) =>
        holidaysOn(DateTime(y, m, d)).map((h) => h.title).toList();

    test('sabit tarihliler', () {
      expect(on(2026, 10, 29), ['Cumhuriyet Bayramı']);
      expect(on(2027, 4, 23), ['Ulusal Egemenlik ve Çocuk Bayramı']);
      expect(on(2026, 10, 30), isEmpty);
    });

    test('Ramazan Bayramı arifesi bayramın parçası olarak yazılır', () {
      expect(on(2026, 3, 19), ['Ramazan Bayramı · Arife']);
      expect(on(2026, 3, 20), ['Ramazan Bayramı · 1. gün']);
      expect(on(2026, 3, 22), ['Ramazan Bayramı · 3. gün']);
      expect(on(2026, 3, 23), isEmpty);
      expect(on(2027, 3, 9), ['Ramazan Bayramı · 1. gün']);
    });

    test('Kurban Bayramı dört gün sürer', () {
      expect(on(2026, 5, 26), ['Kurban Bayramı · Arife']);
      expect(on(2026, 5, 30), ['Kurban Bayramı · 4. gün']);
      expect(on(2026, 5, 31), isEmpty);
    });

    test("2033'te iki Ramazan Bayramı var", () {
      expect(on(2033, 1, 2), ['Ramazan Bayramı · 1. gün']);
      expect(on(2033, 12, 23), ['Ramazan Bayramı · 1. gün']);
    });

    test('kapalıyken işaret yok', () {
      expect(
        dayMarksOn(
          DateTime(2026, 10, 29),
          tasks: [],
          holidays: const HolidayPrefs(enabled: false),
        ),
        isEmpty,
      );
      expect(
        dayMarksOn(
          DateTime(2026, 10, 29),
          tasks: [],
          holidays: const HolidayPrefs(),
        ),
        hasLength(1),
      );
    });
  });

  group('G2b — özel gün hatırlatması', () {
    Task day(SpecialRemind r) => Task(
      title: 'Annem',
      date: DateTime(1970, 10, 9),
      color: const Color(0xFFFF3D8B),
      repeat: const Repeat(RepeatType.yearly),
      special: true,
      birthYear: 1970,
      specialRemind: r,
    );
    final now = DateTime(2026, 10, 7, 12);

    test('varsayılan hatırlatma yok', () {
      expect(
        planReminders(
          [day(SpecialRemind.none)],
          now: now,
          settings: const ReminderSettings(),
        ),
        isEmpty,
      );
    });

    test('bir gün önce 20:00', () {
      final r = planReminders(
        [day(SpecialRemind.dayBefore)],
        now: now,
        settings: const ReminderSettings(includeRoutines: false),
      ).single;
      expect(r.at, DateTime(2026, 10, 8, 20));
      expect(r.title, 'Annem · 56 yaşında');
      expect(r.body, 'Yarın');
    });

    test('o gün 09:00', () {
      final r = planReminders(
        [day(SpecialRemind.sameDay)],
        now: now,
        settings: const ReminderSettings(),
      ).single;
      expect(r.at, DateTime(2026, 10, 9, 9));
    });

    test('JSON turunda korunur', () {
      expect(
        Task.fromJson(day(SpecialRemind.sameDay).toJson()).specialRemind,
        SpecialRemind.sameDay,
      );
    });
  });

  group('G3b — tek tek bayram', () {
    test('gizlenen bayram işaret vermez, arifesi de', () {
      const prefs = HolidayPrefs(hidden: {'Ramazan Bayramı'});
      expect(
        dayMarksOn(DateTime(2026, 3, 19), tasks: [], holidays: prefs),
        isEmpty,
      );
      expect(
        dayMarksOn(DateTime(2026, 10, 29), tasks: [], holidays: prefs),
        hasLength(1),
      );
    });

    test('tercih kodlanıp geri okunur, eski kayıt da okunur', () {
      const prefs = HolidayPrefs(hidden: {'Zafer Bayramı', 'Yılbaşı'});
      final back = HolidayPrefs.decode(prefs.encode());
      expect(back.enabled, isTrue);
      expect(back.hidden, {'Zafer Bayramı', 'Yılbaşı'});
      expect(HolidayPrefs.decode('off').enabled, isFalse);
      expect(HolidayPrefs.decode(null).enabled, isTrue);
    });

    test('her bayram anahtarı listede', () {
      for (var m = 1; m <= 12; m++) {
        for (var d = 1; d <= 31; d++) {
          if (d > DateUtils.getDaysInMonth(2026, m)) continue;
          for (final h in holidaysOn(DateTime(2026, m, d))) {
            expect(kHolidayKeys, contains(h.key));
          }
        }
      }
    });
  });

  group('Sütun tonu — milli bayram, resmî tatil, doğum günü', () {
    Task arda() => Task(
      title: "Arda'nın doğum günü",
      date: DateTime(2000, 8, 30),
      color: const Color(0xFF7FB2E5),
      repeat: const Repeat(RepeatType.yearly),
      special: true,
    );

    Color? tintOn(DateTime day, {List<Task> tasks = const []}) => dayTintOf(
      dayMarksOn(day, tasks: tasks, holidays: const HolidayPrefs()),
    );

    test('üç tür üç ayrı renk', () {
      expect(tintOn(DateTime(2026, 10, 29)), kHolidayColor);
      expect(tintOn(DateTime(2026, 1, 1)), kOfficialHolidayColor);
      expect(tintOn(DateTime(2026, 3, 20)), kOfficialHolidayColor);
      expect(
        tintOn(
          DateTime(2026, 8, 31),
          tasks: [arda()..date = DateTime(2000, 8, 31)],
        ),
        kPersonalDayColor,
      );
      expect(tintOn(DateTime(2026, 10, 14)), isNull);
    });

    test('doğum günü milli bayrama denk gelirse sütun bayram renginde', () {
      expect(tintOn(DateTime(2026, 8, 30), tasks: [arda()]), kHolidayColor);
    });

    test('kullanıcının milli bayramı ve resmî tatili kendi renginde', () {
      Task own(SpecialKind kind) => Task(
        title: 'Bağımsızlık Günü',
        date: DateTime(2000, 7, 4),
        color: const Color(0xFF7FB2E5),
        repeat: const Repeat(RepeatType.yearly),
        special: true,
        specialKind: kind,
      );
      final day = DateTime(2026, 7, 4);
      expect(tintOn(day, tasks: [own(SpecialKind.national)]), kHolidayColor);
      expect(
        tintOn(day, tasks: [own(SpecialKind.official)]),
        kOfficialHolidayColor,
      );
      expect(
        tintOn(day, tasks: [own(SpecialKind.birthday)]),
        kPersonalDayColor,
      );
    });

    test('tür kayda yazılır; anahtarı olmayan eski kayıt doğum günü', () {
      final t = arda()..specialKind = SpecialKind.national;
      expect(Task.fromJson(t.toJson()).specialKind, SpecialKind.national);
      final old = arda().toJson()..remove('specialKind');
      expect(Task.fromJson(old).specialKind, SpecialKind.birthday);
      expect(arda().toJson().containsKey('specialKind'), isFalse);
    });

    test('milli bayram simgesi hilal ve yildiz (starAndCrescentFill)', () {
      expect(specialKindIcon(SpecialKind.national), Ic.starAndCrescentFill);
      final marks = dayMarksOn(
        DateTime(2026, 10, 29),
        tasks: const [],
        holidays: const HolidayPrefs(),
      );
      expect(marks.single.icon, Ic.starAndCrescentFill);
    });

    test('yalnız dört bayram milli', () {
      final national = [
        for (final k in kFixedHolidays.values)
          if (kNationalHolidays.contains(k)) k,
      ];
      expect(national, hasLength(4));
      expect(kNationalHolidays.contains('Yılbaşı'), isFalse);
    });
  });

  testWidgets('telefon genişliğinde Özel Gün düzenleyicisi taşmaz', (
    tester,
  ) async {
    TaskRepository.all.clear();
    addTearDown(TaskRepository.all.clear);
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    late BuildContext ctx;
    await pumpApp(
      tester,
      Builder(
        builder: (context) {
          ctx = context;
          return const Scaffold(body: SizedBox.shrink());
        },
      ),
    );
    unawaited(showTaskEditor(ctx, date: DateTime(2026, 10, 7), special: true));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tür'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Hatırlatma'));
    await tester.tap(find.text('Hatırlatma'));
    await tester.pumpAndSettle();
    // Özel günün rengi türünden gelir: kategori satırı hiç görünmez.
    expect(find.text('Kategori'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
