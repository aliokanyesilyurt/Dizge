import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback, LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/assistant_controller.dart';
import '../core/day_rescue.dart';
import '../core/energy_filter_controller.dart';
import '../core/features.dart';
import '../core/grid_density_controller.dart';
import '../core/holidays.dart';
import '../core/member_calendar.dart';
import '../core/navigation_controller.dart';
import '../core/overlap.dart';
import '../core/pool_labels.dart';
import '../core/pool_panel_controller.dart';
import '../core/proposals.dart';
import '../core/screen_shape.dart';
import '../core/special_days.dart';
import '../core/task_selection.dart';
import '../core/telemetry.dart';
import '../core/time_grid.dart';
import '../data/app_store.dart';
import '../models/task.dart';
import '../models/task_proposal.dart';
import '../theme.dart';
import '../widgets/assistant_sheet.dart';
import '../widgets/cancel_action.dart';
import '../widgets/ink_layer.dart' show inkModeProvider;
import '../widgets/ink_targets.dart';
import '../widgets/page_swipe.dart';
import '../widgets/proposal_sheets.dart';
import '../widgets/quick_add_sheet.dart';
import '../widgets/selection/selection_bar.dart';
import '../widgets/selection/selection_scope.dart';
import '../widgets/task_editor_sheet.dart';
import '../widgets/undo_toast.dart';
import '../widgets/week_grid/interaction.dart';
import '../widgets/week_grid/split_sheets.dart';
import '../widgets/week_time_grid.dart';
import 'week/daily_habit_strip.dart';
import 'week/day_headers.dart';
import 'week/pool_panel.dart';
import 'week/untimed_row.dart';
import 'week/week_chrome.dart';
import 'week/week_header_bar.dart';

/// Haftalık görünüm — uygulamanın ana ekranı.
///
/// Google Takvim'in hafta modelini izler: dikeyde saatler, yatayda günler,
/// işler zaman blokları. Farkı, kromun tamamen sakinleştirilmiş olması.
///
/// Yapı — üstten alta:
///   1. Başlık: tarih aralığı, hafta gezinme, yoğunluk düğmesi
///   2. Gün başlıkları (yükseltilmiş "chrome" katmanı, dikeyde sabit)
///   3. "Saatsiz" satırı: saati olmayan işler (Google'daki tüm gün satırı)
///   4. Kaydırılabilir zaman ızgarası ([WeekTimeGrid])
///
/// 2–3 tek bir yüzeyde toplanır ve ızgaranın üzerine hafif bir gölge düşürür;
/// böylece kaydırılan içerik başlığın *altına* giriyor hissi oluşur.
///
/// Haftalar arası geçiş [PageView] ile; sağa/sola kaydırma ya da ok tuşları.
class WeekViewScreen extends ConsumerStatefulWidget {
  const WeekViewScreen({super.key});

  @override
  ConsumerState<WeekViewScreen> createState() => _WeekViewScreenState();
}

class _WeekViewScreenState extends ConsumerState<WeekViewScreen> {
  /// Sayfa indeksini tarihe bağlayan sabit nokta: uygulamanın açıldığı haftanın
  /// pazartesisi [_anchorPage]'e denk gelir. Böylece geçmişe de geleceğe de
  /// sınırsız kaydırılabilir.
  static const int _anchorPage = 10000;

  late final DateTime _anchorMonday = mondayOf(DateTime.now());
  late final PageController _pages = PageController(initialPage: _anchorPage);

  /// Haftalar arası geçerken dikey konum korunsun diye paylaşılan kaydırma
  /// konumu (her sayfa kendi ScrollController'ını bundan besler).
  final ValueNotifier<double> _sharedScrollOffset = ValueNotifier(0);

  int _page = _anchorPage;

  int get visibleDays => MediaQuery.sizeOf(context).width < 800 ? 3 : 7;

  DateTime _getStartDate(int page, int vDays) {
    if (vDays == 7) {
      return _anchorMonday.add(Duration(days: 7 * (page - _anchorPage)));
    } else {
      final today = Task.dayKey(DateTime.now());
      return today.add(Duration(days: vDays * (page - _anchorPage)));
    }
  }

  DateTime get _startDate => _getStartDate(_page, visibleDays);

  @override
  void initState() {
    super.initState();
    // Sayfa kayarken parmak dursa da altındaki gün değişiyor.
    _pages.addListener(_carry.touch);
  }

  /// Ctrl + tıkla ya da kutu çizerek seçilen işler (çoklu seçim planı).
  /// Hafta değişince bırakılır.
  final TaskSelection _selection = TaskSelection();

  @override
  void dispose() {
    _edgeTimer?.cancel();
    _selection.dispose();
    _carry.dispose();
    _pages.dispose();
    _sharedScrollOffset.dispose();
    _poolHover.dispose();
    super.dispose();
  }

  /// Bu genişliğin altında havuz sütunu takvimi yutar; orada panel bir açılır
  /// katmana iniyor, ekranda yalnız ince şerit kalıyor.
  static const double _poolColumnMinWidth = 900;

  static const _weekDays = ['PZT', 'SAL', 'ÇAR', 'PER', 'CUM', 'CMT', 'PAZ'];
  static const _months = [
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

  void _goToPage(int page, {String reason = 'arrow'}) {
    _pages.animateToPage(page, duration: Motion.slow, curve: Motion.curve);
    ref
        .read(telemetryProvider)
        .capture(
          Ev.weekChanged,
          props: {'delta': page - _page, 'reason': reason},
        );
  }

  void _shift(int amount) => _goToPage(_page + amount);

  void _goToToday() {
    if (_page == _anchorPage) return;
    _goToPage(_anchorPage, reason: 'today');
  }

  String _rangeLabel(DateTime start, int vDays) {
    final end = start.add(Duration(days: vDays - 1));
    // Alçak ekranda kısa biçim, "5–11 Eki": uzun biçim yazısı düşmüş
    // düğmelerle bile "5 – 11 Ekim 2…" diye kesiliyordu (plan K3). Yıl
    // düşüyor; ızgaranın hangi yıl olduğu kimse için soru değil.
    if (isShortScreen(context)) {
      String m(DateTime d) => _months[d.month - 1].substring(0, 3);
      if (start.day == end.day) return '${start.day} ${m(start)}';
      return start.month == end.month
          ? '${start.day}–${end.day} ${m(end)}'
          : '${start.day} ${m(start)}–${end.day} ${m(end)}';
    }
    final a = '${start.day} ${_months[start.month - 1]}';
    if (start.month == end.month && start.day != end.day) {
      return '${start.day} – ${end.day} ${_months[end.month - 1]} ${end.year}';
    }
    if (start.day == end.day) {
      return '$a ${start.year}';
    }
    return '$a – ${end.day} ${_months[end.month - 1]} ${end.year}';
  }

  // --- Etkileşimler ----------------------------------------------------------

  Future<void> _openEditor(DateTime day, {Task? existing, bool copy = false}) =>
      showTaskEditor(context, date: day, existing: existing, copy: copy);

  Future<void> _quickAdd(DateTime day, double? hour) =>
      showQuickAdd(context, date: day, startHour: hour);

  void _move(Task task, DateTime toDay, double newStartHour) {
    final undo = _snapshot(task);
    ref
        .read(appStoreProvider)
        .moveTask(task, toDay: toDay, newStartHour: newStartHour);
    _offerUndo('İş taşındı', undo);
  }

  /// Seçili bloklardan biri sürüklendi (S4): seçimin hepsi tutulan işle
  /// aynı farkla kayar.
  void _moveGroup(Task anchor, DateTime fromDay, DateTime toDay, double hour) {
    final dayDelta =
        (Task.dayKey(toDay).difference(Task.dayKey(fromDay)).inHours / 24)
            .round();
    shiftSelection(
      context,
      ref.read(appStoreProvider),
      _selection,
      dayDelta: dayDelta,
      hourDelta: hour - (anchor.startHour ?? 0),
    );
  }

  /// Taşınan blok seçimin parçası mı ve seçimde başkaları da var mı.
  bool _isGroup(Task task, DateTime? day) =>
      day != null && _selection.length > 1 && _selection.contains(task, day);

  void _resize(Task task, double duration) {
    final undo = _snapshot(task);
    ref.read(appStoreProvider).resizeTask(task, duration);
    _offerUndo('Süre değişti', undo);
  }

  /// "İşi böl": kartı aç, seçilirse böl.
  Future<void> _split(Task task, DateTime day, double hour) async {
    final choice = await showSplitSheet(context, task: task, hour: hour);
    if (choice == null || !mounted) return;
    final undo = _snapshot(task);
    final ok = ref
        .read(appStoreProvider)
        .splitTask(task, choice.hour, choice.length, keepEnd: choice.keepEnd);
    if (ok) _offerUndo('İş bölündü', undo);
  }

  /// Aradaki boşluğa dokunuldu: uzat, kısalt, birleştir.
  void _tapGap(Task task, DateTime day, int index) {
    final store = ref.read(appStoreProvider);
    showGapSheet(
      context,
      task: task,
      index: index,
      onResize: (length) => store.resizeTaskGap(task, index, length),
      onMerge: () {
        final undo = _snapshot(task);
        if (store.mergeTaskGap(task, index)) _offerUndo('Birleştirildi', undo);
      },
    );
  }

  Future<void> _delete(Task task, DateTime day) async {
    final store = ref.read(appStoreProvider);
    if (!task.isRoutine) {
      store.removeTask(task);
      _offerUndo('İş silindi', () => store.restoreTask(task));
      return;
    }

    final title = task.title.isEmpty ? 'Rutin' : task.title;
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rutini sil'),
        content: Text('"$title" bir rutin. Nasıl silmek istersiniz?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Vazgeç'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'day'),
            child: const Text('Sadece bu gün'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'week'),
            child: const Text('Sadece bu hafta'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'all'),
            child: Text(
              'Tüm tekrarlar',
              style: TextStyle(color: ctx.colors.danger),
            ),
          ),
        ],
      ),
    );

    if (!mounted || choice == null) return;

    if (choice == 'day') {
      store.excludeRoutineOn(task, day, true);
      _offerUndo(
        '$title bu günden silindi',
        () => store.excludeRoutineOn(task, day, false),
      );
    } else if (choice == 'week') {
      store.excludeRoutineForWeek(task, day, true);
      _offerUndo(
        '$title bu haftadan silindi',
        () => store.excludeRoutineForWeek(task, day, false),
      );
    } else if (choice == 'all') {
      store.removeTask(task);
      _offerUndo('Rutin silindi', () => store.restoreTask(task));
    }
  }

  void _deleteWeek(Task task, DateTime day) {
    final store = ref.read(appStoreProvider);
    store.excludeRoutineForWeek(task, day, true);
    final title = task.title.isEmpty ? 'Rutin' : task.title;
    _offerUndo(
      '$title bu haftadan silindi',
      () => store.excludeRoutineForWeek(task, day, false),
    );
  }

  Future<void> _duplicate(Task task, DateTime day) async {
    final copy = task.duplicateTo(day);
    ref.read(appStoreProvider).addTask(copy);
    // Kopya doğrudan düzenleyiciye açılıyor: birebir aynı iki blok yan yana
    // durursa hangisinin kopya olduğu anlaşılmaz.
    await _openEditor(day, existing: copy, copy: true);
  }

  /// Bir görevin ızgarada değişebilen alanlarının anlık kopyası; geri çağrıldığında
  /// eski hâli yerine koyar.
  ///
  /// Neden tam bir "undo yığını" değil: geri alma tek adımlık ve bildirim
  /// süresince yaşıyor. Kalıcı bir geçmiş, senkron kaydıyla birlikte tasarlanması
  /// gereken ayrı bir iş.
  VoidCallback _snapshot(Task task) {
    final date = task.date;
    final startHour = task.startHour;
    final duration = task.durationHours;
    final repeat = task.repeat;
    final gaps = [...task.gaps];

    return () {
      task
        ..date = date
        ..startHour = startHour
        ..durationHours = duration
        ..repeat = repeat
        ..gaps = gaps;
      ref.read(appStoreProvider).updateTask(task);
    };
  }

  // --- Havuz ------------------------------------------------------------------

  /// Panelin ekrandaki yeri. Izgara paneli tanımıyor; yalnız "bu nokta benim
  /// dışımda mı" diye soruyor, cevabı burası veriyor.
  final GlobalKey _poolKey = GlobalKey();

  /// Sürüklenen blok panelin üstünde mi — panel bunu dinleyip vurgulanıyor.
  final ValueNotifier<bool> _poolHover = ValueNotifier(false);

  bool _isOverPool(Offset globalPosition) {
    final box = _poolKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return false;
    final local = box.globalToLocal(globalPosition);
    return local.dx >= 0 &&
        local.dy >= 0 &&
        local.dx <= box.size.width &&
        local.dy <= box.size.height;
  }

  // --- Kenarda sayfa çevirme (kenar planı K1) ---------------------------------

  /// Tutulan blok; sayfa çevrilince ızgaradan buraya geçer.
  final DragCarry _carry = DragCarry();

  /// Sayfaların ekrandaki yeri — kenar şeritleri buna göre ölçülür.
  final GlobalKey _pagesKey = GlobalKey();

  /// Kenar şeridinin genişliği. Solda saat sütunu da şeride dahil: parmağı
  /// saatlerin üstüne götürmek "geriye" demenin en doğal yolu.
  static const double _edgeBand = 28;

  /// Kenarda bu kadar beklenince sayfa döner; beklemeye devam edilirse her
  /// [_edgeRepeat]'te bir daha. Geçerken kenara değen parmak sayfa çevirmesin.
  static const _edgeHold = Duration(milliseconds: 500);
  static const _edgeRepeat = Duration(milliseconds: 900);

  Timer? _edgeTimer;
  int _edgeDir = 0;

  void _onCarryMove(PointerMoveEvent event) {
    if (!_carry.active) return;
    final overPool = _isOverPool(event.position);
    // Sayfa çevrilmeden önce havuz vurgusunu ızgara yönetiyor.
    if (_carry.carried && overPool != _carry.overPool) {
      HapticFeedback.selectionClick();
      _poolHover.value = overPool;
    }
    _carry.overPool = overPool;
    _carry.move(event.position);
    _setEdge(overPool ? 0 : _edgeAt(event.position));
  }

  /// Nokta sol (-1) ya da sağ (1) kenar şeridinde mi; değilse 0.
  int _edgeAt(Offset global) {
    final box = _pagesKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return 0;
    final local = box.globalToLocal(global);
    final size = box.size;
    if (local.dy < 0 || local.dy > size.height) return 0;
    if (local.dx >= 0 && local.dx < kTimeGutterWidth + _edgeBand) return -1;
    if (local.dx <= size.width && local.dx > size.width - _edgeBand) return 1;
    return 0;
  }

  void _setEdge(int dir) {
    if (dir == _edgeDir) return;
    _edgeDir = dir;
    _edgeTimer?.cancel();
    _edgeTimer = dir == 0 ? null : Timer(_edgeHold, _flipAtEdge);
  }

  void _flipAtEdge() {
    if (!mounted || !_carry.active || _edgeDir == 0) return;
    HapticFeedback.mediumImpact();
    final current = (_pages.page ?? _page.toDouble()).round();
    _goToPage(current + _edgeDir, reason: 'drag_edge');
    _carry.carry();
    _edgeTimer = Timer(_edgeRepeat, _flipAtEdge);
  }

  /// Parmak kalktı. Sayfa hiç çevrilmediyse bırakmayı ızgara kendisi yapar.
  void _finishCarry({required bool drop}) {
    _setEdge(0);
    if (!_carry.carried) return;
    final task = _carry.task!;
    final (day, hour, overPool) = (_carry.day, _carry.hour, _carry.overPool);
    final source = _carry.sourceDay;
    final unmoved = day == source && hour == _carry.sourceHour;
    final group = _isGroup(task, source);
    _poolHover.value = false;
    _carry.end();
    if (!drop) return;
    // Havuz rutin kabul etmez (bkz. ızgaradaki bırakma).
    if (overPool) {
      if (group) {
        cancelSelection(
          context,
          ref.read(appStoreProvider),
          _selection,
          toggle: false,
        );
      } else if (!task.isRoutine) {
        _moveToPool(task);
      }
      return;
    }
    if (day == null || hour == null || unmoved) return;
    if (group) return _moveGroup(task, source!, day, hour);
    _move(task, day, hour);
  }

  void _moveToPool(Task task) {
    final store = ref.read(appStoreProvider);
    final day = task.date;
    store.moveToPool(task);
    _offerUndo(kMovedToPool, () => store.pullFromPool(task, toDay: day));
  }

  void _pullFromPool(Task task, DateTime day, double hour) {
    final store = ref.read(appStoreProvider);
    if (store.taskById(task.id) == null) {
      _placeHabitDraft(task, day, hour);
      return;
    }
    if (task.inPool) {
      store.pullFromPool(task, toDay: day, startHour: hour);
      _offerUndo('Takvime kondu', () => store.moveToPool(task));
    } else {
      final oldDate = task.date;
      final oldStart = task.startHour;
      final copy = task.copy();
      copy.date = Task.dayKey(day);
      if (copy.durationHours == 0) copy.durationHours = 1.0;
      copy.startHour = clampStartWithin(hour, copy.durationHours);
      store.updateTask(copy);
      _offerUndo('Saat eklendi', () {
        final restore = copy.copy();
        restore.date = oldDate;
        restore.startHour = oldStart;
        store.updateTask(restore);
      });
    }
  }

  /// Gün başlığına ya da saatsiz şeride bir iş bırakıldı: iş o güne **saatsiz**
  /// iner (plan H5). Havuzdan gelen de, başka günün saatsiz işi de.
  void _dropOnDay(Task task, DateTime day) {
    final store = ref.read(appStoreProvider);
    if (store.taskById(task.id) == null) {
      _placeHabitDraft(task, day, null);
      return;
    }
    final oldStart = task.startHour;
    if (task.inPool) {
      store.pullFromPool(task, toDay: day, untimed: true);
      _offerUndo('Güne kondu', () {
        // Saat havuza geri dönerken korunmalı: "geri koy" ona yaslanıyor.
        task.startHour = oldStart;
        store.moveToPool(task);
      });
      return;
    }
    // Seçili saatsiz iş sürüklendi: seçimin hepsi aynı gün farkıyla kayar,
    // saatler olduğu gibi kalır (saatli olanların saatini silmek yıkıcı olurdu).
    if (!task.isRoutine && !task.scheduled && _isGroup(task, task.date)) {
      final delta =
          (Task.dayKey(day).difference(Task.dayKey(task.date)).inHours / 24)
              .round();
      if (delta == 0) return;
      shiftSelection(context, store, _selection, dayDelta: delta, hourDelta: 0);
      return;
    }
    final undo = _snapshot(task);
    store.moveTaskToDay(task, day, clearTime: true);
    _offerUndo('İş taşındı', undo);
  }

  /// Alışkanlık şeridinden sürüklenen taslak (H5): depoda yok, ilk kez yazılır.
  /// Aynı alışkanlıktan haftaya birden çok iş konabilir; hiçbiri ötekini bozmaz.
  void _placeHabitDraft(Task draft, DateTime day, double? hour) {
    final store = ref.read(appStoreProvider);
    store.placeHabitDraft(draft, day, startHour: hour);
    _offerUndo('Haftaya kondu', () => store.removeTask(draft));
  }

  /// Panelden "takvime geri koy": gün seçilmediği için iş eski gününe döner.
  void _restoreFromPool(Task task) {
    final store = ref.read(appStoreProvider);
    store.pullFromPool(task);
    _offerUndo('Takvime kondu', () => store.moveToPool(task));
  }

  // --- "Günü kurtar" ----------------------------------------------------------

  /// Bugünün kurtarma planı (plan §6'nın sözleşmesi [planDayRescue]'da).
  ///
  /// Her build'de yeniden hesaplanıyor — bilinçli: kapsam "şu andan sonrası"
  /// olduğu için gün ilerledikçe daralır, düğmedeki sayı da onunla küçülmeli.
  /// Önbelleğe alınsaydı sabah açılan uygulamada akşam hâlâ sabahki sayı
  /// yazardı.
  DayRescuePlan _rescuePlan(AppStore store, DateTime today) => planDayRescue(
    ref.read(tasksForDateProvider(today)),
    day: today,
    afterHour: hourOf(DateTime.now()),
  );

  Future<void> _rescueDay(AppStore store, DateTime today) async {
    final plan = _rescuePlan(store, today);
    if (plan.isEmpty) return;

    // Beş ve üzeri: önce özet. Altında doğrudan uygulanır — iki işi kenara
    // almak için onay istemek düğmeyi iki tıklık bir işe çevirir ve "hızlı
    // kaçış" olma sebebini siler. Geri alma her iki hâlde de var.
    if (plan.total >= 5) {
      final ok = await _confirmRescue(plan);
      if (!ok || !mounted) return;
    }

    store.applyDayRescue(plan);
    _offerUndo(
      plan.describe(),
      () => store.undoDayRescue(plan),
      // Tek işlik bir geri almadan uzun: burada kımıldayan sekiz iş var,
      // kullanıcının ekranı taraması zaman alıyor.
      duration: const Duration(seconds: 10),
    );
  }

  /// Kalabalık kurtarmalarda önce ne olacağını gösterir.
  ///
  /// Liste süs değil: "6 iş taşınacak" cümlesi hangi altı iş olduğunu
  /// söylemiyor ve kullanıcının güvenmesi için tam olarak o lazım.
  Future<bool> _confirmRescue(DayRescuePlan plan) async {
    const shown = 6;
    final all = [...plan.toPool, ...plan.toSkip];
    final rest = all.length - shown;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Günü kurtaralım mı?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Bugünün kalanından ${plan.total} iş çekilecek. '
              'Sabit işler, başlamış işler ve tamamladıkların yerinde kalıyor.',
            ),
            const SizedBox(height: S.md),
            for (final task in all.take(shown))
              Padding(
                padding: const EdgeInsets.only(bottom: S.xs),
                child: Row(
                  children: [
                    Icon(
                      task.isRoutine ? Ic.repeat : Ic.tray,
                      size: I.xs,
                      color: context.colors.inkFaint,
                    ),
                    const SizedBox(width: S.sm),
                    Expanded(
                      child: Text(
                        task.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            if (rest > 0)
              Padding(
                padding: const EdgeInsets.only(top: S.xs),
                child: Text(
                  've $rest tane daha',
                  style: TextStyle(
                    color: context.colors.inkFaint,
                    fontSize: T.caption,
                  ),
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Kurtar'),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  /// İşin bu gününü tamamlar / geri alır.
  ///
  /// Tek kapı: önizleme kartındaki kutu da sağ tık menüsündeki "Yaptım" da
  /// buraya geliyor. [slotHour] doluysa işaretlenen gün değil, gün içindeki
  /// o tekrar (Z6).
  void _toggleDone(Task task, DateTime day, double? slotHour) {
    final store = ref.read(appStoreProvider);
    if (slotHour != null) {
      store.setTaskSlotDone(
        task,
        day,
        slotHour,
        !task.isSlotDone(day, slotHour),
      );
    } else {
      store.setTaskDone(task, day, !task.isDoneOn(day));
    }
  }

  /// Önizleme kartından hızlı başlık değişimi.
  void _rename(Task task, String title) {
    final trimmed = title.trim();
    if (trimmed.isEmpty || trimmed == task.title) return;
    task.title = trimmed;
    ref.read(appStoreProvider).updateTask(task);
  }

  /// Önizleme kartından hızlı renk değişimi.
  void _recolor(Task task, Color color) {
    if (color.toARGB32() == task.color.toARGB32()) return;
    task.color = color;
    ref.read(appStoreProvider).updateTask(task);
  }

  /// "Bugün iptal" — rutinde günü atlar, tek günlük işte havuza alır.
  ///
  /// Eskiden burada yalnız rutinin atlaması vardı; tek günlük işin karşılığı
  /// ("Kenara al") ayrı bir menü satırıydı ve kullanıcı hangisinin geçerli
  /// olduğunu bilmek zorundaydı. Artık ayrımı [toggleCancelOn] içeride
  /// yapıyor (plan K3).
  void _cancelOn(Task task, DateTime day) =>
      toggleCancelOn(context, ref.read(appStoreProvider), task, day);

  /// Mutasyondan sonra "Geri al" bildirimi gösterir.
  ///
  /// Gövdesi [offerUndo]'ya taşındı: aynı bildirim artık aylık hücrede ve iki
  /// liste ekranında da çıkıyor (plan K3). Buradaki kısa ad yerinde kalıyor,
  /// çağrı yerleri `context`'i her seferinde tekrar yazmasın diye.
  void _offerUndo(
    String label,
    VoidCallback undo, {
    Duration duration = const Duration(seconds: 5),
  }) => offerUndo(context, label, undo, duration: duration);

  @override
  Widget build(BuildContext context) {
    // Store'u burada izliyoruz: alttaki sayfalar zaten bu build'in çocuğu,
    // her mutasyonda tüm hafta yeniden hesaplanır.
    final store = ref.watch(appStoreProvider);
    final today = Task.dayKey(DateTime.now());
    final c = context.colors;

    // Yoğunluk artık ekranın kendi durumu değil: diske yazılan bir tercih.
    final density = ref.watch(gridDensityProvider);
    final metrics = GridMetrics(hourHeight: density.hourHeight);

    // "Bugün enerjim": ızgara bunun üstündeki eforları soluklaştırır.
    final energy = ref.watch(energyFilterProvider);

    // Sol/sağ ok hafta değiştirir. Buradaki `Shortcuts`, odağa uygulamanın
    // kendi varsayılan ok tuşu kısayollarından (yön tabanlı odak gezinme) daha
    // yakın olduğu için o kazanır. Düzenleyici/hızlı ekleme ayrı bir rota
    // olduğundan metin alanlarındaki ok tuşları buraya hiç ulaşmaz.
    // Başka yerden silinen, havuza giden ya da günü değişen iş seçimde
    // kalmasın.
    if (_selection.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _selection.prune(
          (t, day) =>
              store.taskById(t.id) != null && !t.inPool && t.occursOn(day),
        );
      });
    }

    final screen = Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.arrowLeft): _ShiftWeekIntent(-1),
        SingleActivator(LogicalKeyboardKey.arrowRight): _ShiftWeekIntent(1),
      },
      child: Actions(
        actions: {
          _ShiftWeekIntent: CallbackAction<_ShiftWeekIntent>(
            onInvoke: (intent) {
              _shift(intent.weeks);
              return null;
            },
          ),
        },
        // Odak zincirine bir giriş noktası: `Shortcuts` yalnız odaklanmış
        // düğümün atalarında aranır, ekranda hiçbir şey odaklı değilse ok
        // tuşları buraya hiç ulaşmazdı.
        child: Focus(
          autofocus: true,
          child: Scaffold(
            backgroundColor: c.bg,
            body: SafeArea(
              bottom: false,
              // Havuz paneli hafta sütununun *yanında*: sürükleyip bırakırken
              // takvim de panel de aynı anda görünmeli, yoksa "şu işi
              // perşembeye koyayım" hareketi iki adıma bölünür.
              child: Row(
                children: [
                  Expanded(
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: _weekColumn(
                            c,
                            store,
                            today,
                            density,
                            metrics,
                            energy,
                          ),
                        ),
                        Positioned(
                          left: S.lg,
                          right: S.lg,
                          bottom:
                              S.lg + MediaQuery.viewPaddingOf(context).bottom,
                          child: Center(child: SelectionBar(store: store)),
                        ),
                      ],
                    ),
                  ),
                  _poolSide(),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    return SelectionShortcuts(
      selection: _selection,
      store: store,
      selectAll: () => _visibleEntries(store),
      child: SelectionScope(
        selection: _selection,
        // Kalem modunda farenin sol tuşu yazıyor; kutu çizmek onunla yarışırdı.
        marquee: !ref.watch(inkModeProvider),
        child: screen,
      ),
    );
  }

  /// Görünen haftanın bütün işleri (Ctrl+A), grup süzgecinden geçmiş.
  List<SelectedTask> _visibleEntries(AppStore store) {
    final start = _startDate;
    final days = store.tasksForDays(start, visibleDays);
    final group = store.activeGroupId;
    return [
      for (var i = 0; i < days.length; i++)
        for (final t in days[i])
          if (group == '*all*' || t.groupId == group)
            (task: t, day: start.add(Duration(days: i))),
    ];
  }

  /// Ekranın havuz dışında kalan tarafı: başlık, tik şeridi, hafta sayfaları.
  Widget _weekColumn(
    AppPalette c,
    AppStore store,
    DateTime today,
    GridDensity density,
    GridMetrics metrics,
    Energy? energy,
  ) {
    return PageSwipe(
      // Başlık, alışkanlık şeridi ve havuz şeridi de hafta değiştirir (M4).
      onSwipe: (d) => _goToPage(_page + d, reason: 'swipe'),
      child: Column(
        children: [
          WeekHeaderBar(
            rangeLabel: _rangeLabel(_startDate, visibleDays),
            offsetLabel: _page == _anchorPage
                ? 'Bu hafta'
                : '${_weekOffsetLabel()} hafta',
            isCurrentWeek: _page == _anchorPage,
            density: density,
            energy: energy,
            onPrevious: () => _shift(-1),
            onNext: () => _shift(1),
            onToday: _goToToday,
            onDensityChanged: (next) =>
                ref.read(gridDensityProvider.notifier).set(next),
            onEnergyChanged: (next) =>
                ref.read(energyFilterProvider.notifier).set(next),
            onCreate: _createFromHeader,
            rescuableCount: _rescuePlan(store, today).total,
            onRescue: () => _rescueDay(store, today),
            freeTimeOn: _groupId(store) == null
                ? null
                : ref.watch(freeTimeVisibleProvider),
            onFreeTimeChanged: (on) =>
                ref.read(freeTimeVisibleProvider.notifier).state = on,
            isEmptyWeek: store
                .tasksForDays(_startDate, visibleDays)
                .every(
                  (day) =>
                      (store.activeGroupId == '*all*'
                              ? day
                              : day.where(
                                  (t) => t.groupId == store.activeGroupId,
                                ))
                          .isEmpty,
                ),
            isFirstRun: store.activeGroupId == '*all*'
                ? store.tasks.isEmpty
                : store.tasks
                      .where((t) => t.groupId == store.activeGroupId)
                      .isEmpty,
          ),
          // Şerit `PageView`'in dışında: hafta sayfaları kaysa da tik
          // her zaman bugüne yazılır (bkz. [DailyHabitStrip]). Alçak ekranda
          // yok: aynı tikler Ajanda'da ve Alışkanlıklar'da (plan K3).
          // Alışkanlıklar kapalıysa (Ö1) şerit de yok.
          if (!isShortScreen(context) &&
              ref.watch(featuresProvider).isOn(Feature.habits))
            DailyHabitStrip(
              habits: ref.watch(habitsProvider),
              day: today,
              onToggle: (habit) =>
                  store.toggleHabit(habit, today, source: 'week_strip'),
              draftOf: store.habitDraft,
            ),
          Expanded(
            // Parmağı ızgaradan bağımsız izleyen katman: sayfa çevrilince
            // tutulan bloğun ızgarası atılıyor ama bu katman yerinde kalıyor.
            child: Listener(
              onPointerMove: _onCarryMove,
              onPointerUp: (_) => _finishCarry(drop: true),
              onPointerCancel: (_) => _finishCarry(drop: false),
              child: PageView.builder(
                key: _pagesKey,
                controller: _pages,
                onPageChanged: (page) {
                  // Görünmeyen haftada kalan seçim, Delete'e basınca
                  // görünmeyen işleri silerdi.
                  _selection.clear();
                  setState(() => _page = page);
                  ref
                      .read(telemetryProvider)
                      .capture(
                        Ev.weekChanged,
                        props: {'delta': 0, 'reason': 'swipe'},
                      );
                },
                itemBuilder: (context, page) {
                  final startDay = _getStartDate(page, visibleDays);
                  final rawTasksByDay = store.tasksForDays(
                    startDay,
                    visibleDays,
                  );
                  final activeGroupId = store.activeGroupId;
                  final tasksByDay = [
                    for (final dayTasks in rawTasksByDay)
                      activeGroupId == '*all*'
                          ? dayTasks
                          : dayTasks
                                .where((t) => t.groupId == activeGroupId)
                                .toList(),
                  ];
                  // Başlıktaki simge ve ızgaradaki sütun tonu aynı listeden.
                  final marksByDay = [
                    for (var i = 0; i < visibleDays; i++)
                      dayMarksOn(
                        startDay.add(Duration(days: i)),
                        tasks: store.tasks,
                        holidays: ref.watch(holidaysProvider),
                      ),
                  ];
                  final currentLabels = [
                    for (var i = 0; i < visibleDays; i++)
                      _weekDays[(startDay.add(Duration(days: i)).weekday - 1) %
                          7],
                  ];

                  return Column(
                    children: [
                      // Gün başlıkları + saatsiz şeridi tek yükseltilmiş katman.
                      WeekChrome(
                        child: Column(
                          children: [
                            DayHeaderRow(
                              monday: startDay,
                              today: today,
                              labels: currentLabels,
                              tasksByDay: tasksByDay,
                              // Başlık günü açar; saatsiz ekleme günlüğün içinden.
                              onTapDay: (day) => ref
                                  .read(navigationProvider.notifier)
                                  .openDay(day),
                              onDropTask: _dropOnDay,
                              inkFor: (day) => inkUntimedDay(store, day),
                              dueByDay: [
                                for (var i = 0; i < visibleDays; i++)
                                  store.tasksDueOn(
                                    startDay.add(Duration(days: i)),
                                  ),
                              ],
                              marksByDay: marksByDay,
                            ),
                            UntimedRow(
                              habitProgressOf: store.habitProgressLabel,
                              monday: startDay,
                              tasksByDay: tasksByDay,
                              marksByDay: marksByDay,
                              energyLimit: energy,
                              onTapTask: (task, day) =>
                                  _openEditor(day, existing: task),
                              onToggle: (task, day) => store.setTaskDone(
                                task,
                                day,
                                !task.isDoneOn(day),
                              ),
                              onDropTask: _dropOnDay,
                              inkFor: (day) => inkUntimedDay(store, day),
                            ),
                          ],
                        ),
                      ),
                      // Izgara, sayfa zeminine değil kendi beyaz yaprağına
                      // çizilir: başlıkla birlikte tek bir yükseltilmiş yüzey.
                      Expanded(
                        child: ColoredBox(
                          color: c.surface,
                          child: Stack(
                            children: [
                              WeekTimeGrid(
                                // Sayfa değiştikçe yeni durum kurulsun ama aynı
                                // hafta için gereksiz yeniden kurulum olmasın.
                                key: ValueKey(
                                  'week-${startDay.toIso8601String()}',
                                ),
                                monday: startDay,
                                tasksByDay: tasksByDay,
                                metrics: metrics,
                                today: today,
                                scrollOffset: _sharedScrollOffset,
                                initialScrollHour: _sharedScrollOffset.value > 0
                                    ? null
                                    : _openingHour,
                                onTapTask: (task, day) =>
                                    _openEditor(day, existing: task),
                                onRename: _rename,
                                onColorChange: _recolor,
                                onTapEmpty: _quickAdd,
                                onInkAdd: inkTimedAdd(store),
                                onToggleDone: _toggleDone,
                                energyLimit: energy,
                                onMove: _move,
                                onResize: _resize,
                                onDuplicate: _duplicate,
                                onDelete: _delete,
                                onDeleteWeek: _deleteWeek,
                                onSplit: _split,
                                onTapGap: _tapGap,
                                isOverPool: _isOverPool,
                                onDropToPool: _moveToPool,
                                onCancel: _cancelOn,
                                onPullFromPool: _pullFromPool,
                                poolHover: _poolHover,
                                freeSlots: _freeSlots(
                                  store,
                                  startDay,
                                  visibleDays,
                                ),
                                proposals: _proposals(
                                  store,
                                  startDay,
                                  visibleDays,
                                ),
                                onTapProposal: (p) =>
                                    showProposalDecisionSheet(context, p),
                                drafts: _drafts(startDay, visibleDays),
                                draftClashes: _draftClashes(),
                                onTapDraft: () => showAssistantSheet(context),
                                habitProgressOf: store.habitProgressLabel,
                                carry: _carry,
                                onMoveGroup: _moveGroup,
                                onGroupToPool: () => cancelSelection(
                                  context,
                                  store,
                                  _selection,
                                  toggle: false,
                                ),
                              ),
                              // Boş hafta artık ızgaranın üstünde hiçbir şey
                              // çizmiyor (T2): bilgi başlık çubuğundaki bağlam
                              // satırında. Buradaki katmanın kalkması, havuzdan
                              // gelen bırakmanın ekranın tam ortasında kesilmesi
                              // sorununu da kökünden kaldırdı.
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          AssistantBar(onOpen: () => showAssistantSheet(context)),
          _poolDrawer(),
        ],
      ),
    );
    // Kayan düğme yok: başlıktaki "Yeni" ile aynı işi yapıyordu ve ekranda
    // iki birincil eylem, tasarım sözleşmesinin ihlali. Ayrıca sağ alt köşe
    // ızgaranın en kalabalık saatlerinin üstüne oturuyordu.
  }

  /// Etkin bağlam gerçek bir grupsa onun kimliği; kişisel ya da "hepsi"
  /// görünümünde null — orada "herkes" diye bir şey yok.
  String? _groupId(AppStore store) {
    final id = store.activeGroupId;
    return (id == null || id == '*all*') ? null : id;
  }

  /// Görünen günlerin ortak boşlukları (E2); anahtar kapalıysa null.
  ///
  /// Görünen aralık bir pazartesiden başlamayabilir (dar ekranda üç gün):
  /// her gün kendi haftasının hesabından okunur, iki hafta da önbellekli.
  List<List<FreeSlot>>? _freeSlots(
    AppStore store,
    DateTime startDay,
    int visibleDays,
  ) {
    final groupId = _groupId(store);
    if (groupId == null || !ref.watch(freeTimeVisibleProvider)) return null;
    return [
      for (var i = 0; i < visibleDays; i++)
        () {
          final day = startDay.add(Duration(days: i));
          final week = ref.watch(
            groupFreeTimeProvider((groupId: groupId, monday: mondayOf(day))),
          );
          final slots = week.valueOrNull?[day.weekday - 1] ?? const [];
          return [for (final s in slots) FreeSlot(i, s.start, s.end)];
        }(),
    ];
  }

  /// Bana yapılmış bekleyen öneriler, görünen günlere dağıtılmış (E3).
  ///
  /// Öneri kabul edilirse **kişisel** takvime girer; bu yüzden yalnız kişisel
  /// ve "Tüm İşler" bağlamında görünür. Bir grubun ortak takviminde durması,
  /// oraya gireceği izlenimini verirdi.
  List<List<TaskProposal>>? _proposals(
    AppStore store,
    DateTime startDay,
    int visibleDays,
  ) {
    final id = store.activeGroupId;
    if (id != null && id != '*all*') return null;
    final incoming = ref.watch(incomingProposalsProvider);
    if (incoming.isEmpty) return null;
    return [
      for (var i = 0; i < visibleDays; i++)
        [
          for (final p in incoming)
            if (p.task.occursOn(startDay.add(Duration(days: i)))) p,
        ],
    ];
  }

  /// Asistanın seçili taslakları, görünen günlere dağıtılmış. Saatsizler
  /// ızgarada yer bulamaz; onlar listede.
  List<List<Task>>? _drafts(DateTime startDay, int visibleDays) {
    final tasks = [
      for (final d in ref.watch(assistantProvider).selected) ...d.tasks,
    ];
    if (tasks.isEmpty) return null;
    return [
      for (var i = 0; i < visibleDays; i++)
        [
          for (final t in tasks)
            if (t.occursOn(startDay.add(Duration(days: i)))) t,
        ],
    ];
  }

  Set<String> _draftClashes() {
    final issues = ref.watch(assistantIssuesProvider);
    return {
      for (final d in ref.watch(assistantProvider).selected)
        if (issues[d.id]?.clash ?? false)
          for (final t in d.tasks) t.id,
    };
  }

  /// Havuz haftanın yanında mı (panel/ray), altında mı (şerit)?
  ///
  /// Alçak ekranda da yanında: yatay telefonda eksik olan yükseklik, genişlik
  /// ise fazla. Alttaki şerit orada ızgaradan 50 dp çalıyordu (plan K3).
  bool get _poolBeside =>
      isShortScreen(context) ||
      MediaQuery.sizeOf(context).width >= _poolColumnMinWidth;

  /// Ekranın sağ kenarı: geniş ekranda panel ya da şerit. Dar ekranda hiçbiri
  /// — orada kabuğun alt menüsünde Havuz sekmesi var (eşikler aynı: 900).
  Widget _poolSide() {
    final pooled = ref.watch(poolProvider);
    final open = ref.watch(poolPanelOpenProvider);
    final wide = _poolBeside;

    // Boş havuz da şeridini koruyor (plan H4): havuz artık işin doğduğu
    // yer, görünmezse ona yazmanın yolu da görünmez.
    if (!wide) return const SizedBox.shrink();

    return KeyedSubtree(
      key: _poolKey,
      child: open
          ? PoolPanel(
              tasks: pooled,
              onInk: inkPool(ref.read(appStoreProvider)),
              hover: _poolHover,
              habits: ref.watch(habitsProvider),
              onAddHabit: (habit) {
                final store = ref.read(appStoreProvider);
                final added = store.addHabitToPool(habit, count: 1);
                _offerUndo('${habit.title} havuza eklendi', () {
                  for (final t in added) {
                    store.removeTask(t);
                  }
                });
              },
              draftOf: ref.read(appStoreProvider).habitDraft,
              onCollapse: () =>
                  ref.read(poolPanelOpenProvider.notifier).set(false),
              onOpenTask: (task) => _openEditor(task.date, existing: task),
              onRestore: _restoreFromPool,
              onComplete: (task) =>
                  completeFromPool(context, ref.read(appStoreProvider), task),
              onAdd: (title) => ref.read(appStoreProvider).addToPool(title),
            )
          : PoolRail(
              count: pooled.length,
              onExpand: () =>
                  ref.read(poolPanelOpenProvider.notifier).set(true),
            ),
    );
  }

  /// Dar ekranın havuzu (plan H6): yan panelin sığmadığı yerde haftanın
  /// altında bir şerit. Geniş ekranda hiçbir şey — orada yan panel var.
  Widget _poolDrawer() {
    if (_poolBeside) return const SizedBox.shrink();
    final open = ref.watch(poolPanelOpenProvider);

    return PoolDrawer(
      tasks: ref.watch(poolProvider),
      open: open,
      habits: ref.watch(habitsProvider),
      onAddHabit: (habit) {
        final store = ref.read(appStoreProvider);
        final added = store.addHabitToPool(habit, count: 1);
        _offerUndo('${habit.title} havuza eklendi', () {
          for (final t in added) {
            store.removeTask(t);
          }
        });
      },
      draftOf: ref.read(appStoreProvider).habitDraft,
      onToggle: () => ref.read(poolPanelOpenProvider.notifier).set(!open),
      onOpenTask: (task) => _openEditor(task.date, existing: task),
      onAdd: () => showQuickAdd(context, date: DateTime.now(), toPool: true),
    );
  }

  /// Açılışta ekranın ortalayacağı saat: şimdiden bir saat öncesi. Kullanıcı
  /// gece yarısı boşluğuna değil, gününe bakarak başlasın.
  double get _openingHour => (hourOfDay(DateTime.now()) - 1).clamp(0.0, 22.0);

  /// Başlıktaki "Yeni".
  ///
  /// Görünen haftaya değil **bugüne** ekler; hafta geçmişteyken oraya iş
  /// yazmak neredeyse hep yanlışlıktır. Geçmiş bir güne bilerek eklemek için
  /// ızgarada o saate tıklamak var — o niyet açık.
  Future<void> _createFromHeader() => _quickAdd(
    Task.dayKey(DateTime.now()),
    snapHour(hourOfDay(DateTime.now()), minutes: 30),
  );

  String _weekOffsetLabel() {
    final delta = _page - _anchorPage;
    if (delta == -1) return 'Geçen';
    if (delta == 1) return 'Gelecek';
    return delta < 0 ? '${-delta} hafta önce,' : '$delta hafta sonra,';
  }
}

/// Hafta değiştirme niyeti; sol/sağ ok tuşlarına bağlı.
class _ShiftWeekIntent extends Intent {
  const _ShiftWeekIntent(this.weeks);
  final int weeks;
}
