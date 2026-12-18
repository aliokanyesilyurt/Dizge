import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/app_config.dart';
import '../core/day_rescue.dart';
import '../core/group_context.dart';
import '../core/pool_labels.dart';
import '../core/telemetry.dart';
import '../core/time_grid.dart';
import '../models/agenda_page.dart';
import '../models/habit.dart';
import '../models/node.dart';
import '../models/task.dart';
import '../services/link_index.dart';
import 'local_store.dart';
import 'sync/mutation.dart';
import 'sync/outbox.dart';

/// Uygulamanın merkezi, reaktif deposu (mimari karar: state management).
///
/// GEÇİŞ NOTU: Görevler için tek gerçek kaynak hâlâ [TaskRepository]'dir; bu
/// store onun üstüne reaktif bir katman koyar (değişince `notifyListeners`).
/// Böylece eski ekranlar (statik repo + setState) hiç bozulmadan çalışmaya
/// devam eder, yeni ekranlar ise `ref.watch(appStoreProvider)` ile otomatik
/// güncellenir. Yeni yazılan/taşınan kod mutasyonları BU store üzerinden
/// yapmalı ki dinleyiciler haberdar olsun.
///
/// ÜRETİM EKLERİ (bu sürümde):
///   * **Kalıcılık** — [attachPersistence] ile şifreli [LocalStore]'a bağlanır;
///     her mutasyon debounce'lu olarak diske yazılır.
///   * **Offline-first** — aynı mutasyon [Outbox]'a da düşer; bağlantı gelince
///     senkron motoru sunucuya boşaltır. Yerel her zaman önce yazılır, UI
///     ağı beklemez.
///   * **Telemetri** — mutasyonların *şekli* (sayı/enum) ölçülür, içeriği asla.
class AppStore extends ChangeNotifier {
  AppStore({Telemetry telemetry = const NoopTelemetry()})
    : _telemetry = telemetry;

  final Telemetry _telemetry;

  final List<Note> _notes = [];
  final List<Habit> _habits = [];

  /// Ajanda yaprakları, gün anahtarına göre (A3).
  ///
  /// Liste değil harita: bir güne bir sayfa düşüyor ve erişim hep "bugünün
  /// sayfası" biçiminde oluyor. Listede tutmak her açılışta doğrusal arama
  /// demekti.
  final Map<String, AgendaPage> _agendaPages = {};

  // --- Kalıcılık bağlantısı --------------------------------------------------

  LocalStore? _store;
  Outbox? _outbox;
  Timer? _persistDebounce;

  /// Hidrasyon (diskten yükleme) sırasında true; bu esnada tetiklenen
  /// mutasyonlar tekrar diske yazılmaz ve outbox'a düşmez.
  bool _hydrating = false;

  /// Diske yazılmayı bekleyen değişiklik var mı? Uygulama arka plana giderken
  /// [flush] ile zorlanır.
  bool _dirty = false;

  bool get hasPendingWrites => _dirty;

  /// Yeni kayıtların doğduğu bağlam (Y4c): grup bağlamındayken açılan hızlı
  /// ekleme, doğan işi o grubun kimliğiyle yazar.
  ///
  /// Damga tek bir yerde, `add*` metotlarında vuruluyor — çağrı yerlerinde
  /// değil. Altı ayrı ekran kendi damgasını vursaydı yedincisi unutulur ve o
  /// ekranda üretilen iş, grup bağlamında yazılıp kişiselde kaybolurdu.
  ///
  /// Alanı provider katmanı yazıyor ([appStoreProvider]); depo bağlamı
  /// **izlemiyor**, yalnız son değeri tutuyor.
  String? _activeGroupId;
  String? get activeGroupId => _activeGroupId;
  set activeGroupId(String? value) {
    if (_activeGroupId == value) return;
    _activeGroupId = value;
    notifyListeners();
  }

  /// Depoyu bağlar ve varsa kayıtlı durumu yükler. Bootstrap'ta bir kez çağrılır.
  Future<void> attachPersistence(LocalStore store, {Outbox? outbox}) async {
    _store = store;
    _outbox = outbox;
    outbox?.load();

    final snapshot = store.readSnapshot();
    if (snapshot != null) {
      _hydrating = true;
      try {
        loadJson(snapshot);
      } catch (e, s) {
        debugPrint('Kayıtlı durum yüklenemedi: $e\n$s');
        _telemetry.capture(Ev.appError, props: {'area': 'hydrate'});
      } finally {
        _hydrating = false;
      }
    }
    notifyListeners();
  }

  /// Bekleyen yazmayı hemen diske indirir (uygulama kapanırken/arka plana
  /// giderken çağrılır — debounce penceresinde veri kaybı olmasın).
  Future<void> flush() async {
    _persistDebounce?.cancel();
    await _writeNow();
    await _outbox?.persist();
  }

  void _schedulePersist() {
    final store = _store;
    if (store == null || _hydrating) return;
    _dirty = true;
    _persistDebounce?.cancel();
    _persistDebounce = Timer(AppConfig.persistDebounce, () {
      unawaited(_writeNow());
    });
  }

  Future<void> _writeNow() async {
    final store = _store;
    if (store == null || !_dirty) return;
    try {
      await store.writeSnapshot(toJson());
      _dirty = false;
    } catch (e, s) {
      // Diske yazamamak sessizce geçilmemeli ama kullanıcı akışını da kesmemeli.
      debugPrint('Yerel kayıt başarısız: $e\n$s');
      _telemetry.capture(Ev.persistFailed);
    }
  }

  /// Mutasyonu senkron kuyruğuna yazar. Hidrasyon sırasında atlanır (diskten
  /// okunan veriyi sunucuya geri göndermek anlamsız).
  void _record(
    EntityKind kind,
    MutationOp op,
    String entityId,
    Map<String, dynamic> payload,
  ) {
    if (_hydrating) return;
    _outbox?.enqueue(
      Mutation(kind: kind, op: op, entityId: entityId, payload: payload),
    );
  }

  // --- Okuma -----------------------------------------------------------------

  List<Task> get tasks => TaskRepository.all;
  List<Note> get notes => List.unmodifiable(_notes);
  List<Habit> get habits => List.unmodifiable(_habits);

  /// Verilen günün ajanda yaprağı. Hiç yazılmamışsa **boş bir sayfa** döner,
  /// `null` değil: çağıran her yerde "sayfa var mı" diye sormak zorunda
  /// kalmasın; boş defter de bir defterdir.
  AgendaPage agendaPage(DateTime day) =>
      _agendaPages[AgendaPage.keyOf(day)] ?? AgendaPage(day: day);

  /// Yazılmış (boş olmayan) sayfaların gün anahtarları — sayfa gezinmesinde
  /// "hangi günlerde yazı var" işaretini koymak için.
  Iterable<String> get writtenAgendaDays =>
      _agendaPages.entries.where((e) => !e.value.isEmpty).map((e) => e.key);

  /// LinkIndex ve arama için tüm node'lar (görev + not).
  List<Node> get nodes => [...TaskRepository.all, ..._notes];

  List<Task> tasksForDate(DateTime day) => TaskRepository.forDate(day);

  /// Son günü [day] olan açık işler (son-gün planı S4), etkin grupta.
  ///
  /// İşin kendi günü sorulmuyor: havuzdaki iş de, başka güne konmuş iş de
  /// burada. Takvim o günde "şunun son günü" diyebilsin diye — havuzdaki
  /// işin takvimde görünmesinin tek yolu bu. Biten iş ve rutin düşer
  /// ([Task.dueState]).
  List<Task> tasksDueOn(DateTime day) {
    final key = Task.dayKey(day);
    final now = DateTime.now();
    final active = activeGroupId;
    return tasks
        .where(
          (t) =>
              t.dueDate == key &&
              t.dueState(now) != DueState.none &&
              (active == '*all*' || t.groupId == active),
        )
        .toList();
  }

  /// Bir haftanın 7 gününün görevleri (pazartesiden itibaren). Haftalık ızgara
  /// tek geçişte tüm haftayı ister; gün gün `forDate` çağırmak listeyi 7 kez
  /// taramak olurdu.
  List<List<Task>> tasksForWeek(DateTime monday) {
    final start = Task.dayKey(monday);
    return List.generate(
      7,
      (i) => TaskRepository.forDate(start.add(Duration(days: i))),
    );
  }

  /// Verilen başlangıç tarihinden itibaren n günün görevleri. Mobil için 3 veya 1 günlük
  /// görünümü desteklemek üzere eklendi.
  List<List<Task>> tasksForDays(DateTime startDay, int numDays) {
    final start = Task.dayKey(startDay);
    return List.generate(
      numDays,
      (i) => TaskRepository.forDate(start.add(Duration(days: i))),
    );
  }

  Node? nodeById(String id) {
    for (final n in nodes) {
      if (n.id == id) return n;
    }
    return null;
  }

  Task? taskById(String id) {
    for (final t in TaskRepository.all) {
      if (t.id == id) return t;
    }
    return null;
  }

  /// `[[ ]]` bağlantı indeksi. Her erişimde güncel node'lardan kurulur; böylece
  /// görevler eski TaskRepository yolu üzerinden düzenlense de bayat kalmaz.
  /// (Veri seti büyürse burada önbellek + invalidasyon eklenebilir.)
  LinkIndex get linkIndex => LinkIndex.build(nodes);

  /// [id]'ye link veren node'lar (backlink paneli).
  List<Node> backlinkNodes(String id) =>
      linkIndex.linksTo(id).map(nodeById).whereType<Node>().toList();

  /// `[[title]]` tıklaması -> hedef node (yoksa null).
  Node? resolveLink(String title) {
    final id = linkIndex.resolveTitle(title);
    return id == null ? null : nodeById(id);
  }

  // --- Görev mutasyonları (TaskRepository'ye köprü + bildirim) ---------------

  void addTask(Task task) {
    task.groupId ??= activeGroupId == '*all*' ? null : activeGroupId;
    TaskRepository.add(task);
    _record(EntityKind.task, MutationOp.upsert, task.id, task.toJson());
    _telemetry.capture(
      Ev.taskCreated,
      props: {
        'routine': task.isRoutine,
        'repeat': task.repeat.type.name,
        'scheduled': task.scheduled,
        'duration_min': (task.durationHours * 60).round(),
        'has_note': task.note.isNotEmpty,
        'has_sketch': task.sketch != null,
        // Efor isteğe bağlı; kaç kişinin gerçekten işaretlediği ölçülmeden
        // filtrenin (Ö4b) kime hitap ettiği bilinemez.
        'energy': task.energy?.name ?? 'none',
        // Giriş hunisinin son adımı (T3c): kaydolan kişi gerçekten kullanmaya
        // başladı mı? Ayrı bir olay yerine burada bir özellik, çünkü soru
        // "kaç iş oluşturuldu"nun bir alt kümesi — huni bunu süzerek kurulur.
        'first': tasks.length == 1,
      },
    );
    _touched();
  }

  void updateTask(Task task) {
    task.updatedAt = DateTime.now();
    TaskRepository.update(task);
    _record(EntityKind.task, MutationOp.upsert, task.id, task.toJson());

    _telemetry.capture(
      Ev.taskUpdated,
      props: {
        'routine': task.isRoutine,
        'scheduled': task.scheduled,
        'energy': task.energy?.name ?? 'none',
      },
    );
    _touched();
  }

  void removeTask(Task task) {
    TaskRepository.remove(task);
    _record(EntityKind.task, MutationOp.delete, task.id, const {});
    _telemetry.capture(Ev.taskDeleted, props: {'routine': task.isRoutine});
    _touched();
  }

  /// Geri alma: silinen bir görevi eski hâliyle geri koyar.
  ///
  /// [addTask] değil çünkü bu bir *oluşturma* değil. Aynı yolu kullansaydık
  /// her "geri al" bir `taskCreated` olayı üretir, oluşturma sayıları geri
  /// alınan silmelerle şişerdi. Senkron kaydı yine düşüyor — diğer cihaz
  /// görevin geri geldiğini görmeli.
  void restoreTask(Task task) {
    TaskRepository.add(task);
    _record(EntityKind.task, MutationOp.upsert, task.id, task.toJson());
    _touched();
  }

  void endRoutineBefore(Task task, DateTime day) {
    TaskRepository.endRoutineBefore(task, day);
    // Rutin ya kısaldı ya tamamen silindi; hangisi olduğunu repodan doğrula.
    final stillThere = taskById(task.id) != null;
    _record(
      EntityKind.task,
      stillThere ? MutationOp.upsert : MutationOp.delete,
      task.id,
      stillThere ? task.toJson() : const {},
    );
    _touched();
  }

  /// Gün içinde tekrarlayan işin **tek bir tekrarını** işaretler (Z6).
  ///
  /// Ayrı bir kapı: [setTaskDone] günün tamamını yazıyor. Aynı kapıdan
  /// geçselerdi sabah dozunu işaretlemek akşamkini de bitmiş sayardı.
  /// Günün tamamlanmışlığını `Task.setSlotDone` kendisi hesaplıyor —
  /// hepsi bitmeden gün bitmiş olmuyor.
  void setTaskSlotDone(Task task, DateTime day, double hour, bool done) {
    task.setSlotDone(day, hour, done);
    task.updatedAt = DateTime.now();
    _record(EntityKind.task, MutationOp.upsert, task.id, task.toJson());
    _telemetry.capture(
      done ? Ev.taskCompleted : Ev.taskUncompleted,
      props: {'routine': task.isRoutine, 'slot': true},
    );
    _syncHabitWithTask(task, day);
    _touched();
  }

  void setTaskDone(Task task, DateTime day, bool done) {
    task.setDone(day, done);
    task.updatedAt = DateTime.now();
    _record(EntityKind.task, MutationOp.upsert, task.id, task.toJson());
    _telemetry.capture(
      done ? Ev.taskCompleted : Ev.taskUncompleted,
      props: {
        'routine': task.isRoutine,
        // Zamanında mı, gecikmeli mi tamamlandı — erteleme analizinin girdisi.
        'days_late': Task.dayKey(
          DateTime.now(),
        ).difference(Task.dayKey(day)).inDays,
      },
    );
    _syncHabitWithTask(task, day);
    _touched();
  }

  /// Aynı adlı alışkanlığı işin o günkü durumuna eşitler (H3). Bağ ad
  /// üzerinden: [addHabitFromHistory] geçmişi de aynı anahtarla dolduruyor.
  /// Tik kaldırılınca alışkanlık ancak o gün aynı adlı başka bitmiş iş
  /// yoksa geri alınır.
  void _syncHabitWithTask(Task task, DateTime day) {
    final key = _titleKey(task.title);
    final done = TaskRepository.all.any(
      (t) => _titleKey(t.title) == key && t.isDoneOn(day),
    );
    for (final h in _habits) {
      if (_titleKey(h.title) != key || h.isDoneOn(day) == done) continue;
      h.setDone(day, done);
      h.touch();
      _record(EntityKind.habit, MutationOp.upsert, h.id, h.toJson());
    }
  }

  /// [_syncHabitWithTask]'ın tersi (D2): alışkanlık şeritten ya da ısı
  /// haritasından işaretlenince o gün takvimde duran aynı adlı iş de tiklenir.
  /// Birden çok iş varsa yalnız ilki; tik kalkınca hepsi kalkar.
  void _syncTasksWithHabit(Habit habit, DateTime day) {
    final key = _titleKey(habit.title);
    final done = habit.isDoneOn(day);
    final same = TaskRepository.all
        .where((t) => _titleKey(t.title) == key && !t.inPool && t.occursOn(day))
        .toList();
    if (done && same.any((t) => t.isDoneOn(day))) return;
    for (final t in done ? same.take(1) : same) {
      if (t.isDoneOn(day) == done) continue;
      t.setDone(day, done);
      t.updatedAt = DateTime.now();
      _record(EntityKind.task, MutationOp.upsert, t.id, t.toJson());
    }
  }

  // --- Havuz ("Kenarda Bekleyenler") ----------------------------------------

  /// İşi havuza alır: takvimden çekilir ama **silinmez**.
  ///
  /// [Task.date] korunuyor — havuzdan çıkarken hangi günden geldiğini
  /// bilebilmek için. Saat de duruyor: geri koyarken kullanıcıya aynı saati
  /// önermek, onu sıfırdan seçtirmekten iyi.
  ///
  /// **Rutinler havuza girmez.** "Her gün tekrarlayan ama hiçbir gün görünmeyen
  /// iş" tanımsız bir şey; rutinde doğru eylem o günü atlamak. Kural asıl olarak
  /// arayüzde uygulanıyor (rutinde bu eylem hiç gösterilmiyor); buradaki
  /// denetim, bir çağrı yerinin unutulması hâlinde veriyi tutarsız bırakmamak
  /// için.
  void moveToPool(Task task) {
    assert(!task.isRoutine, 'Rutin havuza atılamaz (bkz. plan K2)');
    if (task.isRoutine || task.inPool) return;

    task.inPool = true;
    task.updatedAt = DateTime.now();
    TaskRepository.update(task);
    _record(EntityKind.task, MutationOp.upsert, task.id, task.toJson());
    _telemetry.capture(
      Ev.taskPooled,
      props: {
        'scheduled': task.scheduled,
        'energy': task.energy?.name ?? 'none',
      },
    );
    _touched();
  }

  /// Havuza doğrudan yeni bir iş yazar (plan H4).
  ///
  /// Havuz artık yalnız takvimden çekilenin beklediği yer değil, işin
  /// **doğduğu** yer de: önce yazılır, sonra günlere sürüklenir. `date`
  /// modelde zorunlu (esnek-plan K1) — bugün yazılıyor, ama `inPool`
  /// bayrağı yüzünden hiçbir takvimde görünmüyor.
  Task addToPool(String title, {TaskCategory? category}) {
    final cat = category ?? AppData.categories.first;
    final task = Task(
      title: title.trim(),
      color: cat.color,
      categoryName: cat.name,
      date: Task.dayKey(DateTime.now()),
      inPool: true,
    );
    addTask(task);
    return task;
  }

  /// İşi havuzdan çıkarıp takvime koyar.
  ///
  /// [toDay] verilmezse iş **eski gününe** döner: havuza atılırken korunan
  /// tarih tam bu an için saklanıyordu. [untimed] doluysa iş eski saatini
  /// almadan **saatsiz** iner — gün başlığına bırakma (plan H5).
  void pullFromPool(
    Task task, {
    DateTime? toDay,
    double? startHour,
    bool untimed = false,
  }) {
    if (!task.inPool) return;

    // Ölçüm için: havuza atıldığından beri geçen gün. Ayrı bir `pooledAt`
    // alanı yok — havuzdaki bir işe başka türlü dokunulmadığı sürece son
    // güncelleme zamanı bunun yeterince iyi bir yaklaşığı. `updatedAt`
    // aşağıda ezileceği için şimdi okunuyor.
    final waited = Task.dayKey(
      DateTime.now(),
    ).difference(Task.dayKey(task.updatedAt)).inDays;

    final target = Task.dayKey(toDay ?? task.date);
    task.inPool = false;
    task.date = target;
    if (untimed) {
      task.startHour = null;
    } else if (startHour != null) {
      if (task.durationHours == 0) task.durationHours = 1.0;
      task.startHour = clampStartWithin(startHour, task.durationHours);
    }
    task.updatedAt = DateTime.now();
    TaskRepository.update(task);
    _record(EntityKind.task, MutationOp.upsert, task.id, task.toJson());
    _telemetry.capture(
      Ev.taskUnpooled,
      props: {
        'scheduled': task.scheduled,
        // Havuzda kaç gün beklediği: havuzun çöp kutusuna dönüp dönmediğini
        // söyleyen tek sayı.
        'days_waited': waited,
      },
    );
    _touched();
  }

  /// Havuzdaki işi takvime koymadan "yaptım" diye kapatır (son-gün planı S2).
  ///
  /// İş havuzdan çıkar, **bugüne saatsiz** iner ve bugün için tamamlanmış
  /// sayılır. Havuzda bitmiş iş birikmiyor; "ne zaman yaptım" bilgisi de
  /// doğru güne düşüyor, raporlar sayıyor. Geri almak için [undoCompleteFromPool].
  void completeFromPool(Task task) {
    if (!task.inPool) return;
    final today = Task.dayKey(DateTime.now());
    pullFromPool(task, toDay: today, untimed: true);
    setTaskDone(task, today, true);
  }

  /// [completeFromPool]'u geri alır: tamamlanma kalkar, iş eski günü ve
  /// saatiyle havuza döner.
  void undoCompleteFromPool(Task task, {DateTime? date, double? startHour}) {
    setTaskDone(task, task.date, false);
    task.date = date ?? task.date;
    task.startHour = startHour;
    moveToPool(task);
  }

  // --- "Günü kurtar" (Kaos düğmesi) -----------------------------------------

  /// Rutinin tek bir gününü atlar / atlamayı geri alır.
  ///
  /// Silmekten farkı: rutin yerinde kalır, yarın yine gelir. [Task.completedOn]
  /// hiç dokunulmaz — atlanan gün tamamlanmış sayılmaz.
  void skipRoutineOn(
    Task task,
    DateTime day,
    bool skipped, {
    String source = 'block',
  }) {
    if (task.isSkippedOn(day) == skipped) return;

    task.setSkipped(day, skipped);
    task.updatedAt = DateTime.now();
    TaskRepository.update(task);
    _record(EntityKind.task, MutationOp.upsert, task.id, task.toJson());
    if (source != 'rescue') {
      _telemetry.capture(
        Ev.routineSkipped,
        props: {'skipped': skipped, 'source': source},
      );
    }
    _touched();
  }

  /// Rutinin tek bir gününü takvimden siler (görünmeyecek şekilde gizler) veya geri alır.
  void excludeRoutineOn(
    Task task,
    DateTime day,
    bool excluded, {
    String source = 'block',
  }) {
    if (task.isExcludedOn(day) == excluded) return;

    task.setExcluded(day, excluded);
    task.updatedAt = DateTime.now();
    TaskRepository.update(task);
    _record(EntityKind.task, MutationOp.upsert, task.id, task.toJson());
    _touched();
  }

  /// Rutini verilen haftanın tüm günlerinden siler / görünmeyecek şekilde gizler.
  ///
  /// Gelecek ve geçmiş haftaların tekrarlarına dokunmaz (vize/sınav haftası için).
  void excludeRoutineForWeek(
    Task task,
    DateTime anyDayInWeek,
    bool excluded, {
    String source = 'block',
  }) {
    final d = Task.dayKey(anyDayInWeek);
    final monday = d.subtract(Duration(days: d.weekday - 1));
    var changed = false;
    for (var i = 0; i < 7; i++) {
      final day = monday.add(Duration(days: i));
      if (task.matchesDay(day)) {
        if (task.isExcludedOn(day) != excluded) {
          task.setExcluded(day, excluded);
          changed = true;
        }
      }
    }
    if (!changed) return;

    task.updatedAt = DateTime.now();
    TaskRepository.update(task);
    _record(EntityKind.task, MutationOp.upsert, task.id, task.toJson());
    _touched();
  }

  /// Rutinin tüm hariç tutulan (silinen) günlerini temizler ve hepsini geri getirir.
  void clearRoutineExclusions(Task task) {
    if (task.excludedOn.isEmpty) return;
    task.excludedOn.clear();
    task.updatedAt = DateTime.now();
    TaskRepository.update(task);
    _record(EntityKind.task, MutationOp.upsert, task.id, task.toJson());
    _touched();
  }

  // --- "Bugün iptal" (tek kapı) ---------------------------------------------

  /// İş o gün için iptal edilmiş mi?
  ///
  /// Rutinde "iptal" = o günü atlamak, tek günlük işte = havuza almak. Çağıran
  /// tarafın hangisi olduğunu bilmesi gerekmiyor; menüde tek satır görünsün
  /// diye ayrım burada kalıyor (plan K3).
  bool isCancelledOn(Task task, DateTime day) =>
      task.isRoutine ? task.isSkippedOn(day) : task.inPool;

  /// İşi o gün için iptal eder ve **bildirimde yazılacak cümleyi** döner.
  ///
  /// Cümleyi burası üretiyor çünkü mekanizmayı yalnız burası biliyor: ekran
  /// "iptal ettim" der, ne olduğunu ("kenara alındı" / "bugünlük atlandı")
  /// buradan öğrenir. Mekanizma gizlenmiyor, yalnızca *seçtirilmiyor*.
  String cancelOn(Task task, DateTime day, {String source = 'block'}) {
    if (task.isRoutine) {
      skipRoutineOn(task, day, true, source: source);
      return 'Bugünlük atlandı';
    }
    moveToPool(task);
    return kMovedToPool;
  }

  /// İptali geri alır: atlanan rutin geri gelir, havuzdaki iş [day] gününe
  /// döner.
  void undoCancelOn(Task task, DateTime day, {String source = 'block'}) {
    if (task.isRoutine) {
      skipRoutineOn(task, day, false, source: source);
    } else {
      pullFromPool(task, toDay: day);
    }
  }

  /// Planı uygular: tek günlük işler havuza, rutinler o günün atlananlarına.
  ///
  /// Tek bir bildirim atıyor (`_touched` sonda): sekiz işi tek tek bildirmek
  /// haftalık ızgarayı sekiz kez yeniden kurardı. Telemetri de tek olay —
  /// ölçülmek istenen "kaç iş süpürüldü", "kaç kez `moveToPool` çağrıldı"
  /// değil.
  void applyDayRescue(DayRescuePlan plan) {
    if (plan.isEmpty) return;

    for (final task in plan.toPool) {
      task.inPool = true;
      task.updatedAt = DateTime.now();
      TaskRepository.update(task);
      _record(EntityKind.task, MutationOp.upsert, task.id, task.toJson());
    }
    for (final task in plan.toSkip) {
      task.setSkipped(plan.day, true);
      task.updatedAt = DateTime.now();
      TaskRepository.update(task);
      _record(EntityKind.task, MutationOp.upsert, task.id, task.toJson());
    }

    _telemetry.capture(
      Ev.dayRescued,
      props: {
        'pooled': plan.toPool.length,
        'skipped': plan.toSkip.length,
        'total': plan.total,
      },
    );
    _touched();
  }

  /// Kurtarmayı geri alır: havuza gidenler eski günlerine döner (saatleri
  /// zaten hiç değişmedi), atlanan rutinlerin atlaması silinir.
  void undoDayRescue(DayRescuePlan plan) {
    for (final task in plan.toPool) {
      task.inPool = false;
      task.updatedAt = DateTime.now();
      TaskRepository.update(task);
      _record(EntityKind.task, MutationOp.upsert, task.id, task.toJson());
    }
    for (final task in plan.toSkip) {
      task.setSkipped(plan.day, false);
      task.updatedAt = DateTime.now();
      TaskRepository.update(task);
      _record(EntityKind.task, MutationOp.upsert, task.id, task.toJson());
    }

    _telemetry.capture(Ev.dayRescueUndone, props: {'total': plan.total});
    _touched();
  }

  // --- Izgara etkileşimleri (sürükle-bırak) ---------------------------------

  /// Bir görevi ızgarada başka bir gün/saate taşır.
  ///
  /// Rutin semantiği — bilinçli tercih:
  ///   * **Saat** değişikliği rutinin tüm tekrarlarına uygulanır (kullanıcı
  ///     "sabah koşusunu 7'ye alayım" derken tek günü kastetmez).
  ///   * **Gün** değişikliği haftalık rutinde ilgili haftagününü değiştirir;
  ///     günlük/aylık rutinde gün taşıması yok sayılır (anlamsız olurdu).
  ///   * Tek günlük işte ikisi de doğrudan uygulanır.
  ///
  /// [newStartHour] 15 dakikalık ızgaraya oturtulmuş gelmelidir.
  void moveTask(
    Task task, {
    required DateTime toDay,
    required double newStartHour,
  }) {
    final fromDay = task.date;
    // Aralar dahil: bölünmüş işin son parçası gün sonundan taşmasın.
    final start = clampStartWithin(newStartHour, task.spanHours);
    final targetDay = Task.dayKey(toDay);

    if (task.isRoutine) {
      if (task.repeat.type == RepeatType.weekly) {
        final oldWeekdays = task.repeat.weekdays.isEmpty
            ? {task.date.weekday}
            : task.repeat.weekdays;
        // Sürüklenen tekrar hangi haftagünündeyse onu hedefe taşı, diğerleri kalsın.
        final sourceWeekday = _weekdayBeingDragged(
          task,
          targetDay,
          oldWeekdays,
        );
        final next = {...oldWeekdays}
          ..remove(sourceWeekday)
          ..add(targetDay.weekday);
        task.repeat = task.repeat.copyWith(weekdays: next);
      }
    } else {
      task.date = targetDay;
    }

    task.startHour = start;
    task.updatedAt = DateTime.now();
    TaskRepository.update(task);
    _record(EntityKind.task, MutationOp.upsert, task.id, task.toJson());

    _telemetry.capture(
      Ev.taskMoved,
      props: {
        'routine': task.isRoutine,
        'day_delta': targetDay.difference(Task.dayKey(fromDay)).inDays,
        'hour': start.round(),
      },
    );
    _touched();
  }

  /// Tek günlük işi başka bir güne taşır; saat (varsa) **olduğu gibi kalır**.
  ///
  /// [moveTask]'tan ayrı çünkü o saati zorunlu yazıyor: aylık hücreden
  /// sürüklenen saatsiz bir iş 00:00'a çakılırdı. [clearTime] doluysa iş
  /// saatsiz olur — haftalıkta gün başlığına / saatsiz şeride bırakma.
  ///
  /// Rutinler buradan geçmez: aylık ızgarada bir rutini sürüklemek "bütün
  /// salıları perşembe yap" demek ve bu o ekranda görünmüyor (plan H2).
  void moveTaskToDay(Task task, DateTime toDay, {bool clearTime = false}) {
    if (task.isRoutine) return;
    final target = Task.dayKey(toDay);
    if (target == Task.dayKey(task.date) && !(clearTime && task.scheduled)) {
      return;
    }

    final fromDay = task.date;
    task.date = target;
    if (clearTime) task.startHour = null;
    task.updatedAt = DateTime.now();
    TaskRepository.update(task);
    _record(EntityKind.task, MutationOp.upsert, task.id, task.toJson());

    _telemetry.capture(
      Ev.taskMoved,
      props: {
        'routine': false,
        'day_delta': target.difference(Task.dayKey(fromDay)).inDays,
        'hour': task.startHour?.round() ?? -1,
      },
    );
    _touched();
  }

  /// Seçilen işleri birlikte kaydırır (çoklu seçim planı S4): hepsi tutulan
  /// işle **aynı farkla** — [dayDelta] gün, [hourDelta] saat.
  ///
  /// [items] seçimdeki (iş, gün) çiftleri; aynı rutin birkaç gün seçilmiş
  /// olabilir. Kurallar tek tek taşımadakiyle ([moveTask], [moveTaskToDay])
  /// aynı, yalnız kaynak gün tahmin edilmiyor, seçimden biliniyor:
  ///   * Tek günlük iş: gün kayar; saatliyse saat de kayar (gün içinde kalır).
  ///   * Rutin: saat **bir kez** kayar (bütün tekrarlar); haftalık rutinde
  ///     seçilen haftagünleri kayar, seçilmeyenler yerinde kalır. Günlük /
  ///     aylık rutinde gün kayması yok sayılır.
  ///   * Gün içinde birkaç kez olan işin (Z6) saatleri dokunulmaz — tek bir
  ///     `startHour` yazmak hepsini birden taşırdı.
  ///   * [includeRoutines] kapalıysa rutinler hiç kımıldamaz (aylık ızgara,
  ///     plan H2).
  ///
  /// Tek bildirim atar. Değişen işleri döner.
  List<Task> shiftTasks(
    Iterable<({Task task, DateTime day})> items, {
    required int dayDelta,
    required double hourDelta,
    bool includeRoutines = true,
  }) {
    final byId = <String, (Task, Set<DateTime>)>{};
    for (final i in items) {
      final entry = byId.putIfAbsent(i.task.id, () => (i.task, <DateTime>{}));
      entry.$2.add(Task.dayKey(i.day));
    }

    final changed = <Task>[];
    for (final (task, days) in byId.values) {
      if (task.inPool) continue;
      if (task.isRoutine && !includeRoutines) continue;
      var moved = false;

      if (task.scheduled && hourDelta != 0 && !task.hasManyTimes) {
        final start = clampStartWithin(
          task.startHour! + hourDelta,
          task.spanHours,
        );
        if (start != task.startHour) {
          task.startHour = start;
          moved = true;
        }
      }

      if (dayDelta != 0) {
        if (!task.isRoutine) {
          task.date = Task.dayKey(task.date).add(Duration(days: dayDelta));
          moved = true;
        } else if (task.repeat.type == RepeatType.weekly && dayDelta % 7 != 0) {
          final old = task.repeat.weekdays.isEmpty
              ? {task.date.weekday}
              : task.repeat.weekdays;
          final from = {for (final d in days) d.weekday};
          final to = {
            for (final d in days) d.add(Duration(days: dayDelta)).weekday,
          };
          final next = {...old}
            ..removeAll(from)
            ..addAll(to);
          if (!setEquals(next, old)) {
            task.repeat = task.repeat.copyWith(weekdays: next);
            moved = true;
          }
        }
      }

      if (!moved) continue;
      task.updatedAt = DateTime.now();
      TaskRepository.update(task);
      _record(EntityKind.task, MutationOp.upsert, task.id, task.toJson());
      changed.add(task);
    }

    if (changed.isEmpty) return changed;
    _telemetry.capture(
      Ev.taskMoved,
      props: {
        'routine': changed.any((t) => t.isRoutine),
        'day_delta': dayDelta,
        'count': changed.length,
      },
    );
    _touched();
    return changed;
  }

  /// Haftalık rutinde sürüklenen tekrarın kaynak haftagünü. Hedef gün zaten
  /// kümede varsa (aynı güne bırakma) değişiklik gerekmez.
  int _weekdayBeingDragged(Task task, DateTime targetDay, Set<int> weekdays) {
    if (weekdays.contains(targetDay.weekday)) return targetDay.weekday;
    // Hedefe en yakın haftagünü taşınıyor kabul edilir.
    return weekdays.reduce((a, b) {
      final da = (a - targetDay.weekday).abs();
      final db = (b - targetDay.weekday).abs();
      return da <= db ? a : b;
    });
  }

  /// Blok kenarından çekerek süreyi değiştirir.
  void resizeTask(Task task, double newDurationHours) {
    final duration = newDurationHours.clamp(kMinDurationHours, 24.0);
    final start = task.startHour ?? 0.0;
    // Gün sonunu taşmasın: 23:00'te başlayan iş en fazla 1 saat olabilir.
    // Bölünmüş işte aralar da gün içinde yer kaplıyor ve son parça son
    // aranın önüne geçemiyor.
    final gapHours = task.spanHours - task.durationHours;
    final floor = math.max(kMinDurationHours, task.minDurationWithGaps);
    task.durationHours = duration.clamp(
      floor,
      math.max(floor, 24.0 - start - gapHours),
    );
    task.updatedAt = DateTime.now();
    TaskRepository.update(task);
    _record(EntityKind.task, MutationOp.upsert, task.id, task.toJson());
    _telemetry.capture(
      Ev.taskResized,
      props: {'duration_min': (task.durationHours * 60).round()},
    );
    _touched();
  }

  // --- İşi böl ---------------------------------------------------------------

  /// [wallHour]'da [length] saatlik ara açar (bkz. [Task.splitAt]). Olmuyorsa
  /// iş değişmez ve `false` döner.
  bool splitTask(
    Task task,
    double wallHour,
    double length, {
    required bool keepEnd,
  }) {
    if (!task.splitAt(wallHour, length, keepEnd: keepEnd)) return false;
    _saveGaps(task);
    _telemetry.capture(
      Ev.taskSplit,
      props: {'gap_min': (length * 60).round(), 'keep_end': keepEnd},
    );
    return true;
  }

  /// [index]'teki arayı kaldırır; iş o noktada birleşir.
  bool mergeTaskGap(Task task, int index) {
    if (!task.mergeGap(index)) return false;
    _saveGaps(task);
    return true;
  }

  /// [index]'teki aranın uzunluğunu değiştirir.
  bool resizeTaskGap(Task task, int index, double length) {
    if (!task.resizeGap(index, length)) return false;
    _saveGaps(task);
    return true;
  }

  void _saveGaps(Task task) {
    task.updatedAt = DateTime.now();
    TaskRepository.update(task);
    _record(EntityKind.task, MutationOp.upsert, task.id, task.toJson());
    _touched();
  }

  // --- Not mutasyonları ------------------------------------------------------

  void addNote(Note note) {
    note.groupId ??= activeGroupId == '*all*' ? null : activeGroupId;
    _notes.add(note);
    _record(EntityKind.note, MutationOp.upsert, note.id, note.toJson());
    _telemetry.capture(Ev.noteCreated);
    _touched();
  }

  void updateNote(Note note) {
    note.updatedAt = DateTime.now();
    final i = _notes.indexWhere((n) => n.id == note.id);
    i == -1 ? _notes.add(note) : _notes[i] = note;
    _record(EntityKind.note, MutationOp.upsert, note.id, note.toJson());
    _touched();
  }

  void removeNote(Note note) {
    _notes.removeWhere((n) => n.id == note.id);
    _record(EntityKind.note, MutationOp.delete, note.id, const {});
    _touched();
  }

  // --- Hedef mutasyonları (H0) ----------------------------------------------
  //
  // Hedef bir not (bkz. [Note.goal]); kayıt, senkron ve grup bağlamı notunki.
  // Burada yalnız gövdenin adımlardan yeniden yazılması ekleniyor.

  Note addGoal(String title, Goal goal) {
    final note = Note(title: title.trim(), body: goal.bodyFor(), goal: goal);
    addNote(note);
    return note;
  }

  void updateGoal(Note note, {String? title, Goal? goal}) {
    if (title != null) note.title = title.trim();
    if (goal != null) note.goal = goal;
    note.body = note.goal?.bodyFor() ?? note.body;
    updateNote(note);
  }

  /// Hedefi siler. Adımların takvimdeki işleri **yerinde kalır**: yapılmış ya
  /// da planlanmış bir ders, hedef silindi diye takvimden kaybolmamalı.
  void removeGoal(Note note) => removeNote(note);

  // --- Ajanda sayfası mutasyonları ------------------------------------------

  /// Bir günün yaprağını yazar.
  ///
  /// `_record` **çağrılmıyor** ve bu bilinçli: ajanda sayfalarının senkronu
  /// plan §9'da kapsam dışı. Mutasyon kuyruğuna girselerdi sunucuda karşılığı
  /// olmayan bir varlık için kuyruk şişer, senkron motoru da her denemede
  /// bilinmeyen bir tür görürdü.
  ///
  /// Boş sayfa **silinir**, boş kayıt olarak tutulmaz: dokunulup vazgeçilmiş
  /// her gün için anlık görüntüde bir satır bırakmanın kimseye faydası yok.
  void saveAgendaPage(AgendaPage page) {
    if (page.isEmpty) {
      _agendaPages.remove(page.key);
    } else {
      _agendaPages[page.key] = page;
    }
    _touched();
  }

  // --- Alışkanlık mutasyonları ----------------------------------------------

  void addHabit(Habit habit) {
    habit.groupId ??= activeGroupId == '*all*' ? null : activeGroupId;
    _habits.add(habit);
    _record(EntityKind.habit, MutationOp.upsert, habit.id, habit.toJson());
    _telemetry.capture(
      Ev.habitCreated,
      props: {'target_per_week': habit.targetPerWeek},
    );
    _touched();
  }

  /// [title] ile aynı adı taşıyan işleri sayar (büyük/küçük harf ve
  /// kenar boşlukları yok sayılır). Hızlı eklemenin "alışkanlık yap" önerisi
  /// buna bakıyor.
  /// Alışkanlığı günceller, değişiklik damgasını tazeler ve senkronu tetikler.
  void updateHabit(Habit habit) {
    habit.touch();
    _record(EntityKind.habit, MutationOp.upsert, habit.id, habit.toJson());
    _touched();
  }

  int countTasksTitled(String title) {
    final key = _titleKey(title);
    if (key.isEmpty) return 0;
    return TaskRepository.all.where((t) => _titleKey(t.title) == key).length;
  }

  /// Aynı adlı işlerin son dört haftadaki sıklığından haftalık hedef tahmini
  /// (1–7). Öneriden açılan alışkanlık kullanıcının gerçek ritmiyle doğsun.
  int suggestedHabitTarget(String title) {
    final key = _titleKey(title);
    final since = dayOnly(DateTime.now()).subtract(const Duration(days: 28));
    final days = {
      for (final t in TaskRepository.all)
        if (_titleKey(t.title) == key && !t.date.isBefore(since))
          dayOnly(t.date),
    };
    return (days.length / 4).round().clamp(1, 7);
  }

  /// Bu adda bir alışkanlık zaten var mı?
  bool hasHabitTitled(String title) {
    final key = _titleKey(title);
    return _habits.any((h) => _titleKey(h.title) == key);
  }

  /// Yeni bir alışkanlık açar; aynı adla eklenmiş işlerin tamamlandığı günler
  /// alışkanlığın geçmişine dolar. Kullanıcı "Kitap Okuma"yı haftalardır iş
  /// olarak ekliyorsa alışkanlık sıfırdan değil, o geçmişle doğar. İşlere
  /// dokunulmaz: takvimde oldukları gibi kalırlar.
  Habit addHabitFromHistory({
    required String title,
    required Color color,
    required int targetPerWeek,
  }) {
    final key = _titleKey(title);
    final habit = Habit(
      title: title.trim(),
      color: color,
      targetPerWeek: targetPerWeek,
      doneDates: {
        for (final t in TaskRepository.all)
          if (_titleKey(t.title) == key) ...t.completedOn.map(dayOnly),
      },
    );
    addHabit(habit);
    return habit;
  }

  static String _titleKey(String s) => s.trim().toLowerCase();

  /// [title] ile aynı adı taşıyan alışkanlık; yoksa null.
  Habit? habitTitled(String title) {
    final key = _titleKey(title);
    if (key.isEmpty) return null;
    for (final h in _habits) {
      if (_titleKey(h.title) == key) return h;
    }
    return null;
  }

  /// Bir alışkanlığa bağlı (aynı adlı) iş bloğunun köşesindeki ince yazı:
  /// o haftanın yapılan/hedef sayısı ("1/3"). Her gün hedefli alışkanlıkta
  /// null — orada seri şeridi zaten anlatıyor.
  String? habitProgressLabel(Task task, DateTime day) {
    final h = habitTitled(task.title);
    if (h == null || h.isEveryDay) return null;
    return '${h.doneInWeekOf(day)}/${h.targetPerWeek}';
  }

  /// Alışkanlık için henüz takvime ya da havuza konmamış bir iş taslağı.
  /// Havuz bayrağı taşıyor ki havuzdan çekme hedefleri onu kabul etsin;
  /// depoya ancak [placeHabitDraft] ya da [addHabitToPool] yazar.
  Task habitDraft(Habit habit) {
    TaskCategory? cat;
    for (final c in AppData.categories) {
      if (c.color.toARGB32() == habit.color.toARGB32()) {
        cat = c;
        break;
      }
    }
    return Task(
      title: habit.title,
      color: habit.color,
      categoryName: cat?.name ?? '',
      date: Task.dayKey(DateTime.now()),
      inPool: true,
    );
  }

  /// Şeritten sürüklenen taslağı o güne (saat verildiyse o saate) yazar (H5).
  Task placeHabitDraft(Task draft, DateTime day, {double? startHour}) {
    draft.inPool = false;
    draft.date = Task.dayKey(day);
    draft.startHour = startHour == null
        ? null
        : clampStartWithin(startHour, draft.durationHours);
    addTask(draft);
    return draft;
  }

  /// Bu hafta havuza düşmesi gereken iş sayısı (H6): hedef − yapılan −
  /// takvimde (bugünden sonra) duran − havuzda bekleyen. Geçmiş günde
  /// yapılmadan kalan iş sayılmaz: o fırsat kaçtı, yerine yenisi gerek.
  int habitPoolGap(Habit habit, {DateTime? now}) {
    final today = dayOnly(now ?? DateTime.now());
    final key = _titleKey(habit.title);
    final same = TaskRepository.all.where((t) => _titleKey(t.title) == key);
    final monday = Habit.weekStart(today);
    var placed = 0;
    for (var i = 0; i < 7; i++) {
      final d = monday.add(Duration(days: i));
      if (d.isBefore(today) || habit.isDoneOn(d)) continue;
      placed += same.where((t) => t.occursOn(d)).length;
    }
    placed += same.where((t) => t.inPool && t.completedOn.isEmpty).length;
    return (habit.targetPerWeek - habit.doneInWeekOf(today) - placed).clamp(
      0,
      7,
    );
  }

  /// Haftalık açığı havuza iş olarak düşürür (H6); eklenenleri döner
  /// (geri alma için).
  List<Task> addHabitToPool(Habit habit, {DateTime? now, int? count}) {
    final gap = habitPoolGap(habit, now: now);
    final n = count ?? gap;
    if (n <= 0) return const [];
    final added = [for (var i = 0; i < n; i++) habitDraft(habit)];
    for (final t in added) {
      addTask(t);
    }
    return added;
  }

  /// Alışkanlığın gün seçiminden doğan, hâlâ süren haftalık rutini (H4).
  Task? habitRoutine(Habit habit, {DateTime? now}) {
    final today = dayOnly(now ?? DateTime.now());
    final key = _titleKey(habit.title);
    Task? found;
    for (final t in TaskRepository.all) {
      if (t.repeat.type != RepeatType.weekly || _titleKey(t.title) != key) {
        continue;
      }
      final until = t.repeat.until;
      if (until != null && until.isBefore(today)) continue;
      found = t;
    }
    return found;
  }

  /// Alışkanlığın günlerini değiştirir ve takvimdeki haftalık rutini ona
  /// eşitler (H4). Rutin saatsiz yazılır; saat istenirse iş düzenleyiciden.
  ///
  /// Geçmiş korunur: günler değişince eski rutin dünden kapanır, yenisi
  /// bugün başlar. Hepsi kaldırılınca rutin yalnız kapanır — gizlenir,
  /// silinmez. Bugün açılmış rutin ise yerinde güncellenir.
  void setHabitWeekdays(Habit habit, Set<int> days, {DateTime? now}) {
    final today = dayOnly(now ?? DateTime.now());
    habit.weekdays
      ..clear()
      ..addAll(days);
    // 3 gün seçildiyse hedef 2'de kalmasın.
    if (days.length > habit.targetPerWeek) habit.targetPerWeek = days.length;
    habit.touch();
    _record(EntityKind.habit, MutationOp.upsert, habit.id, habit.toJson());

    final routine = habitRoutine(habit, now: today);
    if (routine != null) {
      if (days.isNotEmpty && Task.dayKey(routine.date) == today) {
        routine.repeat = routine.repeat.copyWith(weekdays: {...days});
        updateTask(routine);
        return;
      }
      routine.repeat = routine.repeat.copyWith(
        until: today.subtract(const Duration(days: 1)),
      );
      updateTask(routine);
    }
    if (days.isEmpty) {
      _touched();
      return;
    }
    final draft = habitDraft(habit);
    addTask(
      Task(
        title: draft.title,
        color: draft.color,
        categoryName: draft.categoryName,
        date: today,
        repeat: Repeat(RepeatType.weekly, weekdays: {...days}),
      ),
    );
  }

  void removeHabit(Habit habit) {
    _habits.removeWhere((h) => h.id == habit.id);
    _record(EntityKind.habit, MutationOp.delete, habit.id, const {});
    _touched();
  }

  /// Alışkanlığı verilen günde işaretle/kaldır (ısı haritası hücresi tıklaması).
  ///
  /// [source] tikin nereden geldiğini ayırır: alışkanlık ekranından mı, ana
  /// ekrandaki günlük şeritten mi. Şeridin varlık sebebi tam olarak bu —
  /// ölçmeden bilinemez.
  void toggleHabit(Habit habit, DateTime day, {String source = 'habits'}) {
    habit.toggle(day);
    // Damga mutasyondan **önce** tazelenmeli: `toJson` onu da taşıyor ve
    // sunucudaki LWW karşılaştırması bu değere bakıyor. Sonra tazelesek
    // kuyruğa eski damgalı bir kayıt girerdi.
    habit.touch();
    _record(EntityKind.habit, MutationOp.upsert, habit.id, habit.toJson());
    _syncTasksWithHabit(habit, day);
    _telemetry.capture(
      Ev.habitToggled,
      props: {
        'done': habit.isDoneOn(day),
        'streak': habit.currentStreak,
        'source': source,
      },
    );
    _touched();
  }

  // --- Kategoriler -----------------------------------------------------------

  /// Kullanıcının eklediği özel kategori. Önceden yalnızca bellekteydi ve
  /// uygulama kapanınca kayboluyordu; artık anlık görüntüde taşınıyor.
  void addCategory(TaskCategory category) {
    if (AppData.categories.any((c) => c.name == category.name)) return;
    AppData.categories.add(category);
    _record(EntityKind.category, MutationOp.upsert, category.name, {
      'name': category.name,
      'colorHex': colorToHex(category.color),
      if (category.customLabel != null) 'label': category.customLabel,
    });
    _touched();
  }

  /// Özel kategoriyi listeden kaldırır. Hazırda hiçbir şey yapmaz.
  ///
  /// O kategoriyi taşıyan işlere dokunulmuyor: ad ve renk işin kendisinde,
  /// iş görünmeye ve raporlarda sayılmaya aynı adla devam ediyor (K1).
  void removeCategory(String name) {
    final i = AppData.categories.indexWhere((c) => c.name == name);
    if (i == -1 || AppData.categories[i].isPreset) return;
    AppData.categories.removeAt(i);
    _record(EntityKind.category, MutationOp.delete, name, {'name': name});
    _touched();
  }

  void updateCategory(TaskCategory category) {
    final i = AppData.categories.indexWhere((c) => c.name == category.name);
    if (i != -1) {
      AppData.categories[i] = category;
      _record(EntityKind.category, MutationOp.upsert, category.name, {
        'name': category.name,
        'colorHex': colorToHex(category.color),
        if (category.customLabel != null) 'label': category.customLabel,
      });
      _touched();
    }
  }

  /// Dış dünyada (ör. eski ekranlarda TaskRepository doğrudan) bir değişiklik
  /// olduysa store'u tazelemek için çağrılır.
  /// Bir grubun yerel kopyalarını siler — **outbox'a hiçbir şey yazmadan**
  /// (Y4d).
  ///
  /// Gruptan çıkan kullanıcının cihazında o grubun işleri yoksa kalırdı:
  /// artımlı çekim yalnız ekler ve sunucu, ayrılan üyeye o satırları artık
  /// göndermiyor ama mezar taşı da yollamıyor — satır silinmedi, görünmez
  /// oldu.
  ///
  /// Silmenin mutasyon üretmemesi bu işin **can alıcı** yeri. Üretseydi
  /// hikâye şu olurdu: "gruptan çıktım, kendi kopyamı sildim, karşı tarafta da
  /// silindi." Sunucudaki satır grubun ve orada kalmalı; burada olan bir
  /// senkron değil, görüş alanının daralması.
  void purgeGroup(String groupId) {
    final before = TaskRepository.all.length + _notes.length + _habits.length;
    TaskRepository.all.removeWhere((t) => t.groupId == groupId);
    _notes.removeWhere((n) => n.groupId == groupId);
    _habits.removeWhere((h) => h.groupId == groupId);
    final after = TaskRepository.all.length + _notes.length + _habits.length;
    if (after != before) _touched();
  }

  void refresh() => _touched();

  void _touched() {
    _schedulePersist();
    notifyListeners();
  }

  @override
  void dispose() {
    _persistDebounce?.cancel();
    super.dispose();
  }

  // --- Serileştirme ----------------------------------------------------------

  Map<String, dynamic> toJson() => {
    'schemaVersion': AppConfig.kSchemaVersion,
    'savedAt': DateTime.now().toIso8601String(),
    'nodes': [
      for (final t in TaskRepository.all) t.toJson(),
      for (final n in _notes) n.toJson(),
    ],
    'habits': [for (final h in _habits) h.toJson()],
    'agendaPages': [for (final p in _agendaPages.values) p.toJson()],
    'categories': [
      for (final c in AppData.categories)
        {
          'name': c.name,
          'colorHex': colorToHex(c.color),
          if (c.customLabel != null) 'label': c.customLabel,
        },
    ],
  };

  /// Sunucudan gelen **artımlı** görüntüyü yerel duruma birleştirir (Y1).
  ///
  /// [loadJson]'dan farkı yıkmaması: burada gelen her kayıt için ayrı bir karar
  /// veriliyor. Hakem yine **son yazan kazanır** ve ölçü yine `updatedAt` —
  /// sunucudaki `apply_mutations`'ın kullandığının **birebir aynısı**. Aynı
  /// kuralı iki yerde yazmak tekrar değil zorunluluk: sunucu yazarken, istemci
  /// okurken karar veriyor. Farklı kurallar kullansalardı iki cihaz farklı
  /// sonuca varırdı.
  ///
  /// `deletedIds` mezar taşlarını taşır. Onlar olmadan silme aktarılamaz:
  /// artımlı çekimde "gelmedi" ile "silindi" ayırt edilemez (B3).
  ///
  /// Bu metot **mutasyon üretmez**. Ürettiği anda sunucudan gelen her kayıt
  /// kuyruğa girip geri gönderilirdi — sonsuz bir eko.
  void mergeJson(Map<String, dynamic> j) {
    var changed = false;

    for (final raw in (j['nodes'] as List? ?? const [])) {
      final m = (raw as Map).cast<String, dynamic>();
      if (m['kind'] == 'note') {
        final incoming = Note.fromJson(m);
        final i = _notes.indexWhere((n) => n.id == incoming.id);
        if (i == -1) {
          _notes.add(incoming);
          changed = true;
        } else if (incoming.updatedAt.isAfter(_notes[i].updatedAt)) {
          _notes[i] = incoming;
          changed = true;
        }
      } else {
        final incoming = Task.fromJson(m);
        final i = TaskRepository.all.indexWhere((t) => t.id == incoming.id);
        if (i == -1) {
          TaskRepository.all.add(incoming);
          changed = true;
        } else if (incoming.updatedAt.isAfter(
          TaskRepository.all[i].updatedAt,
        )) {
          TaskRepository.all[i] = incoming;
          changed = true;
        }
      }
    }

    for (final raw in (j['habits'] as List? ?? const [])) {
      final incoming = Habit.fromJson((raw as Map).cast<String, dynamic>());
      final i = _habits.indexWhere((h) => h.id == incoming.id);
      if (i == -1) {
        _habits.add(incoming);
        changed = true;
      } else if (incoming.updatedAt.isAfter(_habits[i].updatedAt)) {
        _habits[i] = incoming;
        changed = true;
      }
    }

    for (final raw in (j['deletedIds'] as List? ?? const [])) {
      final id = raw as String;
      final before = TaskRepository.all.length + _notes.length + _habits.length;
      TaskRepository.all.removeWhere((t) => t.id == id);
      _notes.removeWhere((n) => n.id == id);
      _habits.removeWhere((h) => h.id == id);
      if (TaskRepository.all.length + _notes.length + _habits.length !=
          before) {
        changed = true;
      }
    }

    // Kategoriler bütün olarak geliyor (Y1d) — kimlikleri adları olduğu için
    // tek tek birleştirilemez.
    final categories = j['categories'] as List?;
    if (categories != null && categories.isNotEmpty) {
      AppData.categories = mergeWithPresets([
        for (final raw in categories)
          TaskCategory(
            ((raw as Map)['name'] as String?) ?? 'Diğer',
            colorFromHex(raw['colorHex'] as String?),
            customLabel: raw['label'] as String?,
          ),
      ]);
      changed = true;
    }

    // Hiçbir şey değişmediyse ekranı yeniden çizmenin ve diske yazmanın anlamı
    // yok: artımlı çekim sık koşuyor ve turların çoğu boş dönüyor.
    if (changed) _touched();
  }

  void loadJson(Map<String, dynamic> j) {
    TaskRepository.all.clear();
    _notes.clear();
    _habits.clear();
    _agendaPages.clear();
    for (final raw in (j['nodes'] as List? ?? const [])) {
      final m = (raw as Map).cast<String, dynamic>();
      if (m['kind'] == 'note') {
        _notes.add(Note.fromJson(m));
      } else {
        TaskRepository.all.add(Task.fromJson(m));
      }
    }
    for (final raw in (j['habits'] as List? ?? const [])) {
      _habits.add(Habit.fromJson((raw as Map).cast<String, dynamic>()));
    }
    // Eski anlık görüntülerde bu alan hiç yok; `?? const []` onları da
    // okunabilir kılıyor — ajanda öncesi bir kayıt açıldığında sayfalar
    // boş başlar, uygulama patlamaz.
    for (final raw in (j['agendaPages'] as List? ?? const [])) {
      final page = AgendaPage.fromJson((raw as Map).cast<String, dynamic>());
      _agendaPages[page.key] = page;
    }

    final categories = j['categories'] as List?;
    if (categories != null && categories.isNotEmpty) {
      AppData.categories = mergeWithPresets([
        for (final raw in categories)
          TaskCategory(
            ((raw as Map)['name'] as String?) ?? 'Diğer',
            colorFromHex(raw['colorHex'] as String?),
            customLabel: raw['label'] as String?,
          ),
      ]);
    }
    _touched();
  }
}

// --- Riverpod provider'ları --------------------------------------------------

/// Merkezi store. Ekranlar `ref.watch(appStoreProvider)` ile izler; her
/// `notifyListeners` bağımlı widget'ları yeniden çizer.
///
/// Telemetri buradan enjekte edilir: testlerde [telemetryProvider] override
/// edilmediği için store sessiz kalır.
final appStoreProvider = ChangeNotifierProvider<AppStore>((ref) {
  final store = AppStore(telemetry: ref.watch(telemetryProvider));
  // `listen`, `watch` değil: bağlam değişince deponun kendisi yeniden
  // kurulsaydı bellekteki bütün takvim gider ve diskten yeniden hidrasyon
  // gerekirdi. Değişen şey yalnız yeni kayıtların varsayılan bağlamı.
  ref.listen<String?>(
    activeGroupIdProvider,
    (_, next) => store.activeGroupId = next,
    fireImmediately: true,
  );
  return store;
});

/// Bağlam süzgeci (Y4b).
///
/// Kişisel bağlamda `groupId == null` olanlar, grup bağlamında yalnız o
/// grubunkiler. Süzgeç burada, provider katmanında duruyor: widget'ların
/// içinde olsaydı her ekran kendi kuralını yazar ve biri unutulduğunda o ekran
/// sessizce başka bir bağlamın işlerini gösterirdi.
List<T> _inContext<T>(
  List<T> items,
  String? activeGroupId,
  String? Function(T) groupOf,
) {
  if (activeGroupId == '*all*') return items;
  return [
    for (final item in items)
      if (groupOf(item) == activeGroupId) item,
  ];
}

/// Belirli bir günün görevleri (saat sırasına göre). Takvim/gün ekranları için.
final tasksForDateProvider = Provider.family<List<Task>, DateTime>((ref, day) {
  return _inContext(
    ref.watch(appStoreProvider).tasksForDate(day),
    ref.watch(activeGroupIdProvider),
    (t) => t.groupId,
  );
});

/// Bir haftanın 7 günlük görev matrisi (haftalık ızgara).
final tasksForWeekProvider = Provider.family<List<List<Task>>, DateTime>((
  ref,
  monday,
) {
  final active = ref.watch(activeGroupIdProvider);
  return [
    for (final day in ref.watch(appStoreProvider).tasksForWeek(monday))
      _inContext(day, active, (t) => t.groupId),
  ];
});

/// Havuzda bekleyen işler ("Kenarda Bekleyenler"), en eski önce.
///
/// Sıralama bilinçli: havuzun asıl riski çöp kutusuna dönmesi. En uzun
/// bekleyen üstte durursa unutulmuş iş göze çarpar; en yeni üstte olsaydı
/// eskiler listenin dibinde sessizce yaşlanırdı.
final poolProvider = Provider<List<Task>>((ref) {
  final active = ref.watch(activeGroupIdProvider);
  return ref
      .watch(appStoreProvider)
      .tasks
      .where((t) => t.inPool && (active == '*all*' || t.groupId == active))
      .toList()
    ..sort((a, b) => a.updatedAt.compareTo(b.updatedAt));
});

/// Rutin olmayan tek günlük işler (Yapılacaklar ekranı).
///
/// Havuzdakiler **burada kalır.** Havuz "takvimden çekildi" demek, "yok oldu"
/// değil; Yapılacaklar bir takvim görünümü değil, işlerin düz listesi. Havuza
/// atılan bir iş buradan da düşseydi, paneli açmayan biri onu hiçbir yerde
/// bulamazdı — kaybolan iş, kaybolan güven demek.
///
/// **Geçmiş haftalarda bitenler gizlenir** (son-gün planı S1): liste bu
/// haftanın işine baksın. Silinmiyorlar — takvimde, yıllık görünümde ve
/// raporlarda yerindeler. Bitmemiş eski iş ise görünmeye devam ediyor: o
/// gecikmiş bir iş, saklanırsa unutulur.
final todosProvider = Provider<List<Task>>((ref) {
  final active = ref.watch(activeGroupIdProvider);
  final weekStart = mondayOf(DateTime.now());
  final list =
      ref
          .watch(appStoreProvider)
          .tasks
          .where(
            (t) =>
                !t.isRoutine &&
                (active == '*all*' || t.groupId == active) &&
                !isFinishedBefore(t, weekStart),
          )
          .toList()
        ..sort((a, b) {
          final byDate = a.date.compareTo(b.date);
          return byDate != 0 ? byDate : Task.compare(a, b);
        });
  return list;
});

/// Tek günlük iş [weekStart]'tan önceki bir günde mi bitti? Yapılacaklar
/// listesinden düşecek işlerin tanımı — ayrı durmasının sebebi test edilmesi.
bool isFinishedBefore(Task task, DateTime weekStart) =>
    !task.inPool &&
    task.isDoneOn(task.date) &&
    Task.dayKey(task.date).isBefore(Task.dayKey(weekStart));

/// Tekrar eden işler (Rutinler ekranı).
final routinesProvider = Provider<List<Task>>((ref) {
  final active = ref.watch(activeGroupIdProvider);
  return ref
      .watch(appStoreProvider)
      .tasks
      .where(
        (t) =>
            t.isRoutine &&
            !t.special &&
            (active == '*all*' || t.groupId == active),
      )
      .toList()
    ..sort(Task.compare);
});

/// Bir günün ajanda yaprağı (A3).
///
/// Yazılmamış gün için boş sayfa döner; ekran "sayfa var mı" diye sormaz.
/// Grup bağlamına göre süzülmüyor — ajanda şimdilik kişisel (plan §9).
final agendaPageProvider = Provider.family<AgendaPage, DateTime>((ref, day) {
  return ref.watch(appStoreProvider).agendaPage(day);
});

/// Bir node'a gelen bağlantılar (backlink paneli).
final backlinksProvider = Provider.family<List<Node>, String>((ref, id) {
  return ref.watch(appStoreProvider).backlinkNodes(id);
});

/// Tüm notlar (bilgi bankası listesi), güncelleme tarihine göre yeni → eski.
/// Hedefler not olarak saklanıyor ama kendi ekranlarında; burada yoklar.
final notesProvider = Provider<List<Note>>((ref) {
  return _inContext(
    ref.watch(appStoreProvider).notes.where((n) => !n.isGoal).toList(),
    ref.watch(activeGroupIdProvider),
    (n) => n.groupId,
  )..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
});

/// Tüm alışkanlıklar (Alışkanlıklar ekranı).
final habitsProvider = Provider<List<Habit>>((ref) {
  return _inContext(
    ref.watch(appStoreProvider).habits,
    ref.watch(activeGroupIdProvider),
    (h) => h.groupId,
  );
});

/// Hedefler (H1), oluşturulma sırasına göre: eski hedef üstte durur, yeni
/// eklenen listenin sonuna gelir. Güncellemeye göre sıralansaydı her adım
/// eklemede kart yer değiştirirdi.
final goalsProvider = Provider<List<Note>>((ref) {
  return _inContext(
    ref.watch(appStoreProvider).notes.where((n) => n.isGoal).toList(),
    ref.watch(activeGroupIdProvider),
    (n) => n.groupId,
  )..sort((a, b) => a.createdAt.compareTo(b.createdAt));
});
