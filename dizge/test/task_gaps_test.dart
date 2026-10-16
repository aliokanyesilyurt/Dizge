import 'package:dizge/models/task.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Task _task({double start = 9, double duration = 3, bool fixed = false}) => Task(
  title: 'Rapor',
  color: Colors.blue,
  date: DateTime(2026, 10, 16),
  startHour: start,
  durationHours: duration,
  isFixed: fixed,
);

void main() {
  group('İşi böl — model (M0)', () {
    test('bitiş kaysın: çalışma süresi korunur, iş ara kadar uzar', () {
      final t = _task();
      expect(t.splitAt(10.5, 1, keepEnd: false), isTrue);

      expect(t.durationHours, 3);
      expect(t.segments, [(9.0, 10.5), (11.5, 13.0)]);
      expect(t.spanHours, 4);
      expect(t.endHour, 13);
      expect(t.endString, '13:00');
    });

    test('bitiş kalsın: ara içinden oyulur, ders yine 15:00 biter', () {
      final t = _task(start: 9, duration: 6, fixed: true);
      expect(t.splitAt(12, 1, keepEnd: true), isTrue);

      expect(t.durationHours, 5);
      expect(t.segments, [(9.0, 12.0), (13.0, 15.0)]);
      expect(t.endHour, 15);
    });

    test('birleştir bölmenin tersi', () {
      final kept = _task(duration: 6)..splitAt(12, 1, keepEnd: true);
      expect(kept.mergeGap(0), isTrue);
      expect(kept.durationHours, 6);
      expect(kept.segments, [(9.0, 15.0)]);

      final shifted = _task()..splitAt(10.5, 1, keepEnd: false);
      expect(shifted.mergeGap(0), isTrue);
      expect(shifted.durationHours, 3);
      expect(shifted.endHour, 12);
    });

    test('istediğin kadar ara; parçalar sırayla dizilir', () {
      final t = _task(start: 8, duration: 8);
      expect(t.splitAt(10, 0.5, keepEnd: false), isTrue);
      expect(t.splitAt(13, 1, keepEnd: false), isTrue);
      expect(t.splitAt(9, 0.25, keepEnd: false), isTrue);

      expect(t.liveGaps, hasLength(3));
      expect(t.durationHours, 8);
      expect(t.spanHours, 9.75);
      expect(t.segments.first, (8.0, 9.0));
    });

    test('parça 15 dakikadan kısa kalacaksa bölünmez', () {
      final t = _task();
      expect(t.splitAt(9.1, 0.5, keepEnd: false), isFalse);
      expect(t.splitAt(11.9, 0.5, keepEnd: false), isFalse);
      // Oyulan ara bloğun sonuna taşıyor.
      expect(t.splitAt(11.5, 1, keepEnd: true), isFalse);
      expect(t.gaps, isEmpty);
    });

    test('aranın içine basmak bölmez', () {
      final t = _task()..splitAt(10.5, 1, keepEnd: false);
      expect(t.splitAt(11, 0.5, keepEnd: false), isFalse);
    });

    test('ara uzar/kısalır; oyulmuşta bitiş yerinde kalır', () {
      final shifted = _task()..splitAt(10.5, 1, keepEnd: false);
      expect(shifted.resizeGap(0, 1.25), isTrue);
      expect(shifted.endHour, 13.25);

      final kept = _task(duration: 6)..splitAt(12, 1, keepEnd: true);
      expect(kept.resizeGap(0, 1.5), isTrue);
      expect(kept.endHour, 15);
      expect(kept.durationHours, 4.5);
      expect(kept.resizeGap(0, 2.9), isFalse);
    });

    test('çoklu saatte ve süresiz işte ara yok sayılır', () {
      final many = _task()..setTimes([8, 14]);
      expect(many.splitAt(9, 0.5, keepEnd: false), isFalse);

      final point = _task(duration: 0);
      expect(point.splitAt(9, 0.5, keepEnd: false), isFalse);
    });

    test('süre kısalınca geçersiz kalan ara düşer', () {
      final t = _task()..splitAt(11, 0.5, keepEnd: false);
      t.durationHours = 2;
      expect(t.hasGaps, isFalse);
      expect(t.segments, [(9.0, 11.0)]);
    });

    test('JSON gidiş-dönüş; arasız işte anahtar yazılmaz', () {
      final t = _task(duration: 6)
        ..splitAt(12, 1, keepEnd: true)
        ..splitAt(10, 0.5, keepEnd: false);
      final back = Task.fromJson(t.toJson());
      expect(back.gaps, t.gaps);
      expect(back.segments, t.segments);

      expect(_task().toJson().containsKey('gaps'), isFalse);
      expect(t.copy().gaps, t.gaps);
      expect(t.duplicateTo(DateTime(2026, 10, 17)).gaps, t.gaps);
    });
  });
}
