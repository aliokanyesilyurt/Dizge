import 'package:dizge/models/task.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// G1 — yıllık tekrar.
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
}
