import 'package:dizge/core/ink_logic.dart';
import 'package:dizge/core/time_grid.dart';
import 'package:dizge/widgets/ink_field.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Kalem planı K1/K3/K5: öbekleme, saat/süre eşlemesi, işaretler ve metin
/// ekleme — gerçek kalem olmadan.
void main() {
  const m = GridMetrics(hourHeight: 60);

  group('saat ve süre (§6)', () {
    test('14:00 hücresinin üst yarısı 14:00, alt yarısı 14:30', () {
      final top = inkTimedSlot(
        top: 14 * 60 + 5,
        bottom: 14 * 60 + 50,
        metrics: m,
      );
      expect(top.start, 14);
      final low = inkTimedSlot(
        top: 14 * 60 + 35,
        bottom: 14 * 60 + 55,
        metrics: m,
      );
      expect(low.start, 14.5);
    });

    test('süre yazının boyu, 15 dakikaya yuvarlanır, en az 30 dakika', () {
      final short = inkTimedSlot(top: 600, bottom: 610, metrics: m);
      expect(short.duration, 0.5);
      // 10:00'dan 12:05'e uzanan yazı: iki saatlik iş.
      final long = inkTimedSlot(top: 600, bottom: 725, metrics: m);
      expect(long.start, 10);
      expect(long.duration, 2);
    });

    test('parmakla yazınca süre 1 saat', () {
      final s = inkTimedSlot(top: 600, bottom: 900, metrics: m, finger: true);
      expect(s.duration, 1);
    });

    test('gece yarısını aşmaz: başlangıç geriye kayar', () {
      final s = inkTimedSlot(
        top: 23.5 * 60 + 2,
        bottom: 24 * 60,
        metrics: m,
        finger: true,
      );
      expect(s.start + s.duration, lessThanOrEqualTo(24));
      expect(s.duration, 1);
      expect(s.start, 23);
    });
  });

  group('öbek', () {
    const chunk = Rect.fromLTWH(100, 100, 80, 30);

    test('yakına düşen vuruş aynı öbeğe katılır', () {
      expect(inkStartsNewChunk(chunk, const Offset(190, 110)), isFalse);
    });

    test('uzağa ya da başka hedefe düşen vuruş yeni öbek açar', () {
      expect(inkStartsNewChunk(chunk, const Offset(600, 110)), isTrue);
      expect(
        inkStartsNewChunk(chunk, const Offset(190, 110), targetChanged: true),
        isTrue,
      );
    });

    test('tek nokta yazı sayılmaz', () {
      expect(
        inkIsStray([
          [const Offset(5, 5), const Offset(6, 6)],
        ]),
        isTrue,
      );
      expect(
        inkIsStray([
          [const Offset(5, 5), const Offset(40, 6)],
        ]),
        isFalse,
      );
    });

    test('satırlar tek başlığa iner', () {
      expect(inkTitle([' Diş ', '', 'hekimi  ']), 'Diş hekimi');
    });
  });

  group('işaretler (§7)', () {
    const block = Rect.fromLTWH(0, 0, 100, 40);

    test('bloğu boydan boya kesen yatay çizgi: üstünü çizmek', () {
      expect(
        classifyInkGesture([
          [for (var x = 5.0; x <= 90; x += 5) Offset(x, 20 + (x % 3))],
        ], block),
        InkGesture.strike,
      );
    });

    test('kısa yatay çizgi işaret değil', () {
      expect(
        classifyInkGesture([
          [for (var x = 5.0; x <= 40; x += 5) Offset(x, 20)],
        ], block),
        isNull,
      );
    });

    test('ileri geri karalama: havuza gönderir', () {
      final zig = <Offset>[
        for (var i = 0; i < 6; i++) ...[
          Offset(10, 5.0 + i * 5),
          Offset(70, 7.0 + i * 5),
        ],
      ];
      expect(classifyInkGesture([zig], block), InkGesture.scribble);
    });

    test('birden çok vuruş yazıdır', () {
      expect(
        classifyInkGesture([
          [const Offset(0, 20), const Offset(50, 20), const Offset(95, 20)],
          [const Offset(0, 30), const Offset(95, 30), const Offset(96, 30)],
        ], block),
        isNull,
      );
    });
  });

  group('metin alanına ekleme (K4)', () {
    test('imlecin yerine, araya boşlukla', () {
      const v = TextEditingValue(
        text: 'Annemi',
        selection: TextSelection.collapsed(offset: 6),
      );
      final r = inkInsert(v, 'ara');
      expect(r.text, 'Annemi ara');
      expect(r.selection.baseOffset, 10);
    });

    test('boş alana boşluksuz, seçimin yerine', () {
      expect(inkInsert(TextEditingValue.empty, ' süt ').text, 'süt');
      const v = TextEditingValue(
        text: 'ekmek al',
        selection: TextSelection(baseOffset: 0, extentOffset: 5),
      );
      expect(inkInsert(v, 'süt').text, 'süt al');
    });
  });
}
