/// Bir günün başlığına düşen işaretler: kullanıcının özel günleri (G2) ve
/// hazır bayramlar (G3).
library;

import 'package:flutter/material.dart';

import '../models/task.dart';
import 'holidays.dart';

/// Bayram şeridinin rengi: kırmızı kategoriyle aynı ton, bayrak kırmızısı.
const Color kHolidayColor = Color(0xFFFF5C5C);

/// Takvimde bir günün başlığındaki tek işaret.
class DayMark {
  const DayMark({
    required this.title,
    required this.color,
    required this.icon,
    this.task,
  });

  final String title;
  final Color color;
  final IconData icon;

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
          color: kHolidayColor,
          icon: h.religious ? Icons.nightlight_round : Icons.flag_rounded,
        ),
    for (final t in tasks)
      if (t.occursAsSpecialOn(day))
        DayMark(
          title: _specialTitle(t, day),
          color: t.color,
          icon: t.birthYear != null ? Icons.cake_rounded : Icons.star_rounded,
          task: t,
        ),
  ];
}

String _specialTitle(Task t, DateTime day) {
  final age = t.ageOn(day);
  final title = t.title.isEmpty ? 'Özel gün' : t.title;
  return age == null || age == 0 ? title : '$title · $age yaşında';
}
