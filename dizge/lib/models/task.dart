import 'package:flutter/material.dart';
import 'node.dart';
import 'task_gap.dart';

export 'task_gap.dart';

/// Elle çizilmiş açıklama (kalem/parmak ile). Strokes, [size] uzayında saklanır.
class Sketch {
  final List<List<Offset>> strokes;
  final Size size;
  final Color color;
  const Sketch(this.strokes, this.size, this.color);

  bool get isEmpty => strokes.every((s) => s.isEmpty);

  Map<String, dynamic> toJson() => {
    'strokes': strokes.map((s) => s.map((o) => [o.dx, o.dy]).toList()).toList(),
    'w': size.width,
    'h': size.height,
    'color': colorToHex(color),
  };

  factory Sketch.fromJson(Map<String, dynamic> j) => Sketch(
    (j['strokes'] as List)
        .map(
          (s) => (s as List).map((p) {
            // Nokta [x, y] çifti olarak saklanır; dinamik indeksleme
            // yerine önce listeye daraltıp okuyoruz.
            final xy = (p as List).cast<num>();
            return Offset(xy[0].toDouble(), xy[1].toDouble());
          }).toList(),
        )
        .toList(),
    Size((j['w'] as num).toDouble(), (j['h'] as num).toDouble()),
    colorFromHex(j['color'] as String?),
  );
}

/// Görevin Kanban/pano durumu (TickTick tarzı). Rutinlerde günlük tamamlanma
/// hâlâ [Task.completedOn] üzerinden yürür; bu alan tek seferlik işlerin pano
/// sütununu belirler.
enum TaskStatus { todo, doing, done }

/// İşin istediği zihinsel efor.
///
/// Neden `tags` değil: etiketler serbest metin (`Set<String>`); "Yüksek Efor",
/// "yüksek efor" ve "YuksekEfor" üç ayrı etiket olurdu. Filtre ve renk kapalı
/// bir küme ister.
///
/// Neden `priority` değil: aciliyet ile efor aynı şey değil. Doktor randevusu
/// düşük öncelikli ama yorucu olabilir; iki eksen birbirine karışırsa ikisi de
/// anlamını yitirir.
///
/// Dört kademe, üç değil: asıl kullanım senaryosu — akşam yorgun dönüp
/// "beynimi yakmadan ne yapabilirim" diye bakmak — tam olarak [low] ile
/// [medium] arasından seçmek. Ayrımı silmek özelliğin sebebini silerdi.
///
/// **Sıra anlamlı:** baştan sona azalan efor. [Task.exceedsEnergy] karşılaştırmayı
/// `index` üzerinden yapıyor; araya yeni bir kademe eklenecekse doğru yere
/// eklenmeli. Bir test bu sırayı bekçiliyor.
enum Energy {
  high('Yüksek efor'),
  medium('Orta efor'),
  low('Düşük efor'),
  discharge('Deşarj');

  const Energy(this.label);

  /// Kullanıcıya görünen ad.
  final String label;

  /// Kayıttan okunan ad; tanınmayan ya da eksik değer "belirtilmemiş" demek.
  ///
  /// İleri uyum: bu sürümün tanımadığı bir kademe (başka bir cihazda eklenmiş
  /// olabilir) veriyi düşürmez, yalnız sessizce boş görünür.
  static Energy? byName(String? name) {
    for (final e in Energy.values) {
      if (e.name == name) return e;
    }
    return null;
  }
}

/// Bir işin ne sıklıkla tekrarlandığı.
enum RepeatType {
  once, // tek günlük iş
  daily, // her gün
  weekly, // haftanın seçili günleri
  monthly, // her ayın aynı günü
  yearly, // her yıl aynı gün ve ay (doğum günü, yıldönümü)
}

/// Özel günün türü (O4): haftalık sütunun rengini ve simgeyi seçer.
///
/// Kayıtta anahtar yoksa doğum günü: türden önceki bütün özel günler gül
/// renginde görünüyordu, öyle kalıyor.
enum SpecialKind {
  birthday('Doğum günü'),
  national('Milli bayram'),
  official('Resmî tatil');

  const SpecialKind(this.label);
  final String label;

  static SpecialKind byName(String? name) => SpecialKind.values.firstWhere(
    (k) => k.name == name,
    orElse: () => SpecialKind.birthday,
  );
}

/// Özel gün hatırlatması (G2): ne zaman haber verilsin.
enum SpecialRemind {
  none('Yok'),
  sameDay('O gün 09:00'),
  dayBefore('Bir gün önce 20:00');

  const SpecialRemind(this.label);
  final String label;

  static SpecialRemind byName(String? name) =>
      SpecialRemind.values.where((r) => r.name == name).firstOrNull ??
      SpecialRemind.none;
}

/// Ay adları, Ocak = 0.
const List<String> kMonthNames = [
  'Ocak',
  'Şubat',
  'Mart',
  'Nisan',
  'Mayıs',
  'Haziran',
  'Temmuz',
  'Ağustos',
  'Eylül',
  'Ekim',
  'Kasım',
  'Aralık',
];

/// Tekrar kuralı. [once] dışındakiler "rutin" sayılır.
class Repeat {
  final RepeatType type;

  /// weekly için: 1 = Pazartesi ... 7 = Pazar.
  final Set<int> weekdays;

  /// Rutinin biteceği gün (dahil). null => süresiz.
  final DateTime? until;

  const Repeat.once()
    : type = RepeatType.once,
      weekdays = const {},
      until = null;

  const Repeat(this.type, {this.weekdays = const {}, this.until});

  bool get isRoutine => type != RepeatType.once;

  Repeat copyWith({
    RepeatType? type,
    Set<int>? weekdays,
    DateTime? until,
    bool clearUntil = false,
  }) => Repeat(
    type ?? this.type,
    weekdays: weekdays ?? this.weekdays,
    until: clearUntil ? null : (until ?? this.until),
  );

  Map<String, dynamic> toJson() => {
    'type': type.name,
    'weekdays': (weekdays.toList()..sort()),
    'until': until == null ? null : dateToKey(until!),
  };

  factory Repeat.fromJson(Map<String, dynamic> j) {
    final type = RepeatType.values.firstWhere(
      (t) => t.name == j['type'],
      orElse: () => RepeatType.once,
    );
    return Repeat(
      type,
      weekdays:
          (j['weekdays'] as List?)?.map((e) => (e as num).toInt()).toSet() ??
          const {},
      until: dateFromKeyOrNull(j['until'] as String?),
    );
  }

  static const List<String> weekdayShort = [
    'Pzt',
    'Sal',
    'Çar',
    'Per',
    'Cum',
    'Cmt',
    'Paz',
  ];

  /// "Her gün", "Sal, Per", "Her ayın 12'si" gibi okunur özet.
  String describe(DateTime anchor) {
    switch (type) {
      case RepeatType.once:
        return 'Tek günlük';
      case RepeatType.daily:
        return 'Her gün';
      case RepeatType.weekly:
        if (weekdays.isEmpty) return 'Haftalık';
        if (weekdays.length == 7) return 'Her gün';
        final sorted = weekdays.toList()..sort();
        return sorted.map((d) => weekdayShort[d - 1]).join(', ');
      case RepeatType.monthly:
        return 'Her ayın ${anchor.day}\'i';
      case RepeatType.yearly:
        return 'Her yıl ${anchor.day} ${kMonthNames[anchor.month - 1]}';
    }
  }
}

class Task implements Node {
  @override
  final String id;
  @override
  String title;
  String note; // açıklama (yazılı) — [Node.body] olarak da erişilir
  String place; // yer (isteğe bağlı)
  Sketch? sketch; // açıklama (elle çizilmiş), isteğe bağlı
  double? startHour; // 0.0 - 24.0, null => saatsiz
  double durationHours; // süre (saat cinsinden)

  /// İşin içinde kalması istenen saat aralığı; null => pencere yok.
  ///
  /// Pencere bir **kısıt**, bir süre değil: "09:00–12:00 arasında" demek "üç
  /// saat sürecek" demek değildir — ne kadar süreceğini [durationHours]
  /// söyler. İkisi tek alana yüklenseydi kullanıcı hangisini kastettiğini
  /// söyleyemezdi (bkz. plan §Za).
  ///
  /// Pencere yeni bir eksen açmıyor, [isFixed]'i **nicelendiriyor**:
  /// kımıldatılamaz işin zaten çivili bir saati vardır, pencere orada
  /// anlamsız. Esnek işte ise "istediğin yere taşı"yı "şu aralıkta taşı"ya
  /// çeviriyor — Günü Kurtar bu sınırı aşamaz (§Zb).
  double? windowStart;
  double? windowEnd;

  /// Aynı işin o gün tekrarlanacağı saatler; boş => tek sefer.
  ///
  /// Pencereden farkı: pencere bir **kısıt** (iş bir kez olur, yeri
  /// serbesttir), bu ise bir **çoğalma** (iş birkaç kez olur, her tekrar ayrı
  /// tamamlanır). İlaç, su içme, kontrol turu bu ikincisi (plan §Za).
  ///
  /// [startHour] kaldırılmadı, listenin ilk öğesinin **aynası** oldu:
  /// [date]'in nullable yapılmama gerekçesiyle aynı gerekçe — `startHour` kod
  /// tabanında çok yerde okunuyor (sıralama, ızgara yerleşimi, çakışma
  /// paylaşımı) ve kaldırmak her çağrı yerine bir hata fırsatı eklerdi. Liste
  /// [setTimes] üzerinden değişiyor ve aynayı o koruyor.
  List<double> timesOfDay;

  /// Çoklu saatte hangi tekrarın tamamlandığı: `2026-08-17#08.00`.
  ///
  /// [completedOn] gün hassasiyetinde kalıyor, bu onun yanına geliyor. Aynı
  /// kümede toplansalardı "sabah içtim" ile "üçünü de içtim" ayırt edilemezdi
  /// — [completedOn] ile [skippedOn] ayrımının aynı mantığı.
  ///
  /// Anahtar **saat değeri**, dizin değil: 14:00 silindiğinde 08:00'in
  /// tamamlanmışlığı yerinde kalsın diye. Dizinle anahtarlansaydı bir saati
  /// çıkarmak kalanların geçmişini kaydırırdı.
  final Set<String> completedSlots;

  /// İşin arasındaki boşluklar ("İşi böl"); boş => tek parça.
  ///
  /// [durationHours] **net çalışma süresi** olarak kalıyor: rapor, hedef ve
  /// Pomodoro aralardan habersiz doğru sayar. Takvimde kapladığı yer
  /// [spanHours], parçalar [segments].
  ///
  /// Çoklu saatte ([hasManyTimes]) ve süresiz işte aralar yok sayılır; ikisi
  /// aynı işi başka bir eksende çoğaltıyor, birleşimleri tanımsız.
  List<TaskGap> gaps;

  Color color;
  String categoryName;
  Repeat repeat;

  // --- İlişkisel / meta veri (mimari kararlar) ---
  @override
  final Set<String> tags; // TickTick etiketleri (# olmadan); analitik + filtre
  TaskStatus status; // Kanban sütunu
  int priority; // 0 = yok ... 3 = en yüksek

  /// İşin istediği efor; null => belirtilmemiş.
  ///
  /// Zorunlu değil, olmamalı da: her iş eklemeye bir karar daha eklemek hızlı
  /// eklemenin tek nefesliğini bozardı. Belirtilmeyen iş hiçbir filtrede
  /// elenmez.
  Energy? energy;

  int timeSpentMinutes; // Pomodoro'nun yazdığı harcanan süre
  @override
  final DateTime createdAt;
  @override
  DateTime updatedAt;

  /// Tek günlük işte işin günü; rutinde rutinin başladığı gün.
  DateTime date;

  /// Havuzda bekleyen iş: **takvimde hiçbir günde görünmez.**
  ///
  /// Neden `date`'i nullable yapmak yerine bir bayrak: `date` kod tabanında
  /// 30'u aşkın yerde okunuyor ve `occursOn`, `dayKey`, `compare`, aylık/yıllık
  /// ızgaralar hepsi onun dolu olmasına yaslanıyor. Nullable yapmak her çağrı
  /// yerine bir null denetimi, yani bir hata fırsatı eklerdi. Tek kapı
  /// [occursOn] olduğu için tek bir bayrak hepsini kapsıyor.
  ///
  /// [date] bilerek silinmiyor: işin hangi günden çekildiği "geri koy" için
  /// lazım — havuzdan çıkarken "eskiden Salı'daydı" diyebilmek için.
  bool inPool;

  /// "Günü kurtar"ın (Kaos düğmesi) dokunamayacağı iş: randevu, ders, uçuş.
  ///
  /// Neden `priority` değil: aciliyet ile **kımıldatılamazlık** aynı şey değil.
  /// Doktor randevusu düşük öncelikli ama sabittir; refactor yüksek öncelikli
  /// ama esnektir. İki eksen tek alana yüklenirse ikisi de anlamını yitirir.
  ///
  /// Varsayılan `false` bilinçli: kullanıcı hiçbir şey işaretlemezse düğme
  /// **çalışır**. Tersi olsaydı özellik sessizce ölü doğardı — kimse önceden
  /// bütün işlerini "esnek" diye işaretlemez.
  bool isFixed;

  /// "En geç şu gün" (son-gün planı S3). Gün hassasiyetinde, saat yok.
  ///
  /// Yalnız tek günlük işte anlamlı: "her salı tekrar eden işin son günü"
  /// tanımsız. Rutinde alan korunur ama [dueState] onu yok sayar.
  ///
  /// [date]'ten ayrı çünkü ikisi farklı sorular: [date] "ne zaman yapacağım",
  /// bu "ne zamana kadar yapmalıyım". Havuzdaki işin günü yok ama son günü
  /// olabilir — takvimde görünmesinin tek yolu da bu.
  DateTime? dueDate;

  /// Rutinlerde hangi günlerde tamamlandığı; tek günlük işte 0 veya 1 eleman.
  final Set<DateTime> completedOn;

  /// Rutinin **bilerek** atlandığı günler.
  ///
  /// [completedOn]'dan ayrı tutuluyor: "yapmadım" ile "bugün geçiyorum" aynı
  /// şey değil. Tek kümede toplansalardı atlanan gün tamamlanmış sayılır,
  /// tamamlanma istatistiği yalan söylerdi.
  ///
  /// Atlanan gün [occursOn]'dan **düşmez** — iş o günde durmaya devam eder,
  /// yalnız üstü çizili ve soluk çizilir. Düşseydi atlamak silmekten ayırt
  /// edilemez, kullanıcı fikrini değiştirdiğinde dokunacağı bir şey kalmazdı.
  /// Havuzun aksine bu bir görünürlük kuralı değil, gün üstünde bir durum —
  /// tıpkı [completedOn] gibi.
  final Set<DateTime> skippedOn;

  /// Rutinin **görünmeyecek şekilde silindiği** (takvimden gizlendiği) günler.
  ///
  /// [skippedOn]'dan farkı: atlanan gün üstü çizili görünür, silinen gün
  /// [occursOn]'dan düşer ve takvimde hiç yer kaplamaz (ör. vize haftasında
  /// ders saatlerini gizlemek için). Gelecek haftaların tekrarları bozulmaz.
  final Set<DateTime> excludedOn;

  /// Özel gün mü (G2): doğum günü, yıldönümü, kullanıcının kendi bayramı.
  ///
  /// Özel gün bir iş değil, takvimde bir işaret: [occursOn] onu hiçbir günde
  /// döndürmez, böylece yapılacaklara, havuza, "Günü kurtar"a ve raporlara
  /// girmez. Günün başlığında [occursAsSpecialOn] ile görünür. Ayrı bir
  /// kayıt türü yerine iş kaydı + bayrak: sunucuda göç gerekmiyor.
  bool special;

  /// Özel günün türü (O4); yalnız [special] iken anlamlı.
  SpecialKind specialKind;

  /// Doğum yılı (isteğe bağlı): "30 yaşında" yazabilmek için.
  int? birthYear;

  /// Özel günün hatırlatması. Varsayılan yok: bildirim istenirse açılır.
  SpecialRemind specialRemind;

  @override
  String? groupId;

  @override
  final String? ownerId;

  /// Bu iş bir hedefin adımıysa hedefin (notun) kimliği (H0).
  ///
  /// Hedefin ilerlemesi ayrıca saklanmıyor, işlerden hesaplanıyor: adımın işi
  /// takvimdeyse "programda", tamamlandıysa "bitti". Tek kaynak takvim; iki
  /// yerde tutulan durum er geç birbirini yalanlardı.
  String? goalId;

  /// Hedefin hangi adımı ([GoalStep.id]).
  String? stepId;

  /// Grup işi bir ekibe bağlıysa ekibin kimliği (B4, göç 09).
  ///
  /// Payload'da duruyor, sütunda değil: sunucudaki `nodes_access` politikası
  /// onu payload'dan okuyup işi yalnız ekibe, yazana ve grubun sahibine
  /// gösteriyor. Kişisel işte anlamsız; grubundan çıkan işte temizlenir.
  String? teamId;

  Task({
    String? id,
    required this.title,
    this.note = '',
    this.place = '',
    this.sketch,
    this.startHour,
    this.durationHours = 1.0,
    this.windowStart,
    this.windowEnd,
    List<double>? timesOfDay,
    Set<String>? completedSlots,
    List<TaskGap>? gaps,
    required this.color,
    this.categoryName = '',
    this.repeat = const Repeat.once(),
    required DateTime date,
    this.inPool = false,
    this.isFixed = false,
    DateTime? dueDate,
    Set<DateTime>? completedOn,
    Set<DateTime>? skippedOn,
    Set<DateTime>? excludedOn,
    Set<String>? tags,
    this.status = TaskStatus.todo,
    this.priority = 0,
    this.energy,
    this.timeSpentMinutes = 0,
    DateTime? createdAt,
    DateTime? updatedAt,
    this.groupId,
    this.ownerId,
    this.special = false,
    this.specialKind = SpecialKind.birthday,
    this.birthYear,
    this.specialRemind = SpecialRemind.none,
    this.goalId,
    this.stepId,
    this.teamId,
  }) : id = id ?? newNodeId(),
       date = dayKey(date),
       dueDate = dueDate == null ? null : dayKey(dueDate),
       timesOfDay = _normalizeTimes(timesOfDay),
       completedSlots = completedSlots ?? <String>{},
       gaps = gaps ?? <TaskGap>[],
       completedOn = completedOn ?? <DateTime>{},
       skippedOn = skippedOn ?? <DateTime>{},
       excludedOn = excludedOn ?? <DateTime>{},
       tags = tags ?? <String>{},
       createdAt = createdAt ?? DateTime.now(),
       updatedAt = updatedAt ?? DateTime.now();

  @override
  NodeKind get kind => NodeKind.task;

  /// [Node.body] — görevin yazılı açıklaması Markdown gövde olarak kullanılır;
  /// [[bağlantı]] ve etiketler buradan çözümlenir.
  @override
  String get body => note;

  static DateTime dayKey(DateTime d) => DateTime(d.year, d.month, d.day);

  bool get isRoutine => repeat.isRoutine;

  /// Saati belirlenmiş mi (saat dilimi olarak çizilebilir mi)?
  bool get scheduled => startHour != null;

  /// Süresi var mı? Saat ile süre birbirinden bağımsız (Z1): "15:00'te
  /// annemi ara" saatli ama süresiz, "bugün bir yerde 2 saat" süreli ama
  /// saatsiz. Süresiz iş depoda `durationHours = 0`.
  bool get hasDuration => durationHours > 0;

  /// Saatli ama süresiz: takvimde bir blok değil, bir **an**.
  bool get isPointInTime => scheduled && !hasDuration;

  /// Duvar saatinde bitiş: aralar dahil ([spanHours]).
  double? get endHour =>
      startHour == null ? null : (startHour! + spanHours).clamp(0.0, 24.0);

  /// Geçerli aralar; çoklu saatte ve süresiz işte hiç yok.
  List<TaskGap> get liveGaps => (hasManyTimes || !hasDuration)
      ? const []
      : normalizeGaps(gaps, durationHours);

  bool get hasGaps => liveGaps.isNotEmpty;

  /// Aralar dahil takvimde kapladığı süre.
  double get spanHours =>
      durationHours + liveGaps.fold(0.0, (sum, g) => sum + g.length);

  /// [start]'tan (yoksa [startHour]'dan) başlayan parçalar. Arasız işte tek
  /// parça; saatsiz işte boş.
  List<(double, double)> segmentsAt([double? start]) {
    final s = start ?? startHour;
    if (s == null) return const [];
    return segmentsOf(s, durationHours, liveGaps);
  }

  List<(double, double)> get segments => segmentsAt();

  /// Süre çekilirken son parçanın kısalabileceği en alt sınır.
  double get minDurationWithGaps {
    final live = liveGaps;
    return live.isEmpty ? 0 : live.last.after + kMinPartHours;
  }

  /// [wallHour]'da [length] saatlik ara açar. Olmuyorsa `false` döner, iş
  /// değişmez.
  ///
  /// [keepEnd] "Bitiş kalsın": ara bloğun içinden oyulur, çalışma süresi
  /// kısalır (09–15 ders + 12–13 öğle). Değilse "Bitiş kaysın": çalışma
  /// süresi korunur, iş ara kadar uzar.
  bool splitAt(double wallHour, double length, {required bool keepEnd}) {
    final s = startHour;
    if (s == null || hasManyTimes || !hasDuration) return false;
    if (length < kMinPartHours - 1e-9) return false;
    const eps = 1e-9;
    final live = liveGaps;
    final segs = segmentsOf(s, durationHours, live);
    var worked = 0.0;
    for (var i = 0; i < segs.length; i++) {
      final (a, b) = segs[i];
      if (wallHour - a >= kMinPartHours - eps &&
          b - wallHour >= kMinPartHours - eps) {
        final tail = keepEnd ? b - (wallHour + length) : b - wallHour;
        if (tail < kMinPartHours - eps) return false;
        final at = worked + (wallHour - a);
        final next = <TaskGap>[
          ...live.take(i),
          TaskGap(after: at, length: length, carved: keepEnd),
          for (final g in live.skip(i))
            keepEnd ? g.copyWith(after: g.after - length) : g,
        ];
        if (keepEnd) durationHours -= length;
        gaps = next;
        return true;
      }
      worked += b - a;
    }
    return false;
  }

  /// [index]'teki arayı kaldırır; iş o noktada yeniden birleşir. Oyulmuş
  /// arada süre geri verilir — bölmenin tam tersi.
  bool mergeGap(int index) {
    final live = liveGaps;
    if (index < 0 || index >= live.length) return false;
    final g = live[index];
    gaps = [
      ...live.take(index),
      for (final o in live.skip(index + 1))
        g.carved ? o.copyWith(after: o.after + g.length) : o,
    ];
    if (g.carved) durationHours += g.length;
    return true;
  }

  /// [index]'teki aranın uzunluğunu [length] yapar. Oyulmuş arada fark
  /// sonraki parçadan alınır/ona verilir (bitiş yerinde kalır); değilse iş
  /// kayar.
  bool resizeGap(int index, double length) {
    final live = liveGaps;
    if (index < 0 || index >= live.length) return false;
    if (length < kMinPartHours - 1e-9) return false;
    final g = live[index];
    final delta = length - g.length;
    if (g.carved) {
      final nextAfter = index + 1 < live.length
          ? live[index + 1].after
          : durationHours;
      if (nextAfter - g.after - delta < kMinPartHours - 1e-9) return false;
    }
    gaps = [
      ...live.take(index),
      g.copyWith(length: length),
      for (final o in live.skip(index + 1))
        g.carved ? o.copyWith(after: o.after - delta) : o,
    ];
    if (g.carved) durationHours -= delta;
    return true;
  }

  /// Bu iş o gün birden çok kez mi tekrarlanıyor?
  bool get hasManyTimes => timesOfDay.length > 1;

  /// O günün tekrar saatleri. Çoklu saat yoksa tek öğe: [startHour].
  ///
  /// Çağıran taraf "bir mi çok mu" diye ayrım yapmak zorunda kalmasın diye
  /// tek kapı: saatsiz işte boş liste döner.
  List<double> get occurrenceHours {
    if (timesOfDay.isNotEmpty) return timesOfDay;
    final s = startHour;
    return s == null ? const [] : [s];
  }

  /// Saat listesini yazar ve [startHour] aynasını korur.
  ///
  /// Sıralanıp yinelenenler atılıyor: ızgara sıralı bekliyor ve aynı saati
  /// iki kez eklemek görünmeyen bir çift blok üretirdi.
  void setTimes(List<double> hours) {
    timesOfDay = _normalizeTimes(hours);
    if (timesOfDay.isNotEmpty) startHour = timesOfDay.first;
  }

  /// [day] gününün [hour] tekrarının kimliği.
  static String slotKey(DateTime day, double hour) =>
      '${dateToKey(dayKey(day))}#${hour.toStringAsFixed(2)}';

  bool isSlotDone(DateTime day, double hour) =>
      completedSlots.contains(slotKey(day, hour));

  void setSlotDone(DateTime day, double hour, bool done) {
    final k = slotKey(day, hour);
    done ? completedSlots.add(k) : completedSlots.remove(k);

    // Gün, ancak o günün **bütün** tekrarları bittiğinde tamamlanmış sayılır.
    // Biri işaretliyken günü tamamlanmış saymak, üç kez içilecek ilacın ilk
    // dozunda "bitti" demek olurdu.
    final hours = occurrenceHours;
    setDone(day, hours.isNotEmpty && hours.every((h) => isSlotDone(day, h)));
  }

  bool isDoneOn(DateTime day) => completedOn.contains(dayKey(day));

  /// Son günün [today]'e göre durumu (S3). Ekranların renk kararı buradan.
  ///
  /// Biten iş için son gün artık bir uyarı değil: [DueState.none]. Havuzdaki
  /// iş "bitmiş" olamıyor (S2 onu takvime indiriyor), yani havuzda son gün
  /// hep canlı.
  DueState dueState(DateTime today) {
    final due = dueDate;
    if (due == null || isRoutine || isDoneOn(date)) return DueState.none;
    final days = due.difference(dayKey(today)).inDays;
    if (days < 0) return DueState.overdue;
    if (days <= 1) return DueState.soon;
    return DueState.later;
  }

  /// Bu iş, elde [limit] kadar enerji varken fazla mı geliyor?
  ///
  /// Eforu belirtilmemiş iş **asla** elenmez: filtre bir öneri, sansür değil.
  /// Aksi hâlde alanı hiç doldurmayan biri bir gün filtreyi açar ve takvimini
  /// tamamen solmuş bulurdu.
  bool exceedsEnergy(Energy? limit) =>
      limit != null && energy != null && energy!.index < limit.index;

  void setDone(DateTime day, bool done) {
    final k = dayKey(day);
    done ? completedOn.add(k) : completedOn.remove(k);
  }

  /// Bu gün bilerek atlandı mı? (Yalnız rutinlerde anlamlı.)
  bool isSkippedOn(DateTime day) => skippedOn.contains(dayKey(day));

  void setSkipped(DateTime day, bool skipped) {
    final k = dayKey(day);
    skipped ? skippedOn.add(k) : skippedOn.remove(k);
  }

  /// Rutin bu günde görünmeyecek şekilde silindi mi?
  bool isExcludedOn(DateTime day) => excludedOn.contains(dayKey(day));

  void setExcluded(DateTime day, bool excluded) {
    final k = dayKey(day);
    excluded ? excludedOn.add(k) : excludedOn.remove(k);
  }

  /// Tekrar kuralına göre verilen güne düşüyor mu?
  bool matchesDay(DateTime day) => _matchesDay(day);

  /// "Günü kurtar" bu işe [day] gününde dokunabilir mi?
  ///
  /// Üç kapı, üçü de plan §6'nın sözleşmesinden: sabit iş yerinde kalır,
  /// tamamlanmış iş dokunulmaz, zaten atlanmış rutin ikinci kez atlanmaz.
  /// Havuzdakiler zaten hiçbir günde görünmediği için ayrı bir denetim
  /// gerektirmiyor.
  bool isRescuableOn(DateTime day) =>
      !isFixed && !isDoneOn(day) && !isSkippedOn(day);

  /// Bu iş verilen günde görünür mü?
  bool occursOn(DateTime day) {
    // Havuzun tek kapısı. Takvimin her okuması buradan geçtiği için havuza
    // atılan iş tek satırla bütün görünümlerden çekiliyor.
    if (inPool) return false;
    // Özel gün de aynı kapıdan çıkıyor; o başlıkta görünür (G2).
    if (special) return false;
    // Görünmeyecek şekilde silinen günler (vize haftası gibi).
    if (isExcludedOn(day)) return false;
    return _matchesDay(day);
  }

  /// Özel gün verilen günde mi? Günün başlığındaki şerit için.
  bool occursAsSpecialOn(DateTime day) => special && _matchesDay(day);

  /// "Doğum günü" başlığının yanına yazılacak yaş: doğum yılı yoksa null.
  int? ageOn(DateTime day) {
    final y = birthYear;
    if (y == null || day.year < y) return null;
    return day.year - y;
  }

  bool _matchesDay(DateTime day) {
    final d = dayKey(day);
    if (repeat.type == RepeatType.once) return d == date;
    if (d.isBefore(date)) return false;
    final until = repeat.until;
    if (until != null && d.isAfter(dayKey(until))) return false;
    switch (repeat.type) {
      case RepeatType.once:
        return false;
      case RepeatType.daily:
        return true;
      case RepeatType.weekly:
        if (repeat.weekdays.isEmpty) return d.weekday == date.weekday;
        return repeat.weekdays.contains(d.weekday);
      case RepeatType.monthly:
        // Ayın son gününü aşan tekrarlar (ör. 31) o ayın son gününe düşer.
        final lastDay = DateUtils.getDaysInMonth(d.year, d.month);
        return d.day == (date.day > lastDay ? lastDay : date.day);
      case RepeatType.yearly:
        // 29 Şubat artık olmayan yıllarda 28 Şubat'a düşer.
        if (d.month != date.month) return false;
        final lastDay = DateUtils.getDaysInMonth(d.year, d.month);
        return d.day == (date.day > lastDay ? lastDay : date.day);
    }
  }

  static String formatTime(double time) {
    int hour = time.floor();
    int minute = ((time - hour) * 60).round();
    if (minute == 60) {
      hour += 1;
      minute = 0;
    }
    return '${(hour % 24).toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
  }

  /// "1 sa 30 dk" gibi süre metni; sıfır "Süresiz".
  static String formatDuration(double hours) {
    final total = (hours * 60).round();
    if (total <= 0) return 'Süresiz';
    final h = total ~/ 60;
    final m = total % 60;
    if (h == 0) return '$m dk';
    if (m == 0) return '$h sa';
    return '$h sa $m dk';
  }

  String get startString => startHour == null ? '' : formatTime(startHour!);
  String get endString => endHour == null ? '' : formatTime(endHour!);
  String get durationString => formatDuration(durationHours);

  /// Bölünmüş işin parçaları: "09:00–12:00 · 13:00–15:00".
  String get segmentsString => [
    for (final (a, b) in segments) '${formatTime(a)}–${formatTime(b)}',
  ].join(' · ');
  String get timeString => !scheduled
      ? 'Saatsiz'
      // Süresiz işte "14:00 – 14:00" yazmak bir aralık varmış gibi okunurdu.
      : hasDuration
      ? '$startString – $endString'
      : startString;

  /// Sıralama anahtarı: saatliler önce (başlangıca göre), saatsizler sonda.
  static int compare(Task a, Task b) {
    if (a.scheduled && b.scheduled) return a.startHour!.compareTo(b.startHour!);
    if (a.scheduled) return -1;
    if (b.scheduled) return 1;
    return a.title.compareTo(b.title);
  }

  Task copy() => Task(
    id: id,
    title: title,
    note: note,
    place: place,
    sketch: sketch,
    startHour: startHour,
    durationHours: durationHours,
    windowStart: windowStart,
    windowEnd: windowEnd,
    timesOfDay: [...timesOfDay],
    completedSlots: {...completedSlots},
    gaps: [...gaps],
    color: color,
    categoryName: categoryName,
    repeat: repeat,
    date: date,
    inPool: inPool,
    isFixed: isFixed,
    dueDate: dueDate,
    completedOn: {...completedOn},
    skippedOn: {...skippedOn},
    excludedOn: {...excludedOn},
    tags: {...tags},
    status: status,
    priority: priority,
    energy: energy,
    timeSpentMinutes: timeSpentMinutes,
    createdAt: createdAt,
    updatedAt: updatedAt,
    // Aynı işin aynısı: grubu da kökeni de aynı kalmalı. Düşseydi geri alma
    // (undo) sessizce grup işini kişiselleştirirdi.
    groupId: groupId,
    ownerId: ownerId,
    special: special,
    specialKind: specialKind,
    birthYear: birthYear,
    specialRemind: specialRemind,
    goalId: goalId,
    stepId: stepId,
    teamId: teamId,
  );

  /// Kullanıcının "Kopyala" dediğinde ürettiği yeni iş.
  ///
  /// [copy]'den farkı bilinçli: yeni bir kimlik alır (aksi hâlde iki blok aynı
  /// görevi gösterirdi) ve tamamlanma geçmişini devralmaz — kopya henüz
  /// yapılmadı, kaynağın geçmişi ona ait değil.
  ///
  /// Havuz bayrağı da devralınmaz: bir güne kopyalamak o işi takvime koymak
  /// demek. Havuzdaki bir işin kopyası yine havuzda doğsaydı, kullanıcı
  /// kopyaladığı şeyi hiçbir yerde göremezdi.
  ///
  /// [isFixed] ise **devralınır**: kımıldatılamazlık işin kendi doğası
  /// (randevu, ders, uçuş), kopyada kaybolursa kopya sessizce esnek doğar ve
  /// ilk "Günü kurtar"da süpürülür. [skippedOn] devralınmaz — geçmiş,
  /// [completedOn] gibi, kaynağa ait.
  Task duplicateTo(DateTime day) => Task(
    title: title,
    note: note,
    place: place,
    sketch: sketch,
    startHour: startHour,
    durationHours: durationHours,
    // Pencere de [isFixed] gibi işin kendi doğası: kopyada kaybolursa kopya
    // sessizce sınırsız doğar ve ilk Günü Kurtar'da pencerenin dışına düşer.
    windowStart: windowStart,
    windowEnd: windowEnd,
    // Saatler devralınır; hangi tekrarın yapıldığı **devralınmaz** —
    // [completedOn] gibi o da kaynağa ait.
    timesOfDay: [...timesOfDay],
    // Aralar da saatler gibi işin şekli: kopya aynı öğle arasıyla doğar.
    gaps: [...gaps],
    color: color,
    categoryName: categoryName,
    repeat: repeat,
    date: day,
    isFixed: isFixed,
    tags: {...tags},
    status: status,
    priority: priority,
    energy: energy,
    // Grup devralınır: bir grup işini kopyalamak o grupta çalışmaktır.
    // Köken **devralınmaz** — kopyayı kopyalayan yazdı, sunucu `owner_id`'yi
    // zaten çağırana yazacak.
    groupId: groupId,
    // Ekip de grup gibi devralınır: ekibin işini kopyalamak ekipte çalışmak.
    teamId: teamId,
  );

  @override
  Map<String, dynamic> toJson() => {
    'kind': 'task',
    'id': id,
    'title': title,
    'body': note, // Markdown açıklama
    'place': place,
    'sketch': sketch?.toJson(),
    'startHour': startHour,
    'durationHours': durationHours,
    'windowStart': windowStart,
    'windowEnd': windowEnd,
    'timesOfDay': timesOfDay,
    'completedSlots': completedSlots.toList(),
    // Yalnız bölünmüş işte yazılır: işlerin JSON'u büyümesin. Payload'da
    // duruyor, sunucu göçü gerekmiyor; eski sürüm anahtarı tanımaz ve işi tek
    // parça görür.
    if (gaps.isNotEmpty) 'gaps': [for (final g in gaps) g.toJson()],
    'colorHex': colorToHex(color),
    'categoryName': categoryName,
    'repeat': repeat.toJson(),
    'date': dateToKey(date),
    'inPool': inPool,
    'isFixed': isFixed,
    // Yoksa null; eski kayıtlarda anahtar hiç yok, ikisi aynı kapıya çıkıyor.
    'dueDate': dueDate == null ? null : dateToKey(dueDate!),
    'completedOn': completedOn.map(dateToKey).toList(),
    'skippedOn': skippedOn.map(dateToKey).toList(),
    if (excludedOn.isNotEmpty)
      'excludedOn': excludedOn.map(dateToKey).toList(),
    'tags': tags.toList(),
    'status': status.name,
    'priority': priority,
    // Belirtilmemiş efor anahtarı yazılır ama null kalır; eski kayıtlarda
    // anahtar hiç yok, ikisi de aynı kapıya çıkıyor.
    'energy': energy?.name,
    'timeSpentMinutes': timeSpentMinutes,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    ...groupFields(groupId, ownerId),
    // Yalnız özel günde yazılır: işlerin JSON'u büyümesin.
    if (special) 'special': true,
    if (special && specialKind != SpecialKind.birthday)
      'specialKind': specialKind.name,
    if (birthYear != null) 'birthYear': birthYear,
    if (specialRemind != SpecialRemind.none) 'remind': specialRemind.name,
    // Yalnız hedef adımında (H0); kopya adımı devralmaz (bkz. [duplicateTo]).
    if (goalId != null) 'goalId': goalId,
    if (stepId != null) 'stepId': stepId,
    if (teamId != null) 'teamId': teamId,
  };

  factory Task.fromJson(Map<String, dynamic> j) => Task(
    id: j['id'] as String?,
    title: (j['title'] as String?) ?? '',
    // Geriye dönük: eski kayıtlarda 'note', yenilerde 'body'.
    note: (j['body'] ?? j['note'] ?? '') as String,
    place: (j['place'] as String?) ?? '',
    sketch: j['sketch'] == null
        ? null
        : Sketch.fromJson((j['sketch'] as Map).cast<String, dynamic>()),
    startHour: (j['startHour'] as num?)?.toDouble(),
    durationHours: (j['durationHours'] as num?)?.toDouble() ?? 1.0,
    // Yarım ya da ters pencere okunmuyor: anahtar yoksa (eski kayıt) ya da
    // çift tutarsızsa pencere hiç yok sayılıyor. Yarısını kabul etmek,
    // ekranda ucu açık bir aralık göstermek olurdu.
    windowStart: _readWindow(j)?.$1,
    windowEnd: _readWindow(j)?.$2,
    timesOfDay: (j['timesOfDay'] as List?)
        ?.map((e) => (e as num).toDouble())
        .toList(),
    completedSlots: (j['completedSlots'] as List?)
        ?.map((e) => e as String)
        .toSet(),
    gaps: (j['gaps'] as List?)
        ?.map(TaskGap.fromJson)
        .whereType<TaskGap>()
        .toList(),
    color: colorFromHex(j['colorHex'] as String?),
    categoryName: (j['categoryName'] as String?) ?? '',
    repeat: j['repeat'] == null
        ? const Repeat.once()
        : Repeat.fromJson((j['repeat'] as Map).cast<String, dynamic>()),
    date: dateFromKeyOrNull(j['date'] as String?) ?? DateTime.now(),
    // Anahtar yoksa havuz öncesi bir kayıt: takvimde durmaya devam eder.
    inPool: (j['inPool'] as bool?) ?? false,
    // Anahtar yoksa iş esnek sayılır. Eski kayıtları sabit kabul etmek
    // güvenli görünürdü ama düğmeyi ilk kullanışta hiçbir şey yapmayan bir
    // şeye çevirirdi — özellik ölü doğardı (bkz. K3).
    isFixed: (j['isFixed'] as bool?) ?? false,
    dueDate: dateFromKeyOrNull(j['dueDate'] as String?),
    completedOn: _readDays(j['completedOn']),
    skippedOn: _readDays(j['skippedOn']),
    excludedOn: _readDays(j['excludedOn']),
    tags: readTags(j['tags']),
    status: TaskStatus.values.firstWhere(
      (s) => s.name == j['status'],
      orElse: () => TaskStatus.todo,
    ),
    priority: (j['priority'] as num?)?.toInt() ?? 0,
    energy: Energy.byName(j['energy'] as String?),
    timeSpentMinutes: (j['timeSpentMinutes'] as num?)?.toInt() ?? 0,
    createdAt: readDate(j['createdAt']),
    updatedAt: readDate(j['updatedAt']),
    groupId: j['groupId'] as String?,
    ownerId: j['ownerId'] as String?,
    special: j['special'] == true,
    specialKind: SpecialKind.byName(j['specialKind'] as String?),
    birthYear: (j['birthYear'] as num?)?.toInt(),
    specialRemind: SpecialRemind.byName(j['remind'] as String?),
    goalId: j['goalId'] as String?,
    stepId: j['stepId'] as String?,
    teamId: j['teamId'] as String?,
  );
}

/// Son günün bugüne göre durumu ([Task.dueState]).
enum DueState {
  /// Son gün yok, iş rutin ya da bitti — işaret çizilmez.
  none,

  /// Son gün var, ama daha var.
  later,

  /// Bugün ya da yarın.
  soon,

  /// Geçti ve iş hâlâ açık.
  overdue,
}

/// `completedOn` / `skippedOn` gibi gün kümelerini kayıttan okur.
///
/// Okunamayan gün sessizce düşer: tek bozuk tarih yüzünden bütün kaydı
/// açılmaz kılmak, o güne ait tik'i kaybetmekten pahalı.
/// Saat listesini ızgaranın beklediği hâle getirir: sıralı, yinelemesiz ve
/// 0–24 aralığında. Tek öğe kalırsa liste **boşaltılıyor** — "tek sefer"in
/// gösterimi boş liste, çünkü tek saat zaten [Task.startHour]'da duruyor ve
/// iki yerde iki ayrı doğru olması er geç ayrışırdı.
List<double> _normalizeTimes(List<double>? raw) {
  if (raw == null || raw.isEmpty) return <double>[];
  final set = <double>{};
  for (final h in raw) {
    if (h >= 0 && h < 24) set.add(h);
  }
  if (set.length < 2) return <double>[];
  return set.toList()..sort();
}

/// Kayıttan pencere çifti; geçersizse **hiç yok**.
///
/// Yarım (yalnız bir uç) ya da ters (`start >= end`) bir çift okunmuyor.
/// Yarısını kabul etmek ekranda ucu açık bir aralık göstermek, tersini kabul
/// etmek ise Günü Kurtar'a hiçbir saatin sığmadığı bir kısıt vermek olurdu —
/// iş sessizce her seferinde havuza inerdi.
(double, double)? _readWindow(Map<String, dynamic> j) {
  final start = (j['windowStart'] as num?)?.toDouble();
  final end = (j['windowEnd'] as num?)?.toDouble();
  if (start == null || end == null || start >= end) return null;
  return (start, end);
}

Set<DateTime> _readDays(Object? raw) =>
    (raw as List?)
        ?.map((e) => dateFromKeyOrNull(e as String?))
        .whereType<DateTime>()
        .map(Task.dayKey)
        .toSet() ??
    <DateTime>{};

/// Görev eklerken/düzenlerken seçilebilecek renk paleti.
///
/// Neon (N5a). Önceki sekizli Material'ın pastelleriydi ve koyu temanın
/// camgöbeği/magenta jetonlarının yanında sönük duruyordu.
///
/// Seçim ölçütü üç madde, üçü de `category_colors_test.dart`'ta ölçülüyor:
/// şerit koyu zeminden 3:1 ile ayrışsın, [inkOn] ile üstüne konan mürekkep
/// AA'yı geçsin, `readableOn` yazıyı gövde mürekkebine çekerken koyu temada
/// **hiç** adım atmasın — attığı her adım kategori renginin yazıda biraz daha
/// az tanınması demek.
///
/// Tema jetonlarının birebir aynısı seçilmedi (`accent` `#22D3EE`, `warning`
/// `#FDE047`, `danger` `#FF4D6D`, `nowLine` `#FF2BD6`): kırmızı bir kategori
/// ile tehlike rengi ya da bir iş bloğu ile "şu an" çizgisi aynı sinyali
/// taşımasın. Komşu tonlar alındı, aynıları değil.
///
/// Bu liste değişirse `kLegacyTaskColors` (node.dart) da değişmeli — eskiden
/// yazılmış renkleri buraya taşıyan eşleme orada.
const List<Color> kTaskColors = [
  Color(0xFFFF3D8B), // pembe
  Color(0xFF38BDF8), // mavi
  Color(0xFF34E39B), // yeşil
  Color(0xFFFF9E3D), // turuncu
  Color(0xFFA78BFA), // mor
  Color(0xFF00E5C7), // turkuaz
  Color(0xFFF2E14C), // sarı
  Color(0xFFFF5C5C), // kırmızı
  // R1 (13 Ekim 2026): ikinci sekizli. İlk sekizin sırası ve değeri
  // değişmiyor — eski kayıtlar ve `kLegacyTaskColors` ona bağlı.
  Color(0xFFB8F23D), // limon
  Color(0xFF818CF8), // çivit
  Color(0xFFE879F9), // fuşya
  Color(0xFFFFB38A), // şeftali
  Color(0xFFF9A8D4), // gül
  Color(0xFF9AD8FF), // buz
  Color(0xFFC9C26B), // zeytin
  Color(0xFFA8B0BD), // gri
];

/// Bir iş kategorisi: ad + renk. Hazır olanlar + kullanıcının eklediği özel olanlar.
class TaskCategory {
  /// **Depolanan** ad. Kaydın kimliği; değişmez (bkz. [categoryLabel]).
  final String name;
  final Color color;

  /// Kullanıcının bu kategori için belirlediği özel ad (varsa).
  final String? customLabel;

  const TaskCategory(this.name, this.color, {this.customLabel});

  /// Ekranda görünecek hâli. Kullanıcı özel bir ad verdiyse o görünür, yoksa
  /// varsayılan ad gösterilir.
  String get label => customLabel ?? defaultCategoryLabel(name);

  /// Hazır kategorilerden biri mi? Hazırlar silinemez, yalnız adları ve
  /// renkleri değişir.
  bool get isPreset => kPresetCategories.any((p) => p.name == name);

  /// [clearLabel] özel adı kaldırır: `customLabel: null` "dokunma" demek
  /// olduğu için varsayılan ada dönüş ayrıca söylenmeli.
  TaskCategory copyWith({
    String? name,
    Color? color,
    String? customLabel,
    bool clearLabel = false,
  }) {
    return TaskCategory(
      name ?? this.name,
      color ?? this.color,
      customLabel: clearLabel ? null : (customLabel ?? this.customLabel),
    );
  }
}

/// Hazır kategorilerin görünen adları: depolanan ad → ekrandaki ad.
///
/// Depolanan ad bilerek değişmiyor. O metin hem yerel anlık görüntüde hem
/// sunucuda duruyor ve senkronda kaydın kimliği; yeniden adlandırmak üç yeri
/// birden kırardı: eski anlık görüntüler, kuyrukta bekleyen değişiklikler ve
/// **eski sürümdeki ikinci cihaz** — o cihaz eski adı geri yazar, kategori
/// ikiye bölünürdü. Bu yüzden Başlık Düzeni yalnız görünen tarafta yaşıyor
/// (bkz. `docs/zaman-araliklari-ve-adlandirma-plani.md` §Zd).
///
/// Adlar **elle** yazıldı; `toUpperCase()` kullanılmıyor. Dart varsayılan
/// yerelde `'iş'.toUpperCase()` için `IŞ` üretir, `İŞ` değil — büyük harfe
/// çevirmeyi koda bırakmak ekranda "Kalıcı Iş" yazdırırdı.
///
/// K1 (10 Eylül): her biri **tek kısa kelime**. "Hobi / keyfi" gibi eğik
/// çizgili adlar iki ekseni (tür ve sıklık) karıştırıyordu; sıklık zaten işin
/// kendi ayarı (Tek Günlük / Rutin). "Rutin" bilerek kullanılmadı — işin
/// türüyle çakışırdı. Kullanıcı her birini Kategoriler sayfasından yeniden
/// adlandırabiliyor.
const Map<String, String> kCategoryLabels = {};

/// Depolanan kategori adının ekranda görüneceği hâli.
///
/// Tanınmayan ad **olduğu gibi** dönüyor: kullanıcının kendi yazdığı özel
/// kategorinin yazımına karışmak, onu kendi verisinde tanınmaz hâle getirirdi.
///
/// Kullanıcı kategoriye özel bir ad verdiyse o görünür: işler kategori
/// **adını** taşıyor, yeniden adlandırma işlere buradan yansıyor.
String categoryLabel(String storedName) {
  for (final c in AppData.categories) {
    if (c.name == storedName && c.customLabel != null) return c.customLabel!;
  }
  return defaultCategoryLabel(storedName);
}

/// Kullanıcının verdiği addan bağımsız varsayılan görünen ad.
String defaultCategoryLabel(String storedName) =>
    kCategoryLabels[storedName] ?? storedName;

/// Hazır kategoriler, varsayılan renkleriyle. Liste her zaman bunlarla başlar.
const List<TaskCategory> kPresetCategories = [
  TaskCategory('Kalıcı iş', Color(0xFFFF5C5C)),
  TaskCategory('Günlük rutin', Color(0xFF38BDF8)),
  TaskCategory('Haftalık / ara sıra', Color(0xFFFF3D8B)),
  TaskCategory('Önemli / acil', Color(0xFFFF9E3D)),
  TaskCategory('Hobi / keyfi', Color(0xFF34E39B)),
  TaskCategory('Sosyal', Color(0xFFA78BFA)),
  TaskCategory('Diğer', Color(0xFFF2E14C)),
];

/// Kayıttan ya da sunucudan gelen listeyi hazırlarla birleştirir.
///
/// Gelen liste **yerine konmuyor**: sunucuda yalnız kullanıcının eklediği
/// özel kategori duruyor olabilir (hazırlar hiç yazılmamış). Olduğu gibi
/// alınsaydı hazırlar kaybolurdu — "özel ekleyince eskiler gitti" hatası.
/// Önce yedi hazır gelir (gelende ad/renk değişikliği varsa o uygulanır),
/// ardından gelen sırayla özeller.
List<TaskCategory> mergeWithPresets(List<TaskCategory> incoming) {
  final byName = {for (final c in incoming) c.name: c};
  return [
    for (final p in kPresetCategories) byName[p.name] ?? p,
    for (final c in incoming)
      if (!c.isPreset) c,
  ];
}

/// Uygulama genel ayarları + kategori listesi (sadece bellekte tutulur).
class AppData {
  /// Hazır + özel kategoriler. Renk = işin TÜRÜ/anlamı.
  static List<TaskCategory> categories = List.of(kPresetCategories);
}

class TaskRepository {
  /// Tüm işler (tek günlük + rutin). Sadece bellekte tutulur.
  static final List<Task> all = [];

  /// Verilen günde görünen işler, saate göre sıralı.
  static List<Task> forDate(DateTime date) {
    final list = all.where((t) => t.occursOn(date)).toList();
    list.sort(Task.compare);
    return list;
  }

  static bool hasTasksOn(DateTime date) => all.any((t) => t.occursOn(date));

  static void add(Task task) => all.add(task);

  /// Aynı id'li işi yenisiyle değiştirir; yoksa ekler.
  static void update(Task task) {
    final i = all.indexWhere((t) => t.id == task.id);
    i == -1 ? all.add(task) : all[i] = task;
  }

  static void remove(Task task) => all.removeWhere((t) => t.id == task.id);

  /// Rutinin sadece [day] günündeki tekrarını kaldırır: rutini o günden
  /// önce bitirir. (Tek günlük işte işin kendisini siler.)
  static void endRoutineBefore(Task task, DateTime day) {
    final d = Task.dayKey(day);
    if (!task.isRoutine || !d.isAfter(task.date)) {
      remove(task);
      return;
    }
    task.repeat = task.repeat.copyWith(
      until: d.subtract(const Duration(days: 1)),
    );
  }
}
