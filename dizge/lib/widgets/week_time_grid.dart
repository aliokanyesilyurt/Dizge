import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/ink_logic.dart';
import '../core/overlap.dart';
import '../core/special_days.dart';
import '../core/task_selection.dart';
import '../core/time_grid.dart';
import '../models/task.dart';
import '../models/task_proposal.dart';
import '../theme.dart';
import 'assistant_draft_tile.dart';
import 'ink_layer.dart';
import 'ink_targets.dart';
import 'proposal_sheets.dart';
import 'selection/marquee.dart';
import 'selection/selection_scope.dart';
import 'week_grid/block_preview.dart';
import 'week_grid/event_block.dart';
import 'week_grid/free_band.dart';
import 'week_grid/gap_tile.dart';
import 'week_grid/grid_chrome.dart';
import 'week_grid/interaction.dart';

/// Google Takvim tarzı haftalık zaman ızgarası.
///
/// Sorumluluğu **yalnızca çizim ve etkileşim**: veriyi dışarıdan alır,
/// değişiklikleri geri çağırımlarla bildirir. Store'u tanımaz — böylece tek
/// gün görünümünde ya da testlerde sahte veriyle de kullanılabilir.
///
/// Etkileşimler:
///   * boş alana **dokun** → o gün/saat için hızlı ekleme,
///   * bloğa **dokun** → düzenle,
///   * bloğu **basılı tut + sürükle** → başka güne/saate taşı (15 dk'ya oturur),
///   * bloğun alt kenarından **çek** → süreyi değiştir,
///   * dikey **kaydır** → gün boyunca gez,
///   * bloğa **Ctrl + tık** ya da boş alanda fareyle **kutu çiz** → çoklu
///     seçim (üstte bir [SelectionScope] varsa); seçili bloklardan biri
///     sürüklenince hepsi aynı farkla kayar ([onMoveGroup]).
class WeekTimeGrid extends StatefulWidget {
  const WeekTimeGrid({
    super.key,
    required this.monday,
    required this.tasksByDay,
    required this.metrics,
    required this.today,
    required this.onTapTask,
    this.onRename,
    this.onColorChange,
    required this.onTapEmpty,
    this.onInkAdd,
    required this.onToggleDone,
    required this.onMove,
    required this.onResize,
    required this.onDuplicate,
    required this.onDelete,
    this.onDeleteWeek,
    this.scrollOffset,
    this.initialScrollHour,
    this.energyLimit,
    this.isOverPool,
    this.onDropToPool,
    this.onCancel,
    this.onPullFromPool,
    this.poolHover,
    this.freeSlots,
    this.proposals,
    this.onTapProposal,
    this.drafts,
    this.draftClashes = const {},
    this.onTapDraft,
    this.dayTints,
    this.onSplit,
    this.onTapGap,
    this.habitProgressOf,
    this.carry,
    this.onMoveGroup,
    this.onGroupToPool,
  });

  /// Gösterilen haftanın pazartesisi (saat kırpılmış).
  final DateTime monday;

  /// Pazartesiden pazara, her günün görevleri.
  final List<List<Task>> tasksByDay;

  final GridMetrics metrics;

  /// "Bugün" vurgusu için referans gün. Test edilebilirlik adına dışarıdan
  /// verilir (DateTime.now() widget içinde çağrılmaz).
  final DateTime today;

  final void Function(Task task, DateTime day) onTapTask;

  /// Önizleme kartından hızlı ad değişimi.
  final void Function(Task task, String title)? onRename;

  /// Önizleme kartından hızlı renk değişimi.
  final void Function(Task task, Color color)? onColorChange;
  final void Function(DateTime day, double hour) onTapEmpty;

  /// Kalem modunda ızgaraya yazılan iş (kalem planı §6). Boşsa ızgara
  /// yazı almaz.
  final InkTimedAdd? onInkAdd;

  /// İşin bu gününü tamamlar / geri alır.
  ///
  /// [slotHour] yalnız gün içinde birden çok kez tekrarlayan işlerde dolu
  /// (Z6): orada işaretlenen gün değil o **tekrar** — sabah dozunu tamamlamak
  /// akşamkini bitmiş saymamalı.
  final void Function(Task task, DateTime day, double? slotHour) onToggleDone;
  final void Function(Task task, DateTime toDay, double newStartHour) onMove;
  final void Function(Task task, double newDurationHours) onResize;

  /// Sağ tık menüsünün eylemleri.
  final void Function(Task task, DateTime day) onDuplicate;
  final void Function(Task task, DateTime day) onDelete;
  final void Function(Task task, DateTime day)? onDeleteWeek;

  /// Haftalar arasında geçerken dikey kaydırma konumunu koruyan paylaşımlı
  /// değer. Her sayfa kendi controller'ını buradan besler.
  final ValueNotifier<double>? scrollOffset;

  /// İlk açılışta ekranın ortalayacağı saat (genelde "şimdi"den biraz önce).
  final double? initialScrollHour;

  /// Kullanıcının o günkü enerjisi; bunun üstünde efor isteyen bloklar
  /// **soluklaşır, gizlenmez**. Gizlemek işi unutturur; soluklaştırmak
  /// "bugün olmasa da olur" der. null => filtre kapalı.
  final Energy? energyLimit;

  /// Verilen küresel nokta havuz panelinin üstünde mi?
  ///
  /// Izgara paneli tanımıyor — yalnız "burası benim dışım mı" diye soruyor.
  /// Panelin nerede durduğu, ne kadar geniş olduğu, hatta var olup olmadığı
  /// ekranın bilgisi.
  final bool Function(Offset globalPosition)? isOverPool;

  /// Blok havuzun üstüne bırakıldı.
  final void Function(Task task)? onDropToPool;

  /// İşin o günü iptal edilecek / iptali geri alınacak.
  ///
  /// Rutinde günü atlamak, tek günlük işte havuza almak demek — ama ızgaranın
  /// bunu bilmesi gerekmiyor, ayrım [AppStore.cancelOn] içinde (plan K3).
  /// Eskiden burada iki ayrı geri çağrı vardı ve blok, hangisinin çizileceğine
  /// `task.isRoutine`'e bakarak kendisi karar veriyordu.
  final void Function(Task task, DateTime day)? onCancel;

  /// Havuzdan sürüklenen iş ızgaraya bırakıldı.
  final void Function(Task task, DateTime day, double hour)? onPullFromPool;

  /// Sürüklenen blok havuzun üstündeyken true olur; panel bunu dinleyip
  /// kendini vurguluyor. Geri çağırım yerine dinlenebilir bir değer, çünkü
  /// aradaki ekranı her piksel hareketinde yeniden çizmek gereksiz.
  final ValueNotifier<bool>? poolHover;

  /// Gruptaki herkesin boş olduğu saatler, gün gün (E2). Null ise katman yok.
  final List<List<FreeSlot>>? freeSlots;

  /// Bana yapılmış bekleyen öneriler, gün gün (E3). Takvimdeki işlerle aynı
  /// şerit yerleşimine girer ama saydam, kesik kenarlı ve sürüklenemez:
  /// henüz benim işim değil. Dokununca [onTapProposal].
  final List<List<TaskProposal>>? proposals;
  final void Function(TaskProposal proposal)? onTapProposal;

  /// Asistanın onay bekleyen taslağı, gün gün (asistan planı §8). Öneriler
  /// gibi yerleşime girer, sürüklenmez; onaylanana dek kimsenin işi değil.
  final List<List<Task>>? drafts;

  /// Bir işle çakışan taslakların iş kimlikleri: kenarları kırmızı.
  final Set<String> draftClashes;
  final VoidCallback? onTapDraft;

  /// Gün gün sütun rengi: milli bayram, resmî tatil ya da doğum günü
  /// (`dayTintOf`). Null olan gün boyanmaz.
  final List<Color?>? dayTints;

  /// "İşi böl" seçildi: [hour] bölünecek nokta (15 dakikaya oturtulmuş).
  /// Null ise satır menüde görünmez.
  final void Function(Task task, DateTime day, double hour)? onSplit;

  /// Bölünmüş işin [index]'inci arasına dokunuldu.
  final void Function(Task task, DateTime day, int index)? onTapGap;

  /// Alışkanlığa bağlı bloğun köşesindeki ince "1/3"; null dönerse yazı yok.
  final String? Function(Task task, DateTime day)? habitProgressOf;

  /// Sayfalar arasında taşınan sürükleme (kenar planı K1). Izgara tutulan
  /// bloğu buraya bildirir; sayfa çevrildiyse hayaleti buradan okur. Null ise
  /// sürükleme sayfanın içinde kalır.
  final DragCarry? carry;

  /// Seçili bloklardan biri sürüklenip bırakıldı (çoklu seçim planı S4):
  /// tutulan iş [fromDay]'den [toDay]/[toHour]'a gitti, seçimin geri kalanı
  /// aynı farkla kaymalı. Null ise seçimde olsa da yalnız tutulan taşınır.
  final void Function(
    Task anchor,
    DateTime fromDay,
    DateTime toDay,
    double toHour,
  )?
  onMoveGroup;

  /// Seçili bloklar birlikte havuza bırakıldı: hepsi kenara alınmalı.
  final VoidCallback? onGroupToPool;

  @override
  State<WeekTimeGrid> createState() => _WeekTimeGridState();
}

class _WeekTimeGridState extends State<WeekTimeGrid> {
  late final ScrollController _scroll = ScrollController(
    initialScrollOffset: _initialOffset(),
  );

  final GlobalKey _canvasKey = GlobalKey();

  DragState? _drag;
  ResizeState? _resize;

  /// Tutulan blok seçimin parçası ve seçimde başkaları da var: bırakınca
  /// hepsi birlikte kayar, sürüklerken hepsinin hayaleti çizilir.
  bool _dragIsGroup = false;

  /// Kutu çizme alanı; boş alana tık, kutunun bitişi mi diye ona sorar.
  final GlobalKey<MarqueeSelectState> _marqueeKey = GlobalKey();

  /// Boş alana inen son basışın kimliği. Kutu yalnız boş alandan başlar:
  /// bloğa, ara çizgisine ya da öneriye inen basış buraya hiç ulaşmaz.
  int? _emptyDownPointer;

  /// Başka sayfada tutulup buraya taşınan bloğun hayaleti (kenar planı K1).
  DragState? _carryGhost;

  /// Havuzdan sürüklenen iş şu an hangi gün sütununun üstünde (yoksa null).
  int? _poolDropDay;

  /// "Şu an" çizgisini dakikada bir tazeler.
  Timer? _clock;
  late DateTime _now = DateTime.now();

  /// Sürükleme ekran kenarına yaklaşınca ızgarayı kendiliğinden kaydırır.
  Timer? _autoScroll;
  double _autoScrollVelocity = 0;

  static const double _edgeZone = 64.0;

  /// Enerji filtresinin elediği bloğun saydamlığı. Okunmaya devam edecek kadar
  /// koyu, "bugün bu değil" diyecek kadar geride.
  static const double _dimmedOpacity = 0.4;
  static const double _maxAutoScrollPerTick = 14.0;

  /// Açık olan blok önizlemesini/seçenek menüsünü kapatma işlevi.
  /// Çizimi etkilemiyor; `setState` gerekmez (blok kapanırken dispose
  /// sırasında da çağrılıyor, orada `setState` patlardı).
  VoidCallback? _closeActivePopover;

  void _onBlockPopoverOpened(VoidCallback close) {
    if (_closeActivePopover != null && _closeActivePopover != close) {
      _closeActivePopover!();
    }
    _closeActivePopover = close;
  }

  void _onBlockPopoverClosed() {
    _closeActivePopover = null;
  }

  double _initialOffset() {
    final hour = widget.initialScrollHour;
    if (hour == null) return widget.scrollOffset?.value ?? 0;
    // İstenen saat ekranın üst üçte birine gelsin.
    return math.max(0, widget.metrics.yFor(hour) - 120);
  }

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
    _scroll.addListener(_publishScrollOffset);
    widget.carry?.addListener(_onCarry);
    // Kenarda beklenip açılan sayfa: parmak kıpırdamadan da hayalet görünsün.
    if (widget.carry?.carried ?? false) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _onCarry();
      });
    }
  }

  @override
  void didUpdateWidget(WeekTimeGrid old) {
    super.didUpdateWidget(old);
    if (old.carry != widget.carry) {
      old.carry?.removeListener(_onCarry);
      widget.carry?.addListener(_onCarry);
    }
  }

  void _publishScrollOffset() {
    final notifier = widget.scrollOffset;
    if (notifier != null && _scroll.hasClients) {
      notifier.value = _scroll.offset;
    }
  }

  @override
  void dispose() {
    _clock?.cancel();
    _autoScroll?.cancel();
    widget.carry?.removeListener(_onCarry);
    _scroll.removeListener(_publishScrollOffset);
    _scroll.dispose();
    super.dispose();
  }

  GridMetrics get _m => widget.metrics;

  DateTime _dayAt(int index) => widget.monday.add(Duration(days: index));

  // --- Koordinat dönüşümleri -------------------------------------------------

  /// Küresel dokunuş noktasını ızgara tuvalinin yerel koordinatına çevirir.
  Offset? _toCanvas(Offset globalPosition) {
    final box = _canvasKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.globalToLocal(globalPosition);
  }

  double _columnWidth(double canvasWidth) =>
      canvasWidth / widget.tasksByDay.length;

  int _dayIndexAt(double dx, double canvasWidth) =>
      (dx / _columnWidth(canvasWidth)).floor().clamp(
        0,
        widget.tasksByDay.length - 1,
      );

  // --- Sürükleme -------------------------------------------------------------

  void _onDragStart(Task task, int dayIndex, LongPressStartDetails details) {
    final local = _toCanvas(details.globalPosition);
    if (local == null) return;

    final start = task.startHour ?? 0;
    final blockTop = _m.yFor(start);
    HapticFeedback.mediumImpact();

    final selection = SelectionScope.read(context);
    _dragIsGroup =
        widget.onMoveGroup != null &&
        selection != null &&
        selection.length > 1 &&
        selection.contains(task, _dayAt(dayIndex));

    setState(() {
      _drag = DragState(
        task: task,
        sourceDayIndex: dayIndex,
        // Bölünmüş işte hangi parçadan tutulursa tutulsun bütün iş kayar;
        // tutma noktası işin başına göre ölçülüyor.
        grabDy: (local.dy - blockTop).clamp(
          0.0,
          _m.hourHeight * task.spanHours,
        ),
        dayIndex: dayIndex,
        startHour: start,
      );
    });
    widget.carry?.begin(
      task: task,
      sourceDay: _dayAt(dayIndex),
      sourceHour: start,
      grabDy: _drag!.grabDy,
      global: details.globalPosition,
    );
  }

  void _onDragUpdate(LongPressMoveUpdateDetails details) {
    final drag = _drag;
    if (drag == null) return;

    drag.lastGlobal = details.globalPosition;

    // Havuzun üstündeyken blok bir güne/saate oturmaz: orada saat yok.
    final overPool = widget.isOverPool?.call(details.globalPosition) ?? false;
    if (overPool != drag.overPool) {
      HapticFeedback.selectionClick();
      setState(() => drag.overPool = overPool);
      widget.poolHover?.value = overPool;
    }
    if (overPool) {
      _updateAutoScroll(details.globalPosition);
      return;
    }

    final box = _canvasKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final local = box.globalToLocal(details.globalPosition);

    final nextDay = _dayIndexAt(local.dx, box.size.width);
    final rawHour = _m.hourAt(local.dy - drag.grabDy);
    final nextHour = clampStartWithin(
      snapHour(rawHour),
      drag.task.spanHours,
      dayStart: _m.dayStart,
      dayEnd: _m.dayEnd,
    );

    // Yalnızca gerçekten değiştiyse yeniden çiz + dokunsal geri bildirim ver.
    if (nextDay != drag.dayIndex || nextHour != drag.startHour) {
      HapticFeedback.selectionClick();
      setState(() {
        drag.dayIndex = nextDay;
        drag.startHour = nextHour;
      });
    }

    _updateAutoScroll(details.globalPosition);
  }

  void _onDragEnd() {
    _stopAutoScroll();
    final drag = _drag;
    if (drag == null) return;
    setState(() => _drag = null);
    widget.poolHover?.value = false;
    widget.carry?.end();

    // Havuzun üstünde bırakıldı: gün/saat hesabı hiç yapılmıyor, iş takvimden
    // çekiliyor. Rutinler bu yola giremez (bkz. plan K2) — blok sürüklenebilir
    // ama havuz onu kabul etmez, yerinde kalır.
    final group = _dragIsGroup;
    _dragIsGroup = false;
    if (drag.overPool) {
      if (group && widget.onGroupToPool != null) {
        widget.onGroupToPool!();
      } else if (!drag.task.isRoutine) {
        widget.onDropToPool?.call(drag.task);
      }
      return;
    }

    final movedDay = drag.dayIndex != drag.sourceDayIndex;
    final movedTime = drag.startHour != (drag.task.startHour ?? 0);
    if (!movedDay && !movedTime) return; // yerinde bırakıldı

    if (group) {
      widget.onMoveGroup!(
        drag.task,
        _dayAt(drag.sourceDayIndex),
        _dayAt(drag.dayIndex),
        drag.startHour,
      );
      return;
    }
    widget.onMove(drag.task, _dayAt(drag.dayIndex), drag.startHour);
  }

  void _cancelDrag() {
    if (_drag == null) return;
    _dragIsGroup = false;
    _stopAutoScroll();
    setState(() => _drag = null);
    widget.poolHover?.value = false;
    widget.carry?.end();
  }

  // --- Sayfalar arası taşıma (kenar planı K1) ----------------------------------

  /// Taşınan sürükleme değişti: parmak bu sayfanın üstündeyse hayaleti çiz,
  /// hedefi taşımaya yaz; değilse hayaleti kaldır.
  void _onCarry() {
    final carry = widget.carry!;
    final task = carry.task;
    if (task == null || !carry.carried) return _clearCarryGhost();

    // Sayfa çevrildi: tutulan blok artık ekranın. Buradaki yerel sürükleme
    // biter ama bırakma kararını bu ızgara vermez.
    if (_drag != null) {
      _stopAutoScroll();
      setState(() => _drag = null);
    }

    final box = _canvasKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached || !box.hasSize) return;
    final local = box.globalToLocal(carry.global);
    final width = box.size.width;
    if (carry.overPool || local.dx < 0 || local.dx >= width) {
      return _clearCarryGhost();
    }

    final dayIndex = _dayIndexAt(local.dx, width);
    final hour = clampStartWithin(
      snapHour(_m.hourAt(local.dy - carry.grabDy)),
      task.spanHours,
      dayStart: _m.dayStart,
      dayEnd: _m.dayEnd,
    );
    carry
      ..day = _dayAt(dayIndex)
      ..hour = hour;

    final ghost = _carryGhost;
    if (ghost == null ||
        ghost.dayIndex != dayIndex ||
        ghost.startHour != hour) {
      if (ghost != null) HapticFeedback.selectionClick();
      setState(
        () => _carryGhost = DragState(
          task: task,
          sourceDayIndex: -1,
          grabDy: carry.grabDy,
          dayIndex: dayIndex,
          startHour: hour,
        ),
      );
    }
    _updateAutoScroll(carry.global);
  }

  void _clearCarryGhost() {
    if (_carryGhost == null) return;
    _stopAutoScroll();
    setState(() => _carryGhost = null);
  }

  /// Bloğa çizilen işaret (kalem planı §7). Üstünü çizmek yapılmamış işi
  /// tamamlar; karalamak "Kenara al" ile aynı yoldan geçer: tek günlük iş
  /// havuza gider, rutinde o gün atlanır. Silmez.
  bool _inkGesture(Task task, DateTime day, InkGesture gesture, double? slot) {
    switch (gesture) {
      case InkGesture.strike:
        final done = slot != null
            ? task.isSlotDone(day, slot)
            : task.isDoneOn(day);
        if (done) return false;
        widget.onToggleDone(task, day, slot);
        return true;
      case InkGesture.scribble:
        final cancel = widget.onCancel;
        if (cancel == null) return false;
        cancel(task, day);
        return true;
    }
  }

  /// Bu iş şu an tutuluyor mu — burada ya da başka bir sayfada. Seçimle
  /// birlikte taşınıyorsa seçimin geri kalanı da tutulmuş sayılır.
  bool _isDragged(Task task, DateTime day) {
    if (_drag?.task.id == task.id) return true;
    if (_dragIsGroup &&
        _drag != null &&
        (SelectionScope.read(context)?.contains(task, day) ?? false)) {
      return true;
    }
    final carry = widget.carry;
    return carry != null && carry.carried && carry.task?.id == task.id;
  }

  // --- Kenarda otomatik kaydırma ---------------------------------------------

  void _updateAutoScroll(Offset globalPosition) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final local = box.globalToLocal(globalPosition);
    final height = box.size.height;

    double velocity = 0;
    if (local.dy < _edgeZone) {
      velocity = -(1 - local.dy / _edgeZone) * _maxAutoScrollPerTick;
    } else if (local.dy > height - _edgeZone) {
      velocity = (1 - (height - local.dy) / _edgeZone) * _maxAutoScrollPerTick;
    }

    _autoScrollVelocity = velocity;
    if (velocity == 0) {
      _stopAutoScroll();
    } else {
      _autoScroll ??= Timer.periodic(
        const Duration(milliseconds: 16),
        (_) => _tickAutoScroll(),
      );
    }
  }

  void _tickAutoScroll() {
    if (!_scroll.hasClients || (_drag == null && _carryGhost == null)) {
      return _stopAutoScroll();
    }
    final target = (_scroll.offset + _autoScrollVelocity).clamp(
      0.0,
      _scroll.position.maxScrollExtent,
    );
    if (target == _scroll.offset) return;
    _scroll.jumpTo(target);
  }

  void _stopAutoScroll() {
    _autoScroll?.cancel();
    _autoScroll = null;
    _autoScrollVelocity = 0;
  }

  // --- Süre değiştirme -------------------------------------------------------

  void _onResizeStart(Task task) {
    HapticFeedback.selectionClick();
    setState(
      () => _resize = ResizeState(task: task, duration: task.durationHours),
    );
  }

  void _onResizeUpdate(DragUpdateDetails details) {
    final resize = _resize;
    if (resize == null) return;
    final start = resize.task.startHour ?? 0;
    resize.accumulatedDy += details.delta.dy;
    // Bölünmüş işte tutamaç son parçada: son aranın önüne geçemez, aralar da
    // gün içinde yer kaplıyor.
    final task = resize.task;
    final floor = math.max(kMinDurationHours, task.minDurationWithGaps);
    final next =
        snapHour(resize.startDuration + resize.accumulatedDy / _m.hourHeight)
            .clamp(
              floor,
              math.max(
                floor,
                _m.dayEnd - start - (task.spanHours - task.durationHours),
              ),
            )
            .toDouble();
    if (next != resize.duration) {
      setState(() => resize.duration = next);
    }
  }

  void _onResizeEnd() {
    final resize = _resize;
    if (resize == null) return;
    setState(() => _resize = null);
    if (resize.duration != resize.task.durationHours) {
      widget.onResize(resize.task, resize.duration);
    }
  }

  // --- İşi böl ---------------------------------------------------------------

  /// Menüden "İşi böl": basılan nokta varsa orası, yoksa en uzun parçanın
  /// ortası. 15 dakikaya oturtulur.
  void _onSplit(Task task, DateTime day, Offset? globalPosition) {
    final onSplit = widget.onSplit;
    if (onSplit == null) return;
    double hour;
    final local = globalPosition == null ? null : _toCanvas(globalPosition);
    if (local != null) {
      hour = _m.hourAt(local.dy);
    } else {
      final segs = task.segments;
      if (segs.isEmpty) return;
      final longest = segs.reduce(
        (a, b) => (b.$2 - b.$1) > (a.$2 - a.$1) ? b : a,
      );
      hour = (longest.$1 + longest.$2) / 2;
    }
    onSplit(task, day, snapHour(hour));
  }

  // --- Boş alana dokunma -----------------------------------------------------

  /// Bu dokunuş başladığında bir blok önizlemesi/menüsü açıktı: dokunuş onu
  /// kapatmak içindi, arkadaki saate iş eklememeli.
  bool _swallowEmptyTap = false;

  /// Parmak inerken bakılır: önizleme "dışarı dokunuldu" diye kendini
  /// kapatmadan önce. Olay önce yaprağa (bu dinleyiciye), sonra kökteki
  /// dokunma bölgesine ulaşır; o yüzden burada önizleme hâlâ açık görünür.
  void _onEmptyPointerDown(PointerDownEvent event) {
    _swallowEmptyTap = _closeActivePopover != null;
    _emptyDownPointer = event.pointer;
  }

  void _onEmptyTap(Offset localPosition, double canvasWidth) {
    if (_swallowEmptyTap) {
      _swallowEmptyTap = false;
      _closeActivePopover?.call();
      return;
    }
    // Kutu çizildi: bu tık onun bitişi.
    if (_marqueeKey.currentState?.tapConsumed ?? false) return;
    // Seçim varken boş alana tık yalnız seçimi bırakır (önizlemedeki kural);
    // Ctrl'li tık hiçbir şey açmaz — seçime eklenecek bir şey yok.
    final selection = SelectionScope.read(context);
    if (selectionModifierHeld) return;
    if (selection != null && selection.isNotEmpty) {
      selection.clear();
      return;
    }
    final dayIndex = _dayIndexAt(localPosition.dx, canvasWidth);
    // Boş slot dokunuşu tam/yarım saate oturur; 15 dakikalık hassasiyet burada
    // fazla kırılgan olurdu (kullanıcı 09:00 isterken 09:15 açılmasın).
    final hour = snapHour(_m.hourAt(localPosition.dy), minutes: 30);
    widget.onTapEmpty(_dayAt(dayIndex), hour);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    // Dokunuş iptal edilince (tarayıcının uzun basma menüsü, sistem jesti)
    // uzun basma tanıyıcısı bitiş bildirmiyor; sürükleme açık kalır ve ızgara
    // kaydırmayı kilitli tutardı. İptal, yerinde bırakmak gibi kapanır.
    return Listener(
      onPointerCancel: (_) => _cancelDrag(),
      child: SingleChildScrollView(
        controller: _scroll,
        // Sürükleme sırasında ızgarayı yalnızca otomatik kaydırma hareket
        // ettirsin; parmak zaten bloğu taşıyor.
        physics: _drag != null
            ? const NeverScrollableScrollPhysics()
            : const ClampingScrollPhysics(),
        child: SizedBox(
          height: _m.totalHeight,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: kTimeGutterWidth,
                child: HourGutter(metrics: _m),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final width = constraints.maxWidth;
                    return DragTarget<Task>(
                      // Yalnız havuzdan gelen iş kabul ediliyor. Izgaranın kendi
                      // blokları ayrı bir jest sistemiyle taşınıyor; ikisi
                      // karışırsa aynı hareket iki kez işlenir.
                      onWillAcceptWithDetails: (details) =>
                          widget.onPullFromPool != null &&
                          (details.data.inPool || !details.data.scheduled),
                      onMove: (details) =>
                          _onPoolDragOver(details.offset, width),
                      onLeave: (_) => _clearPoolDrop(),
                      onAcceptWithDetails: (details) =>
                          _onPoolDrop(details.data, details.offset, width),
                      builder: (context, _, _) {
                        final add = widget.onInkAdd;
                        final canvas = MarqueeSelect(
                          key: _marqueeKey,
                          canStartAt: (event, _) =>
                              event.pointer == _emptyDownPointer,
                          child: _canvas(c, width),
                        );
                        if (add == null) return canvas;
                        return InkTarget(
                          onText: inkTimedGrid(
                            add,
                            metrics: _m,
                            dayAt: (local) =>
                                _dayAt(_dayIndexAt(local.dx, width)),
                          ),
                          child: canvas,
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Havuzdan sürüklenen iş ızgaranın üstünde gezerken hedef sütunu vurgular.
  void _onPoolDragOver(Offset globalPosition, double width) {
    final local = _toCanvas(globalPosition);
    if (local == null) return;
    final day = _dayIndexAt(local.dx, width);
    if (day != _poolDropDay) setState(() => _poolDropDay = day);
  }

  void _clearPoolDrop() {
    if (_poolDropDay != null) setState(() => _poolDropDay = null);
  }

  void _onPoolDrop(Task task, Offset globalPosition, double width) {
    _clearPoolDrop();
    final local = _toCanvas(globalPosition);
    if (local == null) return;

    final day = _dayAt(_dayIndexAt(local.dx, width));
    // Boş alana dokunmayla aynı hassasiyet: kullanıcı 09:00 isterken 09:15
    // açılmasın.
    final hour = clampStartWithin(
      snapHour(_m.hourAt(local.dy), minutes: 30),
      task.durationHours,
      dayStart: _m.dayStart,
      dayEnd: _m.dayEnd,
    );
    widget.onPullFromPool?.call(task, day, hour);
  }

  /// Izgaranın kendisi: zemin, bloklar, şimdi çizgisi.
  Widget _canvas(AppPalette c, double width) => Stack(
    key: _canvasKey,
    children: [
      // 1) Zemin: saat çizgileri, gün ayraçları, bugün tonu.
      Positioned.fill(
        child: CustomPaint(
          painter: GridPainter(
            metrics: _m,
            palette: c,
            todayIndex: _todayIndex,
            columnCount: widget.tasksByDay.length,
            // Vurgulanan sütun ya taşınan bloğun ya da havuzdan gelen işin
            // hedefi; ikisi aynı anda olamaz.
            dropDayIndex: (_drag ?? _carryGhost)?.dayIndex ?? _poolDropDay,
          ),
        ),
      ),

      // 1a) Bayram ve doğum günü sütunları: bütün gün boyunca hafif ton.
      ..._buildDayTints(width),

      // 1b) Ortak boş saat bantları (E2). Dokunuş almaz: banda dokunmak,
      // altındaki boş alana dokunmakla aynı şey — o saatte iş açar.
      ..._buildFreeBands(width),

      // 2) Boş alan dokunuşları (bloklardan ÖNCE, altta kalsın). Önizleme
      // açıkken gelen dokunuş yalnız onu kapatır; iş eklemek ikinci dokunuş.
      Positioned.fill(
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: _onEmptyPointerDown,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTapUp: (d) => _onEmptyTap(d.localPosition, width),
          ),
        ),
      ),

      // 3) Saat penceresi şeritleri (bloklardan ÖNCE, altta kalsın).
      ..._buildWindowBands(width),

      // 4) Etkinlik blokları.
      ..._buildBlocks(width),

      // 5) "Şu an" çizgisi.
      if (_todayIndex != null) _nowIndicator(c, width, _todayIndex!),

      // 6) Sürüklenen bloğun hayaleti (en üstte).
      if (_drag case final drag? when !drag.overPool && _dragIsGroup)
        ..._groupGhosts(width, drag),
      if (_drag case final drag? when !drag.overPool) _dragGhost(width, drag),
      if (_carryGhost case final ghost?) _dragGhost(width, ghost),
    ],
  );

  /// Bugünün hafta içindeki sırası (0-6); bu haftada değilse null.
  int? get _todayIndex {
    final diff = DateTime(
      widget.today.year,
      widget.today.month,
      widget.today.day,
    ).difference(widget.monday).inDays;
    return (diff >= 0 && diff < widget.tasksByDay.length) ? diff : null;
  }

  /// Özel günlerin sütun zemini. Dokunuş almaz: altındaki boş alana dokunmak
  /// yine o güne iş açar.
  List<Widget> _buildDayTints(double canvasWidth) {
    final tints = widget.dayTints;
    if (tints == null) return const [];
    final columnWidth = _columnWidth(canvasWidth);
    return [
      for (var d = 0; d < tints.length && d < widget.tasksByDay.length; d++)
        if (tints[d] case final tint?)
          Positioned(
            key: ValueKey('day-tint-$d'),
            left: d * columnWidth,
            top: 0,
            bottom: 0,
            width: columnWidth,
            child: IgnorePointer(
              child: ColoredBox(color: tint.withValues(alpha: kDayTintAlpha)),
            ),
          ),
    ];
  }

  /// Herkesin boş olduğu saatlerin arkasındaki parlayan bantlar (E2).
  List<Widget> _buildFreeBands(double canvasWidth) {
    final slots = widget.freeSlots;
    if (slots == null) return const [];
    final columnWidth = _columnWidth(canvasWidth);
    return [
      for (var d = 0; d < slots.length && d < widget.tasksByDay.length; d++)
        for (final s in slots[d])
          Positioned(
            key: ValueKey('free-band-$d-${s.start}'),
            left: d * columnWidth + 1,
            top: _m.yFor(s.start),
            width: math.max(0.0, columnWidth - 2),
            height: math.max(0.0, _m.yFor(s.end) - _m.yFor(s.start)),
            child: const IgnorePointer(child: FreeBand()),
          ),
    ];
  }

  /// Saat penceresi olan işlerin arkasındaki soluk şerit.
  ///
  /// Şerit bloğun **arkasında** duruyor ve dokunuş almıyor: o bir kısıtın
  /// resmi, tıklanacak bir nesne değil. Blok şeridin içinde serbestçe kayar;
  /// pencereyi görünür kılmak, işi neden oraya taşıyamadığını ekranda
  /// söylemek demek (plan §Zb).
  List<Widget> _buildWindowBands(double canvasWidth) {
    final columnWidth = _columnWidth(canvasWidth);
    final bands = <Widget>[];

    for (var dayIndex = 0; dayIndex < widget.tasksByDay.length; dayIndex++) {
      for (final task in widget.tasksByDay[dayIndex]) {
        final start = task.windowStart;
        final end = task.windowEnd;
        if (start == null || end == null) continue;

        final top = _m.yFor(start);
        bands.add(
          Positioned(
            // Kimlik testin tutamağı: ızgarada başka süslenmiş kutular da
            // var, şeridi onlardan ayıran şey bu.
            //
            // Gün de anahtarda: pencereli bir **rutin** haftanın birkaç
            // gününde aynı `Task` nesnesiyle görünüyor ve bütün şeritler tek
            // bir Stack'e giriyor. Yalnız `task.id` yazsaydık Flutter aynı
            // anahtarı iki kez görüp ağacı düşürürdü.
            key: ValueKey('window-band-${task.id}@$dayIndex'),
            left: dayIndex * columnWidth + 2,
            top: top,
            width: math.max(0.0, columnWidth - 4),
            height: math.max(0.0, _m.yFor(end) - top),
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: task.color.withValues(alpha: 0.10),
                  borderRadius: R.radiusXs,
                  border: Border.all(color: task.color.withValues(alpha: 0.28)),
                ),
              ),
            ),
          ),
        );
      }
    }
    return bands;
  }

  List<Widget> _buildBlocks(double canvasWidth) {
    final columnWidth = _columnWidth(canvasWidth);
    final blocks = <Widget>[];
    // Bağımlılık burada kuruluyor: seçim değişince bloklar yeniden çizilsin.
    final selection = SelectionScope.maybeOf(context);

    for (var dayIndex = 0; dayIndex < widget.tasksByDay.length; dayIndex++) {
      final day = _dayAt(dayIndex);
      // Yerleşim **işler** değil **tekrarlar** üzerinden: gün içinde birkaç
      // kez olan bir iş (Z6) o gün birden çok blok çiziyor ve her biri
      // çakışma paylaşımına kendi başına giriyor. Tek seferlik işte liste tek
      // öğeli olduğu için davranış değişmiyor.
      //
      // Bölünmüş işte (İşi böl) her **parça** ayrı bir kayıt: araya konan iş
      // parçalarla çakışmıyor, sıkıştırılmıyor — ara zaten onun için açıldı.
      final occurrences = <_Part>[];
      for (final t in widget.tasksByDay[dayIndex]) {
        if (!t.scheduled) continue;
        if (t.hasGaps) {
          final segs = segmentsOf(t.startHour!, _liveDuration(t), t.liveGaps);
          for (var i = 0; i < segs.length; i++) {
            occurrences.add(_Part(t, segs[i].$1, segs[i].$2, i, segs.length));
          }
          continue;
        }
        for (final hour in t.occurrenceHours) {
          occurrences.add(_Part(t, hour, null, 0, 1));
        }
      }
      final proposalsHere = <String, TaskProposal>{
        for (final p
            in widget.proposals?.elementAtOrNull(dayIndex) ??
                const <TaskProposal>[])
          if (p.task.startHour != null) p.task.id: p,
      };
      for (final p in proposalsHere.values) {
        occurrences.add(_Part(p.task, p.task.startHour!, null, 0, 1));
      }
      final draftsHere = <String>{};
      for (final t
          in widget.drafts?.elementAtOrNull(dayIndex) ?? const <Task>[]) {
        if (!t.scheduled) continue;
        draftsHere.add(t.id);
        occurrences.add(_Part(t, t.startHour!, null, 0, 1));
      }
      if (occurrences.isEmpty) continue;

      // Çakışanları sütunlara paylaştır (saf mantık, core/time_grid.dart).
      final slots = layoutEvents<_Part>(
        occurrences,
        startOf: (o) => o.start,
        // Görünen yükseklik: süresiz iş (Z2) de en az 15 dakikalık yer
        // kaplıyor; çakışma sıfır uzunlukla hesaplansaydı aynı saatteki iki
        // an üst üste binerdi.
        endOf: (o) =>
            o.end ??
            o.start + math.max(o.task.durationHours, kMinDurationHours),
      );

      // Bölünmüş işin parçalarının yeri: aradaki çizgi önceki parçanın
      // hizasından iner.
      final partBoxes = <(String, int), (double, double)>{};
      final gapTasks = <Task>{};

      for (final slot in slots) {
        final part = slot.item;
        final task = part.task;
        final hour = part.start;
        final split = part.count > 1;
        final proposal = proposalsHere[task.id];

        // Aynı işin birden çok bloğu varsa sürükleme ve süre çekme kapalı.
        // Üç dozdan birini sürüklemek modelde tanımsız: onMove tek bir
        // `startHour` yazıyor, yani hareket sessizce **hepsini** taşırdı.
        // Saatler düzenleyiciden değişiyor; blok yine açılıyor, işaretleniyor,
        // kopyalanıyor, siliniyor.
        final many = task.hasManyTimes;
        final dragging = _isDragged(task, day);
        final dimmed = task.exceedsEnergy(widget.energyLimit);
        final skipped = task.isSkippedOn(day);

        // Süre değiştiriliyorsa canlı önizleme göster. Bölünmüş işte parçanın
        // boyu kendi aralığı; parçalar zaten canlı süreyle hesaplandı.
        final duration = split ? part.end! - part.start : _liveDuration(task);

        // Google Takvim'deki gibi bloklar sütun kenarlarına yapışmaz; aralarında
        // ince bir nefes payı kalır.
        const gap = 3.0;
        final left =
            dayIndex * columnWidth +
            slot.leftFraction * (columnWidth - gap) +
            gap / 2;
        final width = math.max(
          12.0,
          slot.widthFraction * (columnWidth - gap) - gap / 2,
        );
        final height = math.max(
          _m.hourHeight * kMinDurationHours,
          duration * _m.hourHeight - 2,
        );

        if (split) {
          partBoxes[(task.id, part.index)] = (left, width);
          gapTasks.add(task);
        }
        final lastPart = part.index == part.count - 1;

        if (proposal != null) {
          blocks.add(
            Positioned(
              key: ValueKey('proposal-${proposal.id}'),
              left: left,
              top: _m.yFor(slot.start),
              width: width,
              height: height,
              child: ProposalTile(
                task: task,
                badgeUserId: proposal.fromUser,
                onTap: widget.onTapProposal == null
                    ? null
                    : () => widget.onTapProposal!(proposal),
              ),
            ),
          );
          continue;
        }

        if (draftsHere.contains(task.id)) {
          blocks.add(
            Positioned(
              key: ValueKey('draft-${task.id}@$dayIndex'),
              left: left,
              top: _m.yFor(slot.start),
              width: width,
              height: height,
              child: AssistantDraftTile(
                task: task,
                clashes: widget.draftClashes.contains(task.id),
                onTap: widget.onTapDraft,
              ),
            ),
          );
          continue;
        }

        blocks.add(
          Positioned(
            left: left,
            top: _m.yFor(slot.start),
            width: width,
            height: height,
            child: SelectableItem(
              task: task,
              day: day,
              child: Opacity(
                // Sürüklenen bloğun aslı soluklaşır; hayaleti parmağı takip eder.
                // Enerji filtresi de aynı kanaldan geçiyor: sürüklenen blok zaten
                // en solgun hâlinde olmalı, iki solgunluk çarpışmamalı.
                //
                // Atlanan rutin de aynı solgunluğa iniyor — "bugün bu yok"
                // demenin en sessiz yolu. Silmiyoruz: yarın yine gelecek.
                opacity: dragging
                    ? 0.28
                    : ((dimmed || skipped) ? _dimmedOpacity : 1),
                child: InkTarget(
                  // Üstünü çizmek tamamlar, karalamak havuza gönderir (§7).
                  // Yazı bloğa değil altındaki saat hücresine gider.
                  onGesture: (gesture) =>
                      _inkGesture(task, day, gesture, many ? hour : null),
                  child: EventBlock(
                    task: task,
                    day: day,
                    habitProgress: widget.habitProgressOf?.call(task, day),
                    // Çoklu saatte tik o **tekrarın** kendisi: sabah dozu
                    // işaretliyken akşamki boş görünmeli.
                    done: many
                        ? task.isSlotDone(day, hour)
                        : task.isDoneOn(day),
                    skipped: skipped,
                    dimmed: dimmed,
                    // Kısa blokta saat satırı sığmaz; başlık ve saat tek satıra iner.
                    compact: height < 34,
                    // Tek satır, iki mekanizma: rutinde gün atlanıyor, tek
                    // günlük işte iş havuza gidiyor. Blok hangisi olduğunu
                    // sormuyor — eskiden "Kenara al" ile "Bugün atla" ayrı
                    // satırlardı ve kullanıcı ayrımı öğrenmek zorundaydı.
                    onCancel: widget.onCancel == null
                        ? null
                        : () => widget.onCancel!(task, day),
                    onEdit: () => widget.onTapTask(task, day),
                    onRename: widget.onRename == null
                        ? null
                        : (title) => widget.onRename!(task, title),
                    onColorChange: widget.onColorChange == null
                        ? null
                        : (color) => widget.onColorChange!(task, color),
                    // Çoklu saatte tikin kapsamı da tekrarın kendisi — `done`
                    // hangi soruyu soruyorsa cevabı da aynı yere yazılmalı.
                    onToggleDone: () =>
                        widget.onToggleDone(task, day, many ? hour : null),
                    onDuplicate: () => widget.onDuplicate(task, day),
                    onDelete: () => widget.onDelete(task, day),
                    onDeleteWeek: widget.onDeleteWeek == null
                        ? null
                        : () => widget.onDeleteWeek!(task, day),
                    onPopoverOpened: _onBlockPopoverOpened,
                    onPopoverClosed: _onBlockPopoverClosed,
                    onLongPressStart: many
                        ? (_) {}
                        : (d) => _onDragStart(task, dayIndex, d),
                    onLongPressMoveUpdate: _onDragUpdate,
                    onLongPressEnd: (_) => _onDragEnd(),
                    onResizeStart: many ? () {} : () => _onResizeStart(task),
                    onResizeUpdate: _onResizeUpdate,
                    onResizeEnd: _onResizeEnd,
                    timeLabel: split
                        ? '${Task.formatTime(part.start)} – '
                              '${Task.formatTime(part.end!)}'
                        : null,
                    continued: part.index > 0,
                    resizable: !split || lastPart,
                    // Çoklu saatte ve süresiz işte bölmek tanımsız (plan §3).
                    onSplit:
                        (widget.onSplit == null || many || !task.hasDuration)
                        ? null
                        : (g) => _onSplit(task, day, g),
                    selected: selection?.contains(task, day) ?? false,
                    onSelectToggle: selection == null
                        ? null
                        : () => selection.toggle(task, day),
                  ),
                ),
              ),
            ),
          ),
        );

        // Süresiz iş bir blok değil bir **an** (Z2): kendi saatinde işin
        // renginde ince bir çizgi. Blok çizginin altında kısa bir hap olarak
        // duruyor ki başlık okunsun ve dokunulabilsin. Süre çekilince çizgi
        // kalkıyor — iş artık bir aralık.
        if (task.isPointInTime && _resize?.task.id != task.id) {
          blocks.add(
            Positioned(
              left: left,
              top: _m.yFor(slot.start) - 1,
              width: width,
              height: 2,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: task.color,
                    borderRadius: R.radiusPill,
                  ),
                ),
              ),
            ),
          );
        }
      }

      // Aralar blokların **altına** giriyor: araya konan iş çizginin üstünde
      // dursun.
      for (final task in gapTasks) {
        final gaps = task.liveGaps;
        final segs = segmentsOf(task.startHour!, _liveDuration(task), gaps);
        for (var i = 0; i + 1 < segs.length && i < gaps.length; i++) {
          final box = partBoxes[(task.id, i)];
          if (box == null) continue;
          final top = _m.yFor(segs[i].$2);
          blocks.insert(
            0,
            Positioned(
              key: ValueKey('gap-${task.id}@$dayIndex#$i'),
              left: box.$1,
              top: top,
              width: box.$2,
              height: math.max(0.0, _m.yFor(segs[i + 1].$1) - top),
              child: Opacity(
                opacity: _isDragged(task, day) ? 0.28 : 1,
                child: GapTile(
                  color: task.color,
                  length: gaps[i].length,
                  onTap: () => widget.onTapGap?.call(task, day, i),
                ),
              ),
            ),
          );
        }
      }
    }
    return blocks;
  }

  /// Süre çekiliyorsa canlı süre, değilse işin süresi.
  double _liveDuration(Task task) =>
      (_resize?.task.id == task.id) ? _resize!.duration : task.durationHours;

  /// Birlikte taşınan seçimin geri kalanının hayaletleri: hepsi tutulan
  /// blokla aynı farkla. Bu sayfada olmayanlar ve saatsizler çizilmez; gün
  /// içinde birkaç kez olan iş saatini korur, günlük rutin gününü.
  List<Widget> _groupGhosts(double width, DragState drag) {
    final selection = SelectionScope.read(context);
    if (selection == null) return const [];
    final sourceDay = _dayAt(drag.sourceDayIndex);
    final dayDelta = drag.dayIndex - drag.sourceDayIndex;
    final hourDelta = drag.startHour - (drag.task.startHour ?? 0);
    final count = widget.tasksByDay.length;
    return [
      for (final e in selection.entries)
        if (!(e.task.id == drag.task.id && e.day == sourceDay) &&
            e.task.scheduled)
          if (_dayIndexOf(e.day) case final index?
              when index >= 0 && index < count)
            if (index +
                    ((e.task.isRoutine &&
                            e.task.repeat.type != RepeatType.weekly)
                        ? 0
                        : dayDelta)
                case final target when target >= 0 && target < count)
              _dragGhost(
                width,
                DragState(
                  task: e.task,
                  sourceDayIndex: index,
                  grabDy: 0,
                  dayIndex: target,
                  startHour: e.task.hasManyTimes
                      ? e.task.startHour!
                      : clampStartWithin(
                          e.task.startHour! + hourDelta,
                          e.task.spanHours,
                          dayStart: _m.dayStart,
                          dayEnd: _m.dayEnd,
                        ),
                ),
              ),
    ];
  }

  /// Günün bu haftadaki sırası. Gün farkı saatle değil takvimle sayılıyor:
  /// yaz saati geçişinde iki gece yarısı arası 23 saat sürer.
  int? _dayIndexOf(DateTime day) {
    final d = Task.dayKey(day);
    final m = Task.dayKey(widget.monday);
    return (d.difference(m).inHours / 24).round();
  }

  Widget _dragGhost(double canvasWidth, DragState drag) {
    final columnWidth = _columnWidth(canvasWidth);
    final end = drag.startHour + drag.task.spanHours;
    // Bölünmüş işin hayaleti de parçalı: bırakınca nereye oturacağı belli
    // olsun. Saat rozeti ilk parçada, işin başı ve sonu.
    if (drag.task.hasGaps) {
      final segs = drag.task.segmentsAt(drag.startHour);
      return Positioned.fill(
        child: IgnorePointer(
          child: Stack(
            children: [
              for (var i = 0; i < segs.length; i++)
                Positioned(
                  left: drag.dayIndex * columnWidth + 2,
                  top: _m.yFor(segs[i].$1),
                  width: columnWidth - 4,
                  height: math.max(
                    i == 0 ? 30.0 : 12.0,
                    (segs[i].$2 - segs[i].$1) * _m.hourHeight - 1,
                  ),
                  child: DragPreview(
                    task: drag.task,
                    label: i == 0
                        ? '${Task.formatTime(drag.startHour)} – '
                              '${Task.formatTime(end)}'
                        : '',
                  ),
                ),
            ],
          ),
        ),
      );
    }
    return Positioned(
      left: drag.dayIndex * columnWidth + 2,
      top: _m.yFor(drag.startHour),
      width: columnWidth - 4,
      height: math.max(30.0, drag.task.durationHours * _m.hourHeight - 1),
      child: IgnorePointer(
        child: DragPreview(
          task: drag.task,
          label: '${Task.formatTime(drag.startHour)} – ${Task.formatTime(end)}',
        ),
      ),
    );
  }

  /// Kırmızı "şu an" çizgisi: nokta bugünün sütununda, çizgi haftanın tamamında
  /// (Google Takvim'deki davranış).
  Widget _nowIndicator(AppPalette c, double canvasWidth, int todayIndex) {
    final columnWidth = _columnWidth(canvasWidth);
    final y = _m.yFor(hourOfDay(_now));
    if (y < 0 || y > _m.totalHeight) return const SizedBox.shrink();

    return Positioned(
      top: y - 5,
      left: 0,
      right: 0,
      height: 10,
      child: IgnorePointer(
        child: Stack(
          children: [
            Positioned(
              top: 4.5,
              left: 0,
              right: 0,
              child: Container(
                height: 1.5,
                decoration: BoxDecoration(color: c.nowLine),
              ),
            ),
            Positioned(
              top: 0,
              left: todayIndex * columnWidth - 1,
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: c.nowLine,
                  shape: BoxShape.circle,
                  // Halka, altındaki ızgara yaprağının rengiyle "kesip" noktayı
                  // çizgiden ayırır.
                  border: Border.all(color: c.surface, width: 1.5),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Izgarada çizilecek bir parça: tek seferlik işte işin kendisi, çoklu saatte
/// bir tekrar, bölünmüş işte bir parça.
class _Part {
  _Part(this.task, this.start, this.end, this.index, this.count);

  final Task task;
  final double start;

  /// Bölünmüş işte parçanın sonu; değilse null (süreden hesaplanır).
  final double? end;
  final int index;
  final int count;
}
