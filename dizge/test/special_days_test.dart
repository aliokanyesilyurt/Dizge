import 'dart:async';

import 'package:dizge/core/holidays.dart';
import 'package:dizge/core/special_days.dart';
import 'package:dizge/models/task.dart';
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
        holidays: true,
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
      await tap(find.text('Özel Gün'));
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
        dayMarksOn(DateTime(2026, 10, 29), tasks: [], holidays: false),
        isEmpty,
      );
      expect(
        dayMarksOn(DateTime(2026, 10, 29), tasks: [], holidays: true),
        hasLength(1),
      );
    });
  });
}
