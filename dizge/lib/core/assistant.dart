/// Asistanın API'siz sürümü (asistan planı §8): komut metni, sohbetten gelen
/// JSON'un okunması ve taslağın çakışma denetimi.
///
/// Burada depoya **hiçbir şey yazılmaz**. Yapıştırılan metin dışarıdan gelen,
/// güvenilmeyen bir veri: yalnız tanınan alanlar okunur, kalanı atılır. Sonuç
/// her zaman bir taslaktır; iş ancak kullanıcı onaylayınca doğar.
library;

import 'dart:convert';

import '../models/habit.dart';
import '../models/node.dart';
import '../models/task.dart';
import 'special_days.dart';

/// Komutun ilk satırı. Yanlışlıkla cevap yerine komutun kendisi yapıştırılırsa
/// buradan tanınır.
const String kAssistantMarker = 'Dizge Asistan komutu';

/// Tek yapıştırmada okunacak en uzun metin ve en çok kayıt.
const int kAssistantMaxChars = 200000;
const int kAssistantMaxOps = 200;

/// Komutta dolu saatlerin verildiği gün sayısı.
const int kAssistantBusyDays = 7;

/// Çakışma aranan ufuk: aylık rutinler dışında her tekrar buna sığar.
const int _conflictDays = 28;

const int _maxTitle = 200;
const int _maxNote = 2000;

const _dayNames = [
  'Pazartesi',
  'Salı',
  'Çarşamba',
  'Perşembe',
  'Cuma',
  'Cumartesi',
  'Pazar',
];

enum DraftKind { task, pool, special, habit }

/// Sohbetten gelen tek öneri; henüz kullanıcının işi değil.
class AssistantDraft {
  const AssistantDraft({
    required this.id,
    required this.kind,
    required this.title,
    required this.when,
    this.tasks = const [],
    this.habit,
    this.selected = true,
  });

  final String id;
  final DraftKind kind;
  final String title;

  /// "Sal, Per · 19:00 – 20:30" gibi okunur özet.
  final String when;

  /// Onaylanınca yazılacak işler. Çoğunlukla bir; gece yarısını aşan iş iki
  /// parça (takvimde bir iş günün dışına taşamıyor).
  final List<Task> tasks;
  final Habit? habit;
  final bool selected;

  AssistantDraft withSelected(bool value) => AssistantDraft(
    id: id,
    kind: kind,
    title: title,
    when: when,
    tasks: tasks,
    habit: habit,
    selected: value,
  );
}

/// Yapıştırılan cevabın okunmuş hâli.
class AssistantReply {
  const AssistantReply({
    required this.drafts,
    this.question,
    this.skipped = const [],
  });

  final List<AssistantDraft> drafts;

  /// Sohbetin sorusu; belirsizlik yoksa null.
  final String? question;

  /// Okunamayan kayıtlar ve nedeni. Sessizce düşmesinler diye ekranda yazar.
  final List<String> skipped;
}

// --- Komut --------------------------------------------------------------------

/// Sohbete yapıştırılacak komut.
///
/// Takvimden yalnız önümüzdeki günlerin **dolu aralıkları** girer; iş adları
/// girmez (plan §Ad).
String assistantPrompt({
  required String request,
  required DateTime now,
  required List<TaskCategory> categories,
  required List<Task> Function(DateTime day) tasksOn,
}) {
  final today = Task.dayKey(now);
  final names = jsonEncode([for (final c in categories) c.label]);
  final busy = [
    for (var i = 0; i < kAssistantBusyDays; i++)
      ?_busyLine(_addDays(today, i), tasksOn),
  ];
  final wish = request.trim();

  return '''
$kAssistantMarker
Sen bir takvim asistanısın. Aşağıdaki isteği ve varsa eklediğim görselleri (ders programı, vardiya çizelgesi, tablo) programa çevir.

Cevabın yalnız tek bir ```json kod bloğu olsun, başka bir şey yazma. Biçim:
{
  "ops": [
    {"op": "task", "title": "...", "repeat": "once" | "daily" | "weekly" | "monthly" | "yearly", "date": "YYYY-AA-GG" | null, "weekdays": [1-7], "until": "YYYY-AA-GG" | null, "start": "SS:DD" | null, "end": "SS:DD" | null, "category": "..." | null, "energy": "high" | "medium" | "low" | "discharge" | null, "place": "..." | null, "note": "..." | null},
    {"op": "habit", "title": "...", "perWeek": 1-7, "category": "..." | null},
    {"op": "special", "title": "...", "date": "AA-GG", "kind": "birthday" | "national" | "official", "birthYear": 1990 | null},
    {"op": "pool", "title": "...", "category": "..." | null, "note": "..." | null}
  ],
  "question": null
}

Kurallar:
- task: günü belli iş. Tek günlük işte repeat "once" ve date dolu. Haftalık işte weekdays dolu (1 = Pazartesi, 7 = Pazar). Tekrar eden işte date başladığı gün, bilinmiyorsa null. until bittiği gün, süresizse null.
- Saat 24 saatlik düzende. Saati belli değilse start ve end null. Yalnız bir an ise (ör. birini aramak) end null. Gece yarısını aşan işte end ertesi günün saati (ör. 23:00-07:00).
- habit: günü ve saati belli olmayan, haftada birkaç kez yapılacak alışkanlık.
- special: doğum günü, yıldönümü, bayram.
- pool: günü belli olmayan iş.
- category yalnız şu adlardan biri olsun: $names. Uymuyorsa null.
- Saatini benim vermediğim işleri dolu saatlerle çakıştırma.
- Olmayan bilgiyi uydurma. Belirsiz bir şey varsa question alanına tek bir soru yaz, emin olduklarını yine ops'a koy.
- Sonradan düzeltme istersem listenin tamamını yeni hâliyle aynı biçimde ver.

Bugün: ${dateToKey(today)} ${_dayNames[today.weekday - 1]}
Önümüzdeki $kAssistantBusyDays günde dolu saatlerim:
${busy.isEmpty ? '- yok' : busy.join('\n')}

İstek:
${wish.isEmpty ? '(Eklediğim görselde ya da bir sonraki mesajımda.)' : wish}
''';
}

String? _busyLine(DateTime day, List<Task> Function(DateTime) tasksOn) {
  final spans = [
    for (final t in tasksOn(day))
      if (!t.isSkippedOn(day)) ..._spansOf(t),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  if (spans.isEmpty) return null;

  final merged = <(double, double)>[];
  for (final s in spans) {
    if (merged.isNotEmpty && s.$1 <= merged.last.$2 + 1e-9) {
      final last = merged.removeLast();
      merged.add((last.$1, s.$2 > last.$2 ? s.$2 : last.$2));
    } else {
      merged.add(s);
    }
  }
  final hours = [
    for (final (a, b) in merged) '${Task.formatTime(a)}-${_endText(b)}',
  ].join(', ');
  return '- ${dateToKey(day)} ${_dayNames[day.weekday - 1]}: $hours';
}

/// İşin gün içinde doldurduğu aralıklar; saatsiz ve süresiz işte boş.
List<(double, double)> _spansOf(Task t) {
  if (!t.scheduled || !t.hasDuration) return const [];
  final raw = t.hasManyTimes
      ? [for (final h in t.occurrenceHours) (h, h + t.durationHours)]
      : t.segments;
  return [for (final (a, b) in raw) (a, b > 24 ? 24.0 : b)];
}

// --- Cevabı okumak ------------------------------------------------------------

/// Sohbetin cevabını taslağa çevirir. Okunamıyorsa mesajı kullanıcıya
/// gösterilebilir bir [FormatException] atar.
AssistantReply parseAssistantReply(
  String text, {
  required DateTime now,
  required List<TaskCategory> categories,
}) {
  if (text.trim().isEmpty) {
    throw const FormatException('Önce sohbetin cevabını yapıştır.');
  }
  if (text.length > kAssistantMaxChars) {
    throw const FormatException(
      'Metin çok uzun. Yalnız JSON bloğunu kopyalayıp yapıştır.',
    );
  }

  final root = _findReply(text);
  if (root == null) {
    if (text.contains(kAssistantMarker)) {
      throw const FormatException(
        'Bu, Dizge\'nin komutu. Sohbete yapıştır, sonra oradan gelen cevabı '
        'buraya al.',
      );
    }
    throw const FormatException(
      'JSON bulunamadı ya da yarım kalmış. Sohbetteki kod bloğunun kopyala '
      'düğmesini kullan.',
    );
  }

  final ops = root['ops'] as List;
  final reader = _OpReader(Task.dayKey(now), categories);
  final drafts = <AssistantDraft>[];
  final skipped = <String>[];
  for (var i = 0; i < ops.length && i < kAssistantMaxOps; i++) {
    try {
      drafts.add(reader.read(ops[i], i));
    } on _SkipOp catch (e) {
      final title = ops[i] is Map ? _text((ops[i] as Map)['title'], 40) : null;
      skipped.add('${title ?? '${i + 1}. kayıt'}: ${e.reason}');
    }
  }
  if (ops.length > kAssistantMaxOps) {
    skipped.add(
      'İlk $kAssistantMaxOps kayıt alındı, '
      '${ops.length - kAssistantMaxOps} kayıt dışarıda kaldı',
    );
  }
  return AssistantReply(
    drafts: drafts,
    question: _text(root['question'], 500),
    skipped: skipped,
  );
}

/// Metindeki ilk geçerli cevap nesnesi. Sohbetler JSON'un önüne arkasına
/// cümle ve kod çiti koyabiliyor; dengeli her `{…}` / `[…]` parçası denenir.
Map<String, dynamic>? _findReply(String text) {
  for (var i = 0; i < text.length; i++) {
    final ch = text[i];
    if (ch != '{' && ch != '[') continue;
    final end = _balancedEnd(text, i);
    if (end == null) continue;
    Object? value;
    try {
      value = jsonDecode(text.substring(i, end));
    } on FormatException {
      continue;
    }
    if (value is Map<String, dynamic> && value['ops'] is List) return value;
    // Sarmalayan nesne unutulmuş, liste çıplak gelmiş.
    if (value is List &&
        value.isNotEmpty &&
        value.every((e) => e is Map && e['op'] is String)) {
      return {'ops': value};
    }
  }
  return null;
}

/// [start]'taki ayracın kapandığı yerin bir sonrası; kapanmıyorsa null.
int? _balancedEnd(String text, int start) {
  var depth = 0;
  var inString = false;
  for (var i = start; i < text.length; i++) {
    final ch = text[i];
    if (inString) {
      if (ch == r'\') {
        i++;
      } else if (ch == '"') {
        inString = false;
      }
      continue;
    }
    if (ch == '"') {
      inString = true;
    } else if (ch == '{' || ch == '[') {
      depth++;
    } else if (ch == '}' || ch == ']') {
      if (--depth == 0) return i + 1;
    }
  }
  return null;
}

/// Kayıt taslağa çevrilemiyor.
class _SkipOp implements Exception {
  const _SkipOp(this.reason);
  final String reason;
}

class _OpReader {
  const _OpReader(this.today, this.categories);

  final DateTime today;
  final List<TaskCategory> categories;

  AssistantDraft read(Object? raw, int index) {
    if (raw is! Map) throw const _SkipOp('biçimi tanınmadı');
    final title = _text(raw['title'], _maxTitle);
    if (title == null) throw const _SkipOp('başlığı yok');
    return switch (raw['op']) {
      'task' => _task(raw, title),
      'pool' => _pool(raw, title),
      'habit' => _habit(raw, title, index),
      'special' => _special(raw, title),
      _ => throw const _SkipOp('türü tanınmadı'),
    };
  }

  AssistantDraft _task(Map raw, String title) {
    final date = _date(raw['date'], 'tarihi');
    final weekdays = _weekdays(raw['weekdays']);
    final start = _time(raw['start'], 'başlangıç saati');
    var end = _time(raw['end'], 'bitiş saati');
    if (start == 24) throw const _SkipOp('başlangıç saati geçersiz');

    var type = switch (raw['repeat']) {
      null =>
        weekdays.isEmpty || date != null ? RepeatType.once : RepeatType.weekly,
      final String name =>
        RepeatType.values.where((t) => t.name == name).firstOrNull ??
            (throw const _SkipOp('tekrarı tanınmadı')),
      _ => throw const _SkipOp('tekrarı tanınmadı'),
    };
    if (type == RepeatType.daily &&
        weekdays.isNotEmpty &&
        weekdays.length < 7) {
      type = RepeatType.weekly;
    }

    // Günü belli olmayan tek iş takvime konamaz; uydurmak yerine havuza.
    if (type == RepeatType.once && date == null && weekdays.isEmpty) {
      return _pool(raw, title);
    }
    if (type == RepeatType.weekly && date == null && weekdays.isEmpty) {
      throw const _SkipOp('hangi gün olduğu yazmıyor');
    }
    if ((type == RepeatType.monthly || type == RepeatType.yearly) &&
        date == null) {
      throw const _SkipOp('tarihi yazmıyor');
    }

    final until = type == RepeatType.once
        ? null
        : _date(raw['until'], 'bitiş tarihi');
    final from = date ?? today;
    if (until != null && until.isBefore(from)) {
      throw const _SkipOp('bitiş tarihi başlangıçtan önce');
    }

    // "00:00'da biter" günün sonu demek, ertesi güne taşan bir parça değil.
    if (end == 0 && start != null && start > 0) end = 24;
    final crosses = start != null && end != null && end < start;
    final double duration;
    if (start == null) {
      duration = 1;
    } else if (end == null) {
      duration = 0;
    } else {
      duration = (crosses ? 24 : end) - start;
    }

    final dates = type == RepeatType.once && date == null
        ? [
            for (final w in weekdays.toList()..sort())
              _addDays(today, (w - today.weekday) % 7),
          ]
        : [from];
    final repeat = type == RepeatType.once
        ? const Repeat.once()
        : Repeat(
            type,
            weekdays: type == RepeatType.weekly
                ? (weekdays.isEmpty ? {from.weekday} : weekdays)
                : const {},
            until: until,
          );

    final cat = _category(raw['category']);
    Task make(DateTime day, double? at, double length, Repeat rule) => Task(
      title: title,
      note: _text(raw['note'], _maxNote, multiline: true) ?? '',
      place: _text(raw['place'], _maxTitle) ?? '',
      color: cat.color,
      categoryName: cat.name,
      energy: raw['energy'] is String
          ? Energy.byName(raw['energy'] as String)
          : null,
      date: day,
      startHour: at,
      durationHours: length,
      repeat: rule,
    );

    final tasks = <Task>[
      for (final day in dates) ...[
        make(day, start, duration, repeat),
        // Gece yarısını aşan iş: kalanı ertesi günün başında ikinci parça.
        if (crosses)
          make(
            _addDays(day, 1),
            0,
            end,
            repeat.isRoutine
                ? Repeat(
                    repeat.type,
                    weekdays: {for (final w in repeat.weekdays) w % 7 + 1},
                    until: until == null ? null : _addDays(until, 1),
                  )
                : repeat,
          ),
      ],
    ];

    final dayText = repeat.isRoutine
        ? repeat.describe(from)
        : dates.map(shortDate).join(', ');
    final timeText = start == null
        ? 'Saatsiz'
        : end == null
        ? Task.formatTime(start)
        : '${Task.formatTime(start)} – ${_endText(end)}';
    return AssistantDraft(
      id: tasks.first.id,
      kind: DraftKind.task,
      title: title,
      when: [
        dayText,
        timeText,
        if (repeat.isRoutine && from.isAfter(today))
          '${shortDate(from)} başlar',
        if (until != null) '${shortDate(until)} biter',
      ].join(' · '),
      tasks: tasks,
    );
  }

  AssistantDraft _pool(Map raw, String title) {
    final cat = _category(raw['category']);
    final task = Task(
      title: title,
      note: _text(raw['note'], _maxNote, multiline: true) ?? '',
      color: cat.color,
      categoryName: cat.name,
      date: today,
      inPool: true,
    );
    return AssistantDraft(
      id: task.id,
      kind: DraftKind.pool,
      title: title,
      when: 'Havuz · günü belli değil',
      tasks: [task],
    );
  }

  AssistantDraft _habit(Map raw, String title, int index) {
    final per = raw['perWeek'];
    if (per is! num || !per.isFinite || per < 1) {
      throw const _SkipOp('haftada kaç kez olduğu yazmıyor');
    }
    final target = per.round().clamp(1, 7);
    final habit = Habit(
      title: title,
      color: raw['category'] is String
          ? _category(raw['category']).color
          : kTaskColors[index % 8],
      targetPerWeek: target,
    );
    return AssistantDraft(
      id: habit.id,
      kind: DraftKind.habit,
      title: title,
      when: target == 7
          ? 'Alışkanlık · her gün'
          : 'Alışkanlık · haftada $target',
      habit: habit,
    );
  }

  AssistantDraft _special(Map raw, String title) {
    final value = raw['date'];
    final m = value is String
        ? RegExp(r'^(?:\d{4}-)?(\d{2})-(\d{2})$').firstMatch(value.trim())
        : null;
    if (m == null) throw const _SkipOp('tarihi yazmıyor');
    // 29 Şubat her yıl yok: var olduğu son yıla yazılır, sonraki yıllarda
    // tekrar kuralı onu 28'ine düşürür.
    DateTime? date;
    for (var y = today.year; y > today.year - 9 && date == null; y--) {
      date = _strictDate('${y.toString().padLeft(4, '0')}-${m[1]}-${m[2]}');
    }
    if (date == null) throw const _SkipOp('tarihi geçersiz');

    final kind = SpecialKind.byName(
      raw['kind'] is String ? raw['kind'] as String : null,
    );
    final year = raw['birthYear'];
    final task = Task(
      title: title,
      color: specialKindColor(kind),
      date: date,
      repeat: const Repeat(RepeatType.yearly),
      special: true,
      specialKind: kind,
      birthYear:
          kind == SpecialKind.birthday &&
              year is int &&
              year >= 1900 &&
              year <= today.year
          ? year
          : null,
    );
    return AssistantDraft(
      id: task.id,
      kind: DraftKind.special,
      title: title,
      when: '${kind.label} · ${date.day} ${kMonthNames[date.month - 1]}',
      tasks: [task],
    );
  }

  TaskCategory _category(Object? raw) {
    final key = raw is String ? _key(raw) : '';
    for (final c in categories) {
      if (key.isNotEmpty && (_key(c.label) == key || _key(c.name) == key)) {
        return c;
      }
    }
    return categories.where((c) => c.name == 'Diğer').firstOrNull ??
        categories.first;
  }

  DateTime? _date(Object? raw, String what) {
    if (raw == null) return null;
    final date = raw is String ? _strictDate(raw.trim()) : null;
    return date ?? (throw _SkipOp('$what geçersiz'));
  }

  double? _time(Object? raw, String what) {
    if (raw == null) return null;
    final m = raw is String
        ? RegExp(r'^(\d{1,2})[:.](\d{2})$').firstMatch(raw.trim())
        : null;
    if (m != null) {
      final h = int.parse(m[1]!);
      final min = int.parse(m[2]!);
      if (min < 60 && (h < 24 || (h == 24 && min == 0))) return h + min / 60;
    }
    throw _SkipOp('$what geçersiz');
  }

  Set<int> _weekdays(Object? raw) {
    if (raw == null) return const {};
    if (raw is! List) throw const _SkipOp('günleri geçersiz');
    return {
      for (final e in raw)
        if (e is int && e >= 1 && e <= 7)
          e
        else
          throw const _SkipOp('günleri geçersiz'),
    };
  }
}

/// Boşlukları toplanmış, kırpılmış metin; boş ya da metin değilse null.
String? _text(Object? raw, int max, {bool multiline = false}) {
  if (raw is! String) return null;
  final t = multiline ? raw.trim() : raw.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (t.isEmpty) return null;
  // Rün rün kesiliyor: ortadan bölünen bir emoji bozuk karakter bırakırdı.
  return t.length <= max ? t : String.fromCharCodes(t.runes.take(max));
}

/// `2026-02-30` gibi olmayan günü reddeder; `DateTime.parse` onu sessizce
/// Mart'a kaydırıyor.
DateTime? _strictDate(String s) {
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s)) return null;
  final d = DateTime.tryParse(s);
  return d != null && dateToKey(d) == s ? d : null;
}

/// Takvim günü ekler; yaz saati geçişinde de gün kaymaz.
DateTime _addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

/// Karşılaştırma anahtarı; İ/I Türkçe küçülür.
String _key(String s) => s
    .trim()
    .replaceAll('İ', 'i')
    .replaceAll('I', 'ı')
    .toLowerCase()
    .replaceAll(RegExp(r'\s+'), ' ');

String _endText(double hour) => hour >= 24 ? '24:00' : Task.formatTime(hour);

/// "29 Ara Sal".
String shortDate(DateTime d) =>
    '${d.day} ${kMonthNames[d.month - 1].substring(0, 3)} '
    '${Repeat.weekdayShort[d.weekday - 1]}';

// --- Çakışma ------------------------------------------------------------------

/// Taslağın yanındaki uyarı.
class DraftIssue {
  const DraftIssue(this.text, {this.duplicate = false, this.clash = false});

  final String text;

  /// Başka bir işle aynı saatte.
  final bool clash;

  /// Aynısı zaten var: taslak seçimsiz gelir ki ikinci yapıştırma işleri
  /// çoğaltmasın.
  final bool duplicate;
}

/// Taslakların takvimle ve birbirleriyle çakışmaları, taslak kimliğine göre.
///
/// Çakışmayı sohbete sormuyoruz: takvimin tamamı burada, hesabı kesin.
Map<String, DraftIssue> assistantIssues(
  List<AssistantDraft> drafts, {
  required DateTime now,
  required List<Task> tasks,
  required List<Habit> habits,
}) {
  final today = Task.dayKey(now);
  final byDay = <DateTime, List<Task>>{};
  List<Task> on(DateTime day) => byDay[day] ??= [
    for (final t in tasks)
      if (t.occursOn(day) && !t.isSkippedOn(day)) t,
  ];

  final out = <String, DraftIssue>{};
  for (final d in drafts) {
    final issue = switch (d.kind) {
      DraftKind.habit =>
        habits.any((h) => _key(h.title) == _key(d.title))
            ? const DraftIssue('Bu alışkanlık zaten var', duplicate: true)
            : null,
      DraftKind.pool =>
        tasks.any((t) => t.inPool && _key(t.title) == _key(d.title))
            ? const DraftIssue('Havuzda zaten var', duplicate: true)
            : null,
      DraftKind.special =>
        tasks.any(
              (t) =>
                  t.special &&
                  _key(t.title) == _key(d.title) &&
                  t.date.month == d.tasks.first.date.month &&
                  t.date.day == d.tasks.first.date.day,
            )
            ? const DraftIssue('Bu özel gün zaten var', duplicate: true)
            : null,
      DraftKind.task => _taskIssue(d, drafts, today, on),
    };
    if (issue != null) out[d.id] = issue;
  }
  return out;
}

DraftIssue? _taskIssue(
  AssistantDraft draft,
  List<AssistantDraft> drafts,
  DateTime today,
  List<Task> Function(DateTime) on,
) {
  final others = [
    if (draft.selected)
      for (final o in drafts)
        if (o.id != draft.id && o.selected && o.kind == DraftKind.task)
          ...o.tasks,
  ];

  DraftIssue? clash;
  for (final t in draft.tasks) {
    final from = t.date.isBefore(today) && t.isRoutine ? today : t.date;
    // Aylık ve yıllık tekrarın ilk günü ufkun dışında kalabilir.
    final far =
        t.repeat.type == RepeatType.monthly ||
        t.repeat.type == RepeatType.yearly;
    final days = {
      if (!t.isRoutine || far) t.date,
      if (t.isRoutine)
        for (var i = 0; i < _conflictDays; i++) _addDays(from, i),
    };
    final mine = _spansOf(t);
    for (final day in days) {
      if (!t.occursOn(day)) continue;
      for (final e in on(day)) {
        if (_key(e.title) == _key(t.title) && _sameStart(e, t)) {
          return const DraftIssue('Takvimde zaten var', duplicate: true);
        }
      }
      if (clash != null || mine.isEmpty) continue;
      for (final e in [
        ...on(day),
        for (final o in others)
          if (o.occursOn(day)) o,
      ]) {
        if (_overlaps(mine, _spansOf(e))) {
          final name = e.title.isEmpty ? 'Başlıksız' : e.title;
          clash = DraftIssue(
            '${shortDate(day)} · "$name" ile çakışıyor',
            clash: true,
          );
          break;
        }
      }
    }
  }
  if (clash != null) return clash;
  final first = draft.tasks.first;
  return !first.isRoutine && first.date.isBefore(today)
      ? const DraftIssue('Günü geçmiş')
      : null;
}

bool _sameStart(Task a, Task b) {
  final x = a.startHour, y = b.startHour;
  if (x == null || y == null) return x == y;
  return (x - y).abs() < 1e-6;
}

bool _overlaps(List<(double, double)> a, List<(double, double)> b) {
  for (final (s, e) in a) {
    for (final (s2, e2) in b) {
      if (s < e2 - 1e-9 && s2 < e - 1e-9) return true;
    }
  }
  return false;
}
