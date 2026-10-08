import 'dart:typed_data';

/// Ortak boş saat motoru (E2) — saf Dart, Flutter içe aktarmaz.
///
/// ## Neden bit dizisi
///
/// Bir gün 15 dakikalık 96 dilim. Her dilim bir bit: "biri bu dilimde meşgul
/// mü". Herkesin boş olduğu dilimler, bütün meşguliyetlerin **birleşiminin**
/// tersidir — kişi kişi kesişim almaya gerek yok, `OR` yeter. Kimin meşgul
/// olduğu değil, birinin meşgul olup olmadığı önemli.
///
/// ## Neden `Uint32List`, `int` değil
///
/// Uygulamanın web sürümü var. Dart'ın `int`'i web'de bir JS sayısıdır ve bit
/// operatörleri orada **32 bit** çalışır: 96 biti tek `int`e, hatta 64'ü bile
/// sığdırmak web'de sessizce yanlış sonuç verirdi. Gün başına üç 32 bitlik
/// kelime her iki platformda aynı davranır (plan §3 D3).

/// Bir dilimin uzunluğu: ızgaranın en ince adımı.
const int kSlotMinutes = 15;
const int kSlotsPerHour = 60 ~/ kSlotMinutes;
const int kSlotsPerDay = 24 * kSlotsPerHour;
const int _wordsPerDay = kSlotsPerDay ~/ 32;

/// Ortak boş saat aranan pencere ve en kısa boşluk (karar K3, 8 Ekim).
const double kFreeWindowStart = 9;
const double kFreeWindowEnd = 22;
const double kMinFreeHours = 0.5;

/// Birinin meşgul olduğu bir aralık. [day] aralığın kaçıncı günü (0 tabanlı);
/// saatler ondalık (`9.5` = 09:30).
class BusySpan {
  const BusySpan(this.day, this.start, this.end);

  final int day;
  final double start;
  final double end;

  @override
  String toString() => 'BusySpan($day, $start–$end)';
}

/// Herkesin boş olduğu bir aralık.
class FreeSlot {
  const FreeSlot(this.day, this.start, this.end);

  final int day;
  final double start;
  final double end;

  double get hours => end - start;

  @override
  bool operator ==(Object other) =>
      other is FreeSlot &&
      other.day == day &&
      other.start == start &&
      other.end == end;

  @override
  int get hashCode => Object.hash(day, start, end);

  @override
  String toString() => 'FreeSlot($day, $start–$end)';
}

/// [days] günlük bir aralığın meşguliyet haritası.
class BusyMask {
  BusyMask(this.days) : words = Uint32List(days * _wordsPerDay);

  final int days;
  final Uint32List words;

  /// [start, end) aralığını meşgul işaretler.
  ///
  /// Kısmen dolu dilim **dolu** sayılır: 09:10'da biten bir iş 09:00–09:15
  /// dilimini kapatır. Tersi, toplantıyı birinin işinin son beş dakikasına
  /// denk getirirdi.
  void mark(int day, double start, double end) {
    if (day < 0 || day >= days || end <= start) return;
    final from = (start * kSlotsPerHour).floor().clamp(0, kSlotsPerDay);
    final to = (end * kSlotsPerHour).ceil().clamp(0, kSlotsPerDay);
    for (var s = from; s < to; s++) {
      final i = day * _wordsPerDay + (s >> 5);
      words[i] = words[i] | (1 << (s & 31));
    }
  }

  bool isBusy(int day, int slot) {
    final w = words[day * _wordsPerDay + (slot >> 5)];
    return (w >> (slot & 31)) & 1 == 1;
  }
}

/// Meşgul aralıklardan, pencere içindeki ortak boşlukları çıkarır.
///
/// Gece 03:00'ü "herkes boş" diye önermemek için yalnız [windowStart]–
/// [windowEnd] arasına bakılır; [minHours]'tan kısa boşluklar atılır.
List<FreeSlot> freeSlots(
  List<BusySpan> spans, {
  required int days,
  double windowStart = kFreeWindowStart,
  double windowEnd = kFreeWindowEnd,
  double minHours = kMinFreeHours,
}) {
  final mask = BusyMask(days);
  for (final s in spans) {
    mask.mark(s.day, s.start, s.end);
  }

  final from = (windowStart * kSlotsPerHour).ceil();
  final to = (windowEnd * kSlotsPerHour).floor();
  final minSlots = (minHours * kSlotsPerHour).ceil();
  final out = <FreeSlot>[];

  for (var d = 0; d < days; d++) {
    int? runStart;
    for (var s = from; s <= to; s++) {
      final free = s < to && !mask.isBusy(d, s);
      if (free) {
        runStart ??= s;
      } else if (runStart != null) {
        if (s - runStart >= minSlots) {
          out.add(FreeSlot(d, runStart / kSlotsPerHour, s / kSlotsPerHour));
        }
        runStart = null;
      }
    }
  }
  return out;
}

/// [freeSlots]'un tek argümanlı hâli: `compute` yalnız tek mesaj taşır.
List<FreeSlot> freeSlotsFor(({List<BusySpan> spans, int days}) job) =>
    freeSlots(job.spans, days: job.days);
