/// Son günün metinleri (son-gün planı S4). Saf: ekranlar aynı cümleyi
/// kursun, testler widget kurmadan sınayabilsin.
library;

import '../models/task.dart';

const List<String> _months = [
  'Oca',
  'Şub',
  'Mar',
  'Nis',
  'May',
  'Haz',
  'Tem',
  'Ağu',
  'Eyl',
  'Eki',
  'Kas',
  'Ara',
];

/// Arayüzdeki adı. Tek yerde ki ekranlar arasında "Son gün" / "Bitiş" /
/// "Termin" diye dağılmasın.
const String kDueName = 'Son gün';

/// "Bugün", "Yarın" ya da "3 Eki". Seçicide ve hapta.
String dueShortLabel(DateTime due, DateTime today) {
  final days = Task.dayKey(due).difference(Task.dayKey(today)).inDays;
  if (days == 0) return 'Bugün';
  if (days == 1) return 'Yarın';
  return '${due.day} ${_months[due.month - 1]}';
}

/// Rozetin metni: geçtiyse kaç gün geçtiği, değilse [dueShortLabel].
///
/// Geçen son günde tarih değil gecikme yazıyor: "25 Eyl" okuyanın bugünle
/// kıyaslaması gerekir, "2 gün geçti" kıyası onun yerine yapmış olur.
String dueBadgeLabel(Task task, DateTime today) {
  final due = task.dueDate;
  if (due == null) return '';
  final late = Task.dayKey(today).difference(Task.dayKey(due)).inDays;
  if (late > 0) return '$late gün geçti';
  return dueShortLabel(due, today);
}

/// Rozet çizilecek mi? Çağrı yerleri boş rozetin etrafına ara verici koymasın.
bool showsDue(Task task, [DateTime? today]) =>
    task.dueState(today ?? DateTime.now()) != DueState.none;
