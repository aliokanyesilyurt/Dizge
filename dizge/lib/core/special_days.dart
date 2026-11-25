/// Bir günün başlığına düşen işaretler: kullanıcının özel günleri (G2) ve
/// hazır bayramlar (G3).
library;

import 'package:flutter/material.dart';

import '../models/task.dart';
import '../theme/icons.dart';
import 'holidays.dart';

/// Milli bayramın rengi: kırmızı kategoriyle aynı ton, bayrak kırmızısı.
const Color kHolidayColor = Color(0xFFFF5C5C);

/// Diğer resmî tatillerin (yılbaşı, dini bayramlar…) rengi: kehribar.
const Color kOfficialHolidayColor = Color(0xFFF5B841);

/// Doğum gününün rengi: su yeşili. Bayramların kırmızı ve kehribarından da,
/// uygulamanın camgöbeği vurgusundan da ayrışsın diye yeşile çekik.
const Color kPersonalDayColor = Color(0xFF3DD6A3);

/// İşaretin türü: haftalık ızgarada sütunu hangi renge boyayacağını seçer.
enum DayMarkKind { national, official, personal }

/// Sütun zemininin işaret rengini ne kadar taşıdığı: yazıyı ezmeyecek kadar
/// hafif, günü bütün ızgarada "özel" okutacak kadar belirgin.
const double kDayTintAlpha = 0.14;

/// Takvimde bir günün başlığındaki tek işaret.
class DayMark {
  const DayMark({
    required this.title,
    required this.color,
    required this.icon,
    required this.kind,
    this.task,
  });

  final String title;
  final Color color;
  final IconData icon;
  final DayMarkKind kind;

  /// Kullanıcının özel günüyse kaydı (dokununca düzenlemek için); bayramsa null.
  final Task? task;
}

/// [day] gününün işaretleri: önce bayramlar, sonra kullanıcının özel günleri.
List<DayMark> dayMarksOn(
  DateTime day, {
  required Iterable<Task> tasks,
  required HolidayPrefs holidays,
}) {
  return [
    for (final h in holidaysOn(day))
      if (holidays.shows(h))
        DayMark(
          title: h.title,
          color: h.national ? kHolidayColor : kOfficialHolidayColor,
          icon: h.religious
              ? Ic.moonStars
              : (h.national ? Ic.starAndCrescentFill : Ic.calendarCheck),
          kind: h.national ? DayMarkKind.national : DayMarkKind.official,
        ),
    for (final t in tasks)
      if (t.occursAsSpecialOn(day))
        DayMark(
          title: _specialTitle(t, day),
          // Kaydın kategori rengi değil, türün rengi: doğum günü hobi
          // kategorisinde açılsa bile su yeşili okunsun.
          color: specialKindColor(t.specialKind),
          icon: specialKindIcon(t.specialKind),
          kind: switch (t.specialKind) {
            SpecialKind.birthday => DayMarkKind.personal,
            SpecialKind.national => DayMarkKind.national,
            SpecialKind.official => DayMarkKind.official,
          },
          task: t,
        ),
  ];
}

/// Özel günün türünün simgesi: başlıkta da düzenleyicide de aynı.
IconData specialKindIcon(SpecialKind kind) => switch (kind) {
  SpecialKind.birthday => Ic.cakeFill,
  SpecialKind.national => Ic.starAndCrescentFill,
  SpecialKind.official => Ic.calendarCheck,
};

/// Özel günün türünün rengi: sütun tonu, başlık rozeti ve kaydın kendisi.
Color specialKindColor(SpecialKind kind) => switch (kind) {
  SpecialKind.birthday => kPersonalDayColor,
  SpecialKind.national => kHolidayColor,
  SpecialKind.official => kOfficialHolidayColor,
};

/// Haftalık ızgarada günün sütun rengi; işaret yoksa null.
///
/// Aynı güne iki işaret düşerse (30 Ağustos'ta bir doğum günü) öncelik milli
/// bayramda, sonra resmî tatilde: sütun tek renk taşıyabilir.
Color? dayTintOf(List<DayMark> marks) {
  if (marks.isEmpty) return null;
  final kind = marks
      .map((m) => m.kind)
      .reduce((a, b) => a.index <= b.index ? a : b);
  return switch (kind) {
    DayMarkKind.national => kHolidayColor,
    DayMarkKind.official => kOfficialHolidayColor,
    DayMarkKind.personal => kPersonalDayColor,
  };
}

String _specialTitle(Task t, DateTime day) {
  final age = t.ageOn(day);
  final title = t.title.isEmpty ? 'Özel gün' : t.title;
  return age == null || age == 0 ? title : '$title · $age yaşında';
}
