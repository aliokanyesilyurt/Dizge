/// İşin arasındaki boşluk ("İşi böl" planı, `docs/isi-bol-plani.md`).
///
/// Ara **başlangıca göre değil, çalışma süresine göre** tutuluyor: "2 saat
/// çalıştıktan sonra 1 saat ara". Böylece iş taşındığında parçalar birlikte
/// kayar, ayrıca bir hesap gerekmez.
class TaskGap {
  const TaskGap({
    required this.after,
    required this.length,
    this.carved = false,
  });

  /// Aradan önce kaç saat çalışılmış (net süre içinde).
  final double after;

  /// Aranın uzunluğu (saat).
  final double length;

  /// Ara bloğun içinden mi oyuldu ("Bitiş kalsın")?
  ///
  /// Oyulan ara çalışma süresinden düşülmüştü; birleştirirken o süre geri
  /// verilsin diye işaret saklanıyor. Saklanmasaydı "Birleştir" bölmenin
  /// tersi olmazdı: 09–15 dersin öğle arası kaldırıldığında ders 14:00'te
  /// biterdi.
  final bool carved;

  TaskGap copyWith({double? after, double? length}) => TaskGap(
    after: after ?? this.after,
    length: length ?? this.length,
    carved: carved,
  );

  Map<String, dynamic> toJson() => {
    'after': after,
    'length': length,
    if (carved) 'carved': true,
  };

  static TaskGap? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final after = (raw['after'] as num?)?.toDouble();
    final length = (raw['length'] as num?)?.toDouble();
    if (after == null || length == null || after <= 0 || length <= 0) {
      return null;
    }
    return TaskGap(after: after, length: length, carved: raw['carved'] == true);
  }

  @override
  bool operator ==(Object other) =>
      other is TaskGap &&
      other.after == after &&
      other.length == length &&
      other.carved == carved;

  @override
  int get hashCode => Object.hash(after, length, carved);
}

/// Bir parçanın en kısa hâli. `kMinDurationHours` ile aynı değer; model
/// katmanı ızgara sabitlerine bağlanmasın diye burada ayrıca duruyor.
const double kMinPartHours = 0.25;

/// İlk bölmede önerilen ara (16 Ekim kararı).
const double kDefaultGapHours = 0.5;

/// Kayıttan okunan araları geçerli hâle getirir: sıralı, süre içinde ve her
/// parça en az [kMinPartHours].
///
/// Geçersiz ara sessizce düşüyor: süre düzenleyiciden kısaltıldığında son
/// aranın ötesinde çalışma kalmayabilir. Hatayla açılmayan bir iş, bir aranın
/// kaybolmasından pahalı.
List<TaskGap> normalizeGaps(Iterable<TaskGap> raw, double duration) {
  final sorted = raw.toList()..sort((a, b) => a.after.compareTo(b.after));
  final out = <TaskGap>[];
  var prev = 0.0;
  for (final g in sorted) {
    if (g.length < kMinPartHours - 1e-9) continue;
    if (g.after - prev < kMinPartHours - 1e-9) continue;
    if (duration - g.after < kMinPartHours - 1e-9) continue;
    out.add(g);
    prev = g.after;
  }
  return out;
}

/// [start]'tan başlayan, [duration] saat çalışmalı ve [gaps] aralı işin duvar
/// saatindeki parçaları: `[(09.0, 10.5), (11.5, 13.0)]`.
///
/// Gün sonunu (24) aşan kısım kesilir; tamamen dışarıda kalan parça düşer.
List<(double, double)> segmentsOf(
  double start,
  double duration,
  List<TaskGap> gaps,
) {
  final out = <(double, double)>[];
  var wall = start;
  var worked = 0.0;
  for (final g in gaps) {
    final partEnd = wall + (g.after - worked);
    out.add((wall, partEnd));
    wall = partEnd + g.length;
    worked = g.after;
  }
  out.add((wall, wall + (duration - worked)));
  return [
    for (final (a, b) in out)
      if (a < 24) (a, b > 24 ? 24.0 : b),
  ];
}
