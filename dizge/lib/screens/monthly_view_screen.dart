import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/due_labels.dart';
import '../core/holidays.dart';
import '../core/navigation_controller.dart';
import '../core/pool_panel_controller.dart';
import '../core/screen_shape.dart';
import '../core/special_days.dart';
import '../core/task_selection.dart';
import '../data/app_store.dart';
import '../models/task.dart';
import '../theme.dart';
import '../widgets/cancel_action.dart';
import '../widgets/due_badge.dart';
import '../widgets/ink_layer.dart';
import '../widgets/ink_targets.dart';
import '../widgets/owner_avatar.dart';
import '../widgets/page_swipe.dart';
import '../widgets/pressable.dart';
import '../widgets/quick_add_sheet.dart';
import '../widgets/selection/marquee.dart';
import '../widgets/selection/selection_bar.dart';
import '../widgets/selection/selection_scope.dart';
import '../widgets/special_day_strip.dart';
import '../widgets/task_editor_sheet.dart';
import '../widgets/undo_toast.dart';
import 'week/pool_panel.dart';

class MonthlyViewScreen extends ConsumerStatefulWidget {
  /// Açılışta gösterilecek ay (o ayın herhangi bir günü). Boşsa içinde
  /// bulunulan ay.
  final DateTime? initialMonth;
  const MonthlyViewScreen({super.key, this.initialMonth});

  @override
  ConsumerState<MonthlyViewScreen> createState() => _MonthlyViewScreenState();
}

/// Ayı tek bir tam sayıya indirger: `2026-08` → `24319`.
///
/// `PageView`'in sayfa numarası bu. Eskiden sayfa numarası ayın sıra numarası
/// (0–11) idi ve yıl ekranın dışından geliyordu; ızgara **12 sayfada
/// bitiyordu**, yani Aralık'tan Ocak'a geçmenin yolu yoktu. Yıl da sayfa
/// numarasının içine girince sınır kendiliğinden kalktı.
int monthIndexOf(DateTime d) => d.year * 12 + d.month - 1;

/// [monthIndexOf]'un tersi: sayfa numarasından ayın ilk günü.
DateTime monthOfIndex(int index) => DateTime(index ~/ 12, index % 12 + 1);

class _MonthlyViewScreenState extends ConsumerState<MonthlyViewScreen> {
  late final int _initialPage = monthIndexOf(
    widget.initialMonth ?? DateTime.now(),
  );

  late final PageController _pageController = PageController(
    initialPage: _initialPage,
  );

  /// Başlığın gösterdiği ay. Sayfa numarasını ayrıca tutuyoruz çünkü başlık
  /// artık `PageView`'in **dışında**: içerideyken her ayın kendi kopyası
  /// vardı, oklar yatayda kayıyor ve hafta satırı ayla birlikte sürükleniyordu.
  late int _page = _initialPage;

  static const List<String> _months = [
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

  /// Doğrudan büyük harfli: Dart'ın toUpperCase'i Türkçe 'i' -> 'İ' yapmaz.
  static const List<String> _weekDays = [
    'PZT',
    'SAL',
    'ÇAR',
    'PER',
    'CUM',
    'CMT',
    'PAZ',
  ];

  /// Ctrl + tıkla ya da kutu çizerek seçilen işler (çoklu seçim planı S3).
  /// Ay değişince bırakılır.
  final TaskSelection _selection = TaskSelection();

  @override
  void initState() {
    super.initState();
    // Çubuk ve "Hızlı ekle" düğmesi seçime göre değişiyor.
    _selection.addListener(_onSelectionChanged);
  }

  void _onSelectionChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _selection
      ..removeListener(_onSelectionChanged)
      ..dispose();
    _pageController.dispose();
    super.dispose();
  }

  /// İlk dokunuşta seçilen gün; ikinci dokunuş o günü açar.
  DateTime? _selectedDay;

  /// Bu genişliğin altında ay ikiye bölünür: üstte sıkı ızgara, altta seçili
  /// günün listesi (mobil düzen planı K5-A). ~50 dp'lik hücreye işin adı
  /// sığmıyordu; ad artık alttaki listede tam yazılıyor.
  static const double _splitMaxWidth = 600;

  /// Bölünmüş düzende bir hafta satırının yüksekliği. Izgara her ay altı
  /// satırlık yer ayırır ki ay değişirken alttaki liste zıplamasın.
  static const double _splitRowHeight = 56;

  bool get _split => MediaQuery.sizeOf(context).width < _splitMaxWidth;

  /// Vurgulanan gün. Bölünmüş düzende hep bir gün seçili: alttaki liste boş
  /// bir "gün seçin" yazısıyla açılmasın, bugünle açılsın.
  DateTime? get _shownSelection =>
      _selectedDay ?? (_split ? Task.dayKey(DateTime.now()) : null);

  /// Ay değişti. Bölünmüş düzende seçim yeni aya taşınır — alttaki liste
  /// başka bir ayın gününü gösterip ızgarayla çelişmesin.
  void _onPageChanged(int page) {
    // Görünmeyen ayda kalan seçim, Delete'e basınca görünmeyen işleri silerdi.
    _selection.clear();
    setState(() {
      _page = page;
      final sel = _shownSelection;
      final shown = monthOfIndex(page);
      if (_split &&
          (sel == null || sel.year != shown.year || sel.month != shown.month)) {
        final today = DateTime.now();
        _selectedDay = monthIndexOf(today) == page ? Task.dayKey(today) : shown;
      }
    });
  }

  /// Ay değiştirir. Ölçüt denetleyicinin kendi sayfası: kaydırmanın ortasında
  /// oka basılırsa hedef, başlığın gösterdiği aydan değil gerçekten
  /// bulunulan yerden hesaplanmalı.
  void _shift(int months) =>
      _goToPage((_pageController.page?.round() ?? _page) + months);

  void _goToPage(int page) => _pageController.animateToPage(
    page,
    duration: Motion.base,
    curve: Motion.curve,
  );

  /// İki aşamalı seçim: önce gün vurgulanır, sonra açılır.
  ///
  /// İş seçiliyken hücre boşluğuna tık yalnız seçimi bırakır (haftalıktaki
  /// kural); Ctrl'li tık hiçbir şey yapmaz.
  void _tapDay(DateTime date) {
    if (selectionModifierHeld) return;
    if (_selection.isNotEmpty) return _selection.clear();
    final sel = _shownSelection;
    if (sel != null && DateUtils.isSameDay(sel, date)) {
      _openDay(date);
    } else {
      setState(() => _selectedDay = date);
    }
  }

  // Gün de ayın üstüne binen bir rota değil, kabuğun bir alt kademesi.
  void _openDay(DateTime date) =>
      ref.read(navigationProvider.notifier).openDay(date);

  /// Hücredeki bir iş satırına dokunuldu: o günü tamamla / geri al.
  void _toggleTask(Task task, DateTime day) =>
      ref.read(appStoreProvider).setTaskDone(task, day, !task.isDoneOn(day));

  /// Satırın menüsünden "Bugün iptal" seçildi: o günü iptal et / geri al.
  void _cancelTask(Task task, DateTime day) => toggleCancelOn(
    context,
    ref.read(appStoreProvider),
    task,
    day,
    source: 'month',
  );

  /// Bir iş başka bir günün hücresine bırakıldı (plan H2).
  ///
  /// Havuzdan gelen iş takvime iner; takvimdeki iş yalnız gününü değiştirir,
  /// saati olduğu gibi kalır.
  void _dropOnDay(Task task, DateTime day) {
    final store = ref.read(appStoreProvider);
    // Seçili satır sürüklendi (S4): seçimin hepsi aynı gün farkıyla kayar,
    // saatler yerinde. Rutinler aylıkta kımıldamaz (plan H2).
    if (!task.inPool &&
        _selection.length > 1 &&
        _selection.contains(task, task.date)) {
      final delta =
          (Task.dayKey(day).difference(Task.dayKey(task.date)).inHours / 24)
              .round();
      shiftSelection(
        context,
        store,
        _selection,
        dayDelta: delta,
        hourDelta: 0,
        includeRoutines: false,
      );
      return;
    }
    if (task.inPool) {
      store.pullFromPool(task, toDay: day);
      offerUndo(context, 'Takvime kondu', () => store.moveToPool(task));
      return;
    }
    final from = task.date;
    store.moveTaskToDay(task, day);
    offerUndo(context, 'İş taşındı', () => store.moveTaskToDay(task, from));
  }

  Future<void> _openRoutines() => showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (_) => const _RoutinesSheet(),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final DateTime today = DateTime.now();
    // Store'u izle: hücrelerdeki iş noktaları her mutasyonda tazelensin.
    final store = ref.watch(appStoreProvider);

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

    final screen = Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        // Havuz ayın yanında (plan D6): ayın bütün günlerini görerek dağıtmak.
        child: Row(
          children: [
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(child: _monthColumn(c, today, store)),
                  Positioned(
                    left: S.lg,
                    right: S.lg,
                    bottom: S.lg,
                    child: Center(child: SelectionBar(store: store)),
                  ),
                ],
              ),
            ),
            _poolSide(),
          ],
        ),
      ),
      // Seçim varken çubuk aynı köşeye iniyor; iki birincil eylem yarışmasın.
      floatingActionButton: _selection.isNotEmpty
          ? null
          : Pressable(
              child: FloatingActionButton(
                onPressed: () => showQuickAdd(
                  context,
                  date: _selectedDay ?? Task.dayKey(DateTime.now()),
                ),
                tooltip: 'Hızlı ekle',
                child: const Icon(Ic.plus, size: I.lg),
              ),
            ),
    );

    return SelectionShortcuts(
      selection: _selection,
      store: store,
      selectAll: () => _monthEntries(store),
      // Odak zincirine giriş: hiçbir şey odaklı değilken Esc/Delete buraya
      // ulaşsın.
      child: Focus(
        autofocus: true,
        child: SelectionScope(
          selection: _selection,
          // Kalem modunda farenin sol tuşu yazıyor.
          marquee: !ref.watch(inkModeProvider),
          child: screen,
        ),
      ),
    );
  }

  /// Gösterilen ayın bütün işleri (Ctrl+A), hücrelerdeki süzgeçle.
  List<SelectedTask> _monthEntries(AppStore store) {
    final shown = monthOfIndex(_page);
    final days = DateUtils.getDaysInMonth(shown.year, shown.month);
    return [
      for (var d = 1; d <= days; d++)
        for (final t in _tasksOn(store, DateTime(shown.year, shown.month, d)))
          (task: t, day: DateTime(shown.year, shown.month, d)),
    ];
  }

  /// Genişte havuz paneli ya da şeridi; darda hiçbiri (haftalıktaki eşik).
  Widget _poolSide() {
    if (MediaQuery.sizeOf(context).width < 900) return const SizedBox.shrink();
    final pooled = ref.watch(poolProvider);
    final open = ref.watch(poolPanelOpenProvider);
    final store = ref.read(appStoreProvider);

    if (!open) {
      return PoolRail(
        count: pooled.length,
        onExpand: () => ref.read(poolPanelOpenProvider.notifier).set(true),
      );
    }
    return PoolPanel(
      tasks: pooled,
      onCollapse: () => ref.read(poolPanelOpenProvider.notifier).set(false),
      onOpenTask: (task) =>
          showTaskEditor(context, date: task.date, existing: task),
      onRestore: (task) {
        store.pullFromPool(task);
        offerUndo(context, 'Takvime kondu', () => store.moveToPool(task));
      },
      onComplete: (task) => completeFromPool(context, store, task),
      onAdd: store.addToPool,
      onInk: inkPool(store),
    );
  }

  Widget _monthColumn(AppPalette c, DateTime today, AppStore store) {
    final split = _split;
    final holidays = ref.watch(holidaysProvider);
    // Sayfa sayısı yok: takvimin ne sonu var ne başı. Sayfalar tembel
    // kurulduğu için sınırsızlığın bedeli de sıfır.
    final pages = PageView.builder(
      controller: _pageController,
      onPageChanged: _onPageChanged,
      itemBuilder: (context, index) {
        final shown = monthOfIndex(index);
        final daysInMonth = DateUtils.getDaysInMonth(shown.year, shown.month);
        final leading = DateTime(shown.year, shown.month, 1).weekday - 1;
        final weeks = ((leading + daysInMonth) / 7).ceil();

        return Padding(
          padding: split
              ? const EdgeInsets.symmetric(horizontal: S.sm)
              : const EdgeInsets.fromLTRB(S.lg, 0, S.lg, S.lg),
          child: _Grid(
            weeks: weeks,
            leading: leading,
            daysInMonth: daysInMonth,
            year: shown.year,
            month: shown.month,
            today: today,
            selectedDay: _shownSelection,
            store: store,
            compact: split,
            marksOf: (day) =>
                dayMarksOn(day, tasks: store.tasks, holidays: holidays),
            onTapDay: _tapDay,
            onToggleTask: _toggleTask,
            onCancelTask: _cancelTask,
            onDropTask: _dropOnDay,
          ),
        );
      },
    );

    return PageSwipe(
      onSwipe: _shift,
      child: Column(
        children: [
          // Başlık ve hafta satırı `PageView`'in **dışında**: içerideyken
          // her ayın kendi kopyası vardı ve gün adları ayla birlikte
          // yatayda sürükleniyordu.
          _header(c, monthOfIndex(_page), today),
          _weekHeader(c),
          if (!split)
            Expanded(child: pages)
          else ...[
            SizedBox(height: _splitRowHeight * 6, child: pages),
            Divider(height: S.lg, color: c.lineSoft),
            Expanded(
              child: _DayList(
                day: _shownSelection!,
                store: store,
                marks: dayMarksOn(
                  _shownSelection!,
                  tasks: store.tasks,
                  holidays: holidays,
                ),
                onToggleTask: _toggleTask,
                onCancelTask: _cancelTask,
                onOpenDay: _openDay,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _header(AppPalette c, DateTime shown, DateTime today) {
    final onThisMonth = shown.year == today.year && shown.month == today.month;
    // Telefonda başlık tek satır (plan K4): üstte zaten uygulama çubuğu var,
    // iki büyük başlık üst üste ızgaradan yer çalıyordu.
    final split = _split;

    return Padding(
      padding: EdgeInsets.fromLTRB(S.sm, split ? S.xs : S.md, S.sm, S.xs),
      child: Row(
        children: [
          IconButton(
            icon: Icon(Ic.squaresFour, color: c.inkDim, size: I.md),
            tooltip: '12 ay',
            // Bakılan yılı yanında götürüyor: 2028'in Haziran'ından çıkan
            // kişi 2028'in ızgarasına düşsün, bu yılınkine değil.
            onPressed: () =>
                ref.read(navigationProvider.notifier).openYear(shown.year),
          ),
          IconButton(
            icon: Icon(Ic.caretLeft, color: c.inkDim, size: I.md),
            tooltip: 'Önceki ay',
            onPressed: () => _shift(-1),
          ),
          Expanded(
            child: Column(
              children: [
                Text(
                  '${_months[shown.month - 1]} ${shown.year}',
                  style: split
                      ? Theme.of(context).textTheme.titleLarge
                      : Theme.of(context).textTheme.headlineSmall,
                ),
                if (!(split && onThisMonth)) const SizedBox(height: S.hair),
                // Bu satır iki iş yapıyor ama asla ikisini birden: bulunulan
                // aydayken kaydırmayı öğretiyor, uzaktayken geri dönüş kapısı
                // oluyor. Ayrı bir düğme sırası başlığı iki kat yükseltirdi.
                if (onThisMonth && split)
                  const SizedBox.shrink()
                else if (onThisMonth)
                  Text(
                    'kaydırarak ayları gez',
                    style: TextStyle(color: c.inkFaint, fontSize: T.micro),
                  )
                else
                  _TodayLink(onTap: () => _goToPage(monthIndexOf(today))),
              ],
            ),
          ),
          IconButton(
            icon: Icon(Ic.caretRight, color: c.inkDim, size: I.md),
            tooltip: 'Sonraki ay',
            onPressed: () => _shift(1),
          ),
          IconButton(
            icon: Icon(Ic.repeat, color: c.inkDim, size: I.md),
            tooltip: 'Rutinler',
            onPressed: _openRoutines,
          ),
        ],
      ),
    );
  }

  Widget _weekHeader(AppPalette c) {
    final split = _split;
    return Padding(
      padding: split
          ? const EdgeInsets.fromLTRB(S.sm, S.xs, S.sm, S.xs)
          : const EdgeInsets.fromLTRB(S.lg, S.sm, S.lg, S.sm),
      child: Row(
        children: _weekDays
            .map(
              (d) => Expanded(
                child: Text(
                  d,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: (d == 'CMT' || d == 'PAZ') ? c.inkFaint : c.inkDim,
                    fontSize: T.dense,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            )
            .toList(),
      ),
    );
  }
}

/// Başlığın alt satırındaki "Bugün" dönüşü.
///
/// Düğme kılığında değil bağlantı kılığında: başlığın ipucu satırının yerine
/// geçiyor ve o satırın dikey ritmini bozmaması gerek. Metin küçük ama hedef
/// değil — dokunma alanı metnin çevresinde ayrıca genişletiliyor.
class _TodayLink extends StatelessWidget {
  const _TodayLink({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return Semantics(
      button: true,
      label: 'Bugünün ayına dön',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: S.md,
              vertical: S.hair,
            ),
            child: Text(
              'Bugün',
              style: TextStyle(
                color: c.accent,
                fontSize: T.micro,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Her günün ayrı bir kutu olduğu aylık tablo.
class _Grid extends StatelessWidget {
  final int weeks;
  final int leading;
  final int daysInMonth;
  final int year;
  final int month;
  final DateTime today;
  final DateTime? selectedDay;
  final AppStore store;

  /// Bölünmüş (telefon) düzen: hücrede ad yok, yalnız renk çizgileri.
  final bool compact;

  /// Günün bayram / doğum günü işaretleri (`dayMarksOn`).
  final List<DayMark> Function(DateTime day) marksOf;
  final void Function(DateTime date) onTapDay;

  /// Hucredeki bir is satirina dokunuldu: o gunu tamamla / geri al.
  final void Function(Task task, DateTime day) onToggleTask;

  /// Aynı satıra uzun basıldı: o günü iptal et / iptali geri al.
  final void Function(Task task, DateTime day) onCancelTask;

  /// Bir iş bu ızgaradaki bir güne bırakıldı.
  final void Function(Task task, DateTime day) onDropTask;

  const _Grid({
    required this.weeks,
    required this.leading,
    required this.daysInMonth,
    required this.year,
    required this.month,
    required this.today,
    required this.selectedDay,
    required this.store,
    this.compact = false,
    required this.marksOf,
    required this.onTapDay,
    required this.onToggleTask,
    required this.onCancelTask,
    required this.onDropTask,
  });

  @override
  Widget build(BuildContext context) {
    // Hücre boşluğundan fareyle kutu çizmek (S3); satırların üstünden
    // başlayan sürükleme satırın kendisini taşır.
    return MarqueeSelect(child: _weeks());
  }

  Widget _weeks() {
    return Column(
      children: List.generate(weeks, (w) {
        return Expanded(
          child: Row(
            children: List.generate(7, (dow) {
              final dayNum = w * 7 + dow - leading + 1;
              final inMonth = dayNum >= 1 && dayNum <= daysInMonth;
              final date = inMonth ? DateTime(year, month, dayNum) : null;
              return Expanded(
                // Kalem modunda hücreye yazılan: o güne saatsiz iş (§6).
                child: InkTarget(
                  onText: date == null ? null : inkUntimedDay(store, date),
                  child: _Cell(
                    dayNum: inMonth ? dayNum : null,
                    date: date,
                    store: store,
                    compact: compact,
                    marks: date == null ? const [] : marksOf(date),
                    isWeekend: dow >= 5,
                    isToday: date != null && DateUtils.isSameDay(date, today),
                    isSelected:
                        date != null &&
                        selectedDay != null &&
                        DateUtils.isSameDay(date, selectedDay!),
                    onTap: date == null ? null : () => onTapDay(date),
                    onToggleTask: onToggleTask,
                    onCancelTask: onCancelTask,
                    onDropTask: onDropTask,
                  ),
                ),
              );
            }),
          ),
        );
      }),
    );
  }
}

class _Cell extends StatelessWidget {
  final int? dayNum;
  final DateTime? date;
  final AppStore store;
  final bool compact;

  /// Bayram ya da doğum günü tonu; hücre zemini bu renge çalar.
  /// Bayram / özel gün işaretleri: zemin tonu ve hücrenin tepesinde simge
  /// ile ad. Ton tek başına neyin özel olduğunu söylemiyordu.
  final List<DayMark> marks;
  final bool isWeekend;
  final bool isToday;

  /// İlk dokunuşla seçilmiş gün: vurgulanır ama henüz açılmaz.
  final bool isSelected;
  final VoidCallback? onTap;

  /// Is satirina dokunulunca cagrilir (hucrenin bosluguna degil).
  final void Function(Task task, DateTime day) onToggleTask;

  /// Is satirina uzun basilinca cagrilir.
  final void Function(Task task, DateTime day) onCancelTask;

  final void Function(Task task, DateTime day) onDropTask;

  const _Cell({
    required this.dayNum,
    required this.date,
    required this.store,
    this.compact = false,
    this.marks = const [],
    required this.isWeekend,
    required this.isToday,
    required this.isSelected,
    required this.onTap,
    required this.onToggleTask,
    required this.onCancelTask,
    required this.onDropTask,
  });

  /// Bu hücre sürüklenen işi kabul eder mi?
  ///
  /// Rutin buraya hiç gelmez (sürüklenemiyor); yine de denetim burada da var
  /// ki başka bir kaynaktan gelen rutin sessizce bir güne çakılmasın. Kendi
  /// gününe bırakılan iş reddedilir: satır yerinde bırakıldığında dokunmatikte
  /// hızlı menü açılıyor ve bunun için bırakmanın "kabul edilmemiş" olması
  /// gerekiyor.
  bool _accepts(Task task) {
    if (task.isRoutine) return false;
    if (task.inPool) return true;
    return !DateUtils.isSameDay(task.date, date);
  }

  @override
  Widget build(BuildContext context) {
    // Aya ait olmayan günler kutu almaz; yerleri boş zemin kalır.
    if (dayNum == null) return const SizedBox.shrink();

    final c = context.colors;
    final tasks = _tasksOn(store, date!);

    // Seçili gün en baskın; sonra bayram / doğum günü tonu (yıllıktaki gibi);
    // sonra hafta içi/sonu.
    final base = isWeekend ? c.gridWeekend : c.gridDay;
    final tint = dayTintOf(marks);
    final Color fill = isSelected
        ? c.accentSoft
        : tint != null
        ? Color.alphaBlend(tint.withValues(alpha: kDayTintAlpha), base)
        : base;

    final Color borderColor = isSelected
        ? c.accent
        : isToday
        ? c.accent.withValues(alpha: 0.5)
        : c.lineSoft;

    return DragTarget<Task>(
      onWillAcceptWithDetails: (details) => _accepts(details.data),
      onAcceptWithDetails: (details) => onDropTask(details.data, date!),
      builder: (context, candidates, _) {
        final hovered = candidates.isNotEmpty;
        return _body(c, tasks, fill, borderColor, hovered);
      },
    );
  }

  Widget _body(
    AppPalette c,
    List<Task> tasks,
    Color fill,
    Color borderColor,
    bool hovered,
  ) {
    return Builder(
      builder: (context) => GestureDetector(
        // Kutu çizildiyse bu tık onun bitişi: günü seçmesin.
        onTap: onTap == null
            ? null
            : () {
                if (!MarqueeSelect.consumedTap(context)) onTap!();
              },
        child: _cellBox(c, tasks, fill, borderColor, hovered),
      ),
    );
  }

  Widget _cellBox(
    AppPalette c,
    List<Task> tasks,
    Color fill,
    Color borderColor,
    bool hovered,
  ) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: AnimatedContainer(
        duration: Motion.base,
        curve: Motion.curve,
        margin: EdgeInsets.all(compact ? S.hair : S.xs),
        decoration: BoxDecoration(
          // Bırakma hedefi haftalık ızgaradakiyle aynı tonda: kullanıcı
          // "buraya düşecek" rengini bir kez öğreniyor.
          color: hovered ? c.dropTarget : fill,
          borderRadius: R.radiusSm,
          border: Border.all(
            color: hovered ? c.accent : borderColor,
            width: (isSelected || hovered) ? 1.5 : 1,
          ),
          boxShadow: isSelected || isToday ? c.shadowSm : null,
        ),
        // Telefonda yatay iç boşluk incecik: hücre ~50 dp, numara ile "+N"
        // yan yana ancak böyle sığıyor.
        padding: compact
            ? const EdgeInsets.symmetric(horizontal: S.hair, vertical: S.xs)
            : const EdgeInsets.all(S.xs),
        child: compact
            ? _compactContent(c, tasks)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _dayNumber(c),
                      if (marks.isNotEmpty) ...[
                        const SizedBox(width: S.xs),
                        Expanded(child: _markLabel()),
                      ],
                    ],
                  ),
                  const SizedBox(height: S.xs),
                  // Sığmayan işler kesik yarım satır olarak değil "+N"
                  // olarak görünür (plan M4); tamamı gün görünümünde.
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, box) => _rows(c, tasks, box),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  /// Bir iş satırının (ve son gün satırının) aşağı yukarı yüksekliği. "+N"
  /// kararı buna göre veriliyor; tahmin kaçarsa en kötü son satır kırpılır.
  static const double _rowExtent = 22;

  /// Bölünmüş düzende en fazla bu kadar çizgi; fazlası "+N".
  static const int _compactMaxBars = 3;

  Widget _dayNumber(AppPalette c) => AnimatedContainer(
    duration: Motion.fast,
    width: 20,
    height: 20,
    alignment: Alignment.center,
    decoration: isToday
        ? BoxDecoration(color: c.accent, borderRadius: R.radiusXs)
        : null,
    child: Text(
      '$dayNum',
      style: TextStyle(
        color: isToday ? c.onAccent : (isWeekend ? c.inkFaint : c.ink),
        fontSize: T.micro,
        fontWeight: isToday ? FontWeight.w700 : FontWeight.w600,
      ),
    ),
  );

  /// Geniş hücrenin satırları; sığmayanlar tek bir "+N" satırına iner.
  Widget _rows(AppPalette c, List<Task> tasks, BoxConstraints box) {
    // Son günler önce: iş o günde durmasa da (havuzda ya da başka günde)
    // "bugün şunun son günü" en üstte okunsun.
    final rows = <Widget>[
      for (final t in store.tasksDueOn(date!))
        if (!t.occursOn(date!)) _DueLine(task: t),
      ...tasks.map((t) => _entry(c, t, date!)),
    ];
    final fit = (box.maxHeight / _rowExtent).floor();
    final overflow = rows.length > fit;
    final kept = overflow ? rows.take(fit > 1 ? fit - 1 : 0).toList() : rows;
    return ListView(
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        ...kept,
        if (overflow) _MoreLabel(count: rows.length - kept.length),
      ],
    );
  }

  /// Telefondaki hücre: gün numarası ve iş başına bir renk çizgisi.
  ///
  /// Ad yok, çünkü ~50 dp'ye sığmıyordu; ad alttaki listede. Fazlası ve son
  /// gün işareti numaranın yanında, çizgilerin altında değil — altta
  /// olsalardı 56 dp'lik satıra sığmazlardı.
  /// Günün ilk işaretinin simgesi ve adı; birden fazlaysa hepsi ipucunda.
  Widget _markLabel() {
    final m = marks.first;
    return Tooltip(
      message: marks.map((m) => m.title).join('\n'),
      child: Row(
        children: [
          Icon(m.icon, size: T.dense, color: m.color),
          const SizedBox(width: S.hair),
          Flexible(
            child: Text(
              marks.length > 1 ? '${m.title} +${marks.length - 1}' : m.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: m.color,
                fontSize: T.micro,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _compactContent(AppPalette c, List<Task> tasks) {
    final hasDue = store.tasksDueOn(date!).any((t) => !t.occursOn(date!));
    final extra = tasks.length - _compactMaxBars;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _dayNumber(c),
            if (marks.isNotEmpty)
              Tooltip(
                message: marks.map((m) => m.title).join('\n'),
                child: Icon(
                  marks.first.icon,
                  size: T.dense,
                  color: marks.first.color,
                ),
              ),
            const Spacer(),
            if (extra > 0)
              Flexible(child: _MoreLabel(count: extra, bare: true)),
            if (hasDue) Icon(Ic.flagFill, size: T.dense, color: c.accent),
          ],
        ),
        const SizedBox(height: S.hair),
        for (final t in tasks.take(_compactMaxBars))
          Container(
            height: S.xs,
            margin: const EdgeInsets.only(bottom: S.hair),
            decoration: BoxDecoration(
              color: (t.isDoneOn(date!) || t.isSkippedOn(date!))
                  ? c.lineSoft
                  : t.color,
              borderRadius: R.radiusHair,
            ),
          ),
      ],
    );
  }

  /// Aylık ızgarada tek satırlık iş kaydı. Rutinler ↻ işaretli.
  ///
  /// Satırın kendisi bir onay kutusu: dokunmak işi o gün için tamamlar.
  /// Eskiden hücrenin tamamı tek bir dokunuş hedefiydi ve aylık takvimde
  /// yapılabilen tek şey günü açmaktı — tek bir işe hiç ulaşılamıyordu.
  ///
  /// Hücrenin boşluğu eski davranışında: bir dokunuş seçer, ikincisi günü
  /// açar. İki hedef üst üste binmiyor çünkü satır dokunuşu yutuyor.
  Widget _entry(AppPalette c, Task task, DateTime day) {
    return _TaskBox(
      task: task,
      day: day,
      onToggleTask: onToggleTask,
      onCancelTask: onCancelTask,
    );
  }
}

class _TaskBox extends StatefulWidget {
  final Task task;
  final DateTime day;
  final void Function(Task task, DateTime day) onToggleTask;
  final void Function(Task task, DateTime day) onCancelTask;

  /// Alttaki gün listesinin satırı: büyük dokunma hedefi, okunur yazı, saat.
  /// Hücredeki satırla aynı davranış (dokun = tamamla, uzun bas = menü ya da
  /// sürükle) ki telefon ile masaüstü ayrı kurallar öğretmesin.
  final bool roomy;

  const _TaskBox({
    required this.task,
    required this.day,
    required this.onToggleTask,
    required this.onCancelTask,
    this.roomy = false,
  });

  @override
  State<_TaskBox> createState() => _TaskBoxState();
}

class _TaskBoxState extends State<_TaskBox> {
  bool _hovered = false;

  bool get roomy => widget.roomy;

  /// Sürüklemenin başladığı andaki küresel köşe. Dokunmatikte "uzun bas,
  /// kıpırdamadan bırak" hızlı menüyü açıyor (plan H3); bırakılan yerin buna
  /// yakın olup olmadığı o kararı veriyor.
  Offset? _dragOrigin;

  /// Bu kadar pikselden az kayan bırakma "kıpırdamadı" sayılır.
  static const double _stillSlop = 12;

  /// Dokunmatik mi? Fare varken sürükleme anında başlıyor; parmakta düz
  /// sürükleme ay kaydırmasıyla çakışacağı için uzun basma bekleniyor.
  static bool get _touch =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  void _onDragStarted() {
    final box = context.findRenderObject() as RenderBox?;
    _dragOrigin = box?.localToGlobal(Offset.zero);
  }

  void _onDragEnd(DraggableDetails details) {
    final origin = _dragOrigin;
    _dragOrigin = null;
    if (!_touch || details.wasAccepted || origin == null || !mounted) return;
    if ((details.offset - origin).distance < _stillSlop) {
      _showQuickActions(context);
    }
  }

  /// Uzun basış (masaüstünde sağ tık): satırın bütün eylemleri.
  ///
  /// Kısa dokunuş en sık istenen şeyi — tamamlamayı — yapıyor; iptal ve
  /// düzenleme daha seyrek, hücrede de onlara ayrı hedef açacak yer yok.
  /// "Tamamla" menüde de var ki uzun basan kişi aradığını bulsun.
  void _showQuickActions(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) {
        final c = ctx.colors;
        final done = widget.task.isDoneOn(widget.day);
        final cancelled = widget.task.isSkippedOn(widget.day);

        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: Icon(
                  done ? Ic.arrowUUpLeft : Ic.checkCircleFill,
                  color: done ? c.inkDim : c.accent,
                ),
                title: Text(done ? 'Tamamlanmayı geri al' : 'Tamamla'),
                onTap: () {
                  Navigator.pop(ctx);
                  widget.onToggleTask(widget.task, widget.day);
                },
              ),
              ListTile(
                leading: Icon(
                  cancelIcon(cancelled),
                  color: cancelled ? c.inkDim : c.danger,
                ),
                title: Text(cancelLabel(cancelled)),
                onTap: () {
                  Navigator.pop(ctx);
                  widget.onCancelTask(widget.task, widget.day);
                },
              ),
              ListTile(
                leading: Icon(Ic.pencilSimple, color: c.inkDim),
                title: const Text('Düzenle'),
                onTap: () {
                  Navigator.pop(ctx);
                  showTaskEditor(
                    context,
                    date: widget.day,
                    existing: widget.task,
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final done = widget.task.isDoneOn(widget.day);
    final cancelled = widget.task.isSkippedOn(widget.day);
    final tag = c.tag(widget.task.color);
    // Rutin aylıkta sürüklenmez (plan H2); uzun basması hızlı menüde kalır.
    final draggable = !widget.task.isRoutine;
    // Çoklu seçim (plan §3): Ctrl + tık tamamlamaz, seçer.
    final selection = SelectionScope.maybeOf(context);
    final selected = selection?.contains(widget.task, widget.day) ?? false;

    final row = Semantics(
      checked: done,
      label: widget.task.title,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (selection != null && selectionModifierHeld) {
              return selection.toggle(widget.task, widget.day);
            }
            widget.onToggleTask(widget.task, widget.day);
          },
          // Dokunmatikte sürüklenebilen satırın uzun basması sürüklemenin;
          // menü orada "kıpırdamadan bırak"la açılıyor ([_onDragEnd]).
          onLongPress: (draggable && _touch)
              ? null
              : () => _showQuickActions(context),
          onSecondaryTap: () => _showQuickActions(context),
          child: Container(
            margin: EdgeInsets.only(bottom: roomy ? S.xs : S.hair),
            constraints: BoxConstraints(minHeight: roomy ? 44 : 0),
            padding: roomy
                ? const EdgeInsets.symmetric(horizontal: S.sm)
                : const EdgeInsets.symmetric(
                    horizontal: S.xs,
                    vertical: S.hair,
                  ),
            decoration: BoxDecoration(
              color: (done || cancelled) ? Colors.transparent : tag.fill,
              borderRadius: R.radiusXs,
              border: Border.all(
                color: selected
                    ? c.accent
                    : (done || cancelled)
                    ? c.lineSoft
                    : Colors.transparent,
                // Seçim yalnız renkle anlatılmasın: çerçeve kalınlaşıyor.
                width: selected ? 2 : 1,
              ),
            ),
            child: Row(
              children: [
                if (!done && !cancelled && !_hovered)
                  Container(
                    width: 3,
                    height: roomy ? 18 : 12,
                    margin: const EdgeInsets.only(right: S.xs),
                    decoration: BoxDecoration(
                      color: widget.task.color,
                      borderRadius: R.radiusHair,
                    ),
                  ),
                // Bitmiş/iptal işte işaret hep görünüyor: bilgi yalnız
                // üstü çizili yazıya bağlı kalmasın (WCAG 1.4.1). Açık işte
                // yalnız fare üstündeyken — satırın bir onay kutusu olduğunu
                // söylüyor.
                // Listede işaret hep görünür: parmakta "üstüne gelme" yok ve
                // satırın bir onay kutusu olduğunu başka hiçbir şey söylemiyor.
                if (_hovered || done || cancelled || roomy)
                  Padding(
                    padding: const EdgeInsets.only(right: S.xs),
                    child: Icon(
                      done
                          ? Ic.checkCircleFill
                          // İptal edilen gün ✓ değil ↷: "yapıldı" ile
                          // "bugünlük geçildi" aynı işaretle anlatılamaz.
                          : (cancelled ? cancelIcon(false) : Ic.circle),
                      size: roomy ? I.sm : I.xs,
                      color: done
                          ? c.inkFaint
                          : (cancelled ? c.danger : tag.text),
                    ),
                  ),
                Expanded(
                  child: Text(
                    widget.task.isRoutine
                        ? '↻ ${widget.task.title}'
                        : widget.task.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: (done || cancelled) ? c.inkFaint : tag.text,
                      fontSize: roomy ? T.body : T.dense,
                      fontWeight: FontWeight.w600,
                      decoration: (done || cancelled)
                          ? TextDecoration.lineThrough
                          : null,
                      decorationColor: c.inkFaint,
                    ),
                  ),
                ),
                // Sahiplik rozeti (Y4.4d). Hücre dar olduğu için satırın
                // **sonunda**: başa koymak, zaten tek satıra sığmayan
                // başlıktan bir parça daha alırdı. Kişisel bağlamda kendini
                // gizler.
                if (roomy && widget.task.startHour != null) ...[
                  const SizedBox(width: S.sm),
                  Text(
                    Task.formatTime(widget.task.startHour!),
                    style: TextStyle(color: c.inkDim, fontSize: T.caption),
                  ),
                ],
                // Son gün (S4): hücre dar, yalnız ⚑ — metin ipucunda.
                if (showsDue(widget.task)) ...[
                  const SizedBox(width: S.xs),
                  DueBadge(task: widget.task, compact: true, color: tag.text),
                ],
                if (widget.task.ownerId != null) ...[
                  const SizedBox(width: S.xs),
                  OwnerAvatar(ownerId: widget.task.ownerId, size: I.xs),
                ],
              ],
            ),
          ),
        ),
      ),
    );

    // Kutu çizme bu satırı bulabilsin; kutu satırın üstünden başlamaz.
    return SelectableItem(
      task: widget.task,
      day: widget.day,
      child: draggable ? _draggable(row) : row,
    );
  }

  Widget _draggable(Widget row) {
    final feedback = _MonthDragFeedback(task: widget.task);
    final ghost = Opacity(opacity: 0.3, child: row);
    if (_touch) {
      return LongPressDraggable<Task>(
        data: widget.task,
        feedback: feedback,
        childWhenDragging: ghost,
        onDragStarted: _onDragStarted,
        onDragEnd: _onDragEnd,
        child: row,
      );
    }
    return Draggable<Task>(
      data: widget.task,
      feedback: feedback,
      childWhenDragging: ghost,
      child: row,
    );
  }
}

/// Bir günün işleri, grup süzgecinden geçmiş. Hücre de alttaki liste de
/// aynı listeyi göstersin diye tek yerde.
List<Task> _tasksOn(AppStore store, DateTime day) {
  final tasks = store.tasksForDate(day);
  if (store.activeGroupId == '*all*') return tasks;
  return tasks.where((t) => t.groupId == store.activeGroupId).toList();
}

/// Sığmayan işlerin sayısı: "+3".
class _MoreLabel extends StatelessWidget {
  const _MoreLabel({required this.count, this.bare = false});

  final int count;

  /// Telefon hücresinde numaranın yanında, boşluksuz.
  final bool bare;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      label: '$count iş daha',
      excludeSemantics: true,
      child: Padding(
        padding: bare
            ? const EdgeInsets.only(right: S.hair)
            : const EdgeInsets.symmetric(horizontal: S.xs),
        child: Text(
          '+$count',
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.clip,
          style: TextStyle(
            color: c.inkDim,
            fontSize: T.dense,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

/// Telefonda ayın altındaki seçili günün listesi (plan K5-A).
///
/// Hücrede adı sığmayan işler burada tam adlarıyla. Satırlar hücredekiyle
/// aynı `_TaskBox`: dokun = tamamla, uzun bas = menü; uzun basıp sürüklemek
/// işi üstteki ızgarada başka bir güne taşır.
class _DayList extends StatelessWidget {
  const _DayList({
    required this.day,
    required this.store,
    this.marks = const [],
    required this.onToggleTask,
    required this.onCancelTask,
    required this.onOpenDay,
  });

  final DateTime day;
  final AppStore store;

  /// Günün bayram ve özel gün işaretleri: başlığın altında adlarıyla. Varken
  /// gün "boş" sayılmaz — 19 Mart arifesi "Bu gün boş" demesin.
  final List<DayMark> marks;
  final void Function(Task task, DateTime day) onToggleTask;
  final void Function(Task task, DateTime day) onCancelTask;
  final void Function(DateTime day) onOpenDay;

  static const _weekdays = [
    'Pazartesi',
    'Salı',
    'Çarşamba',
    'Perşembe',
    'Cuma',
    'Cumartesi',
    'Pazar',
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tasks = _tasksOn(store, day);
    final due = [
      for (final t in store.tasksDueOn(day))
        if (!t.occursOn(day)) t,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(S.lg, 0, S.sm, S.xs),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${day.day} '
                  '${_MonthlyViewScreenState._months[day.month - 1]}, '
                  '${_weekdays[day.weekday - 1]}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: c.ink,
                    fontSize: T.strong,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => onOpenDay(day),
                child: const Text('Günü aç'),
              ),
            ],
          ),
        ),
        if (marks.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(S.lg, 0, S.lg, S.sm),
            child: Wrap(
              spacing: S.sm,
              runSpacing: S.xs,
              children: [for (final m in marks) DayMarkPill(mark: m, day: day)],
            ),
          ),
        Expanded(
          child: (tasks.isEmpty && due.isEmpty)
              ? Padding(
                  padding: const EdgeInsets.symmetric(horizontal: S.lg),
                  child: Text(
                    marks.isEmpty
                        ? 'Bu gün boş. Eklemek için +'
                        : 'Eklemek için +',
                    style: TextStyle(color: c.inkFaint, fontSize: T.body),
                  ),
                )
              : ListView(
                  // Alt boşluk kayan "+" düğmesi için: son satır onun altında
                  // kalmasın.
                  padding: const EdgeInsets.fromLTRB(S.lg, 0, S.lg, S.fabGap),
                  children: [
                    for (final t in due) _DueLine(task: t),
                    for (final t in tasks)
                      _TaskBox(
                        task: t,
                        day: day,
                        roomy: true,
                        onToggleTask: onToggleTask,
                        onCancelTask: onCancelTask,
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

/// Aylık hücrede "bu gün şunun son günü" satırı (S4).
///
/// İşin kendisi değil, işaretidir: iş havuzda ya da başka bir günde olabilir.
/// Dokunmak düzenleyiciyi açar — oradan güne konur ya da son gün değişir.
class _DueLine extends StatelessWidget {
  const _DueLine({required this.task});

  final Task task;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final overdue = task.dueState(DateTime.now()) == DueState.overdue;
    final tint = overdue ? c.danger : c.accent;

    return Semantics(
      button: true,
      label: '${task.title}, $kDueName',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () => showTaskEditor(context, date: task.date, existing: task),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: S.xs,
              vertical: S.hair,
            ),
            child: Row(
              children: [
                Icon(Ic.flagFill, size: I.xs, color: tint),
                const SizedBox(width: S.xs),
                Expanded(
                  child: Text(
                    task.title.isEmpty ? 'Başlıksız' : task.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: tint,
                      fontSize: T.dense,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Aylıkta sürüklenen satırın imlecin altındaki hâli.
class _MonthDragFeedback extends StatelessWidget {
  const _MonthDragFeedback({required this.task});

  final Task task;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tag = c.tag(task.color);

    return Material(
      color: Colors.transparent,
      child: Container(
        width: 140,
        padding: const EdgeInsets.symmetric(horizontal: S.sm, vertical: S.xs),
        decoration: BoxDecoration(
          color: tag.fill,
          borderRadius: R.radiusXs,
          border: Border.all(color: task.color, width: 1.2),
          boxShadow: c.shadowMd,
        ),
        child: Text(
          task.title.isEmpty ? 'Başlıksız' : task.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: tag.text,
            fontSize: T.dense,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

/// Tüm rutinlerin listesi — buradan düzenlenip silinebilir.
class _RoutinesSheet extends ConsumerWidget {
  const _RoutinesSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final routines = ref.watch(routinesProvider);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        S.lg,
        S.lg,
        S.lg,
        S.xl + sheetBottomInset(context),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Ic.repeat, size: I.md, color: c.inkDim),
              const SizedBox(width: S.sm),
              Text('Rutinler', style: Theme.of(context).textTheme.titleLarge),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: S.sm,
                  vertical: S.xs,
                ),
                decoration: BoxDecoration(
                  color: c.hover,
                  borderRadius: R.radiusSm,
                ),
                child: Text(
                  '${routines.length}',
                  style: TextStyle(
                    color: c.inkDim,
                    fontSize: T.caption,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: S.lg),
          if (routines.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: S.xl),
              child: Text(
                'Henüz rutin yok. Bir iş eklerken türünü "Rutin" seçersen '
                'burada listelenir.',
                style: TextStyle(
                  color: c.inkFaint,
                  fontSize: T.body,
                  height: 1.5,
                ),
              ),
            )
          else
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: routines.length,
                separatorBuilder: (_, _) => const SizedBox(height: S.sm),
                itemBuilder: (_, i) {
                  final t = routines[i];
                  return Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: R.radiusMd,
                      onTap: () =>
                          showTaskEditor(context, date: t.date, existing: t),
                      child: Container(
                        padding: const EdgeInsets.all(S.md),
                        decoration: BoxDecoration(
                          color: c.surface,
                          borderRadius: R.radiusMd,
                          border: Border.all(color: c.lineSoft),
                          boxShadow: c.shadowSm,
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 3,
                              height: 30,
                              decoration: BoxDecoration(
                                color: t.color,
                                borderRadius: R.radiusHair,
                              ),
                            ),
                            const SizedBox(width: S.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    t.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: c.ink,
                                      fontSize: T.strong,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: S.xs),
                                  Text(
                                    [
                                      t.repeat.describe(t.date),
                                      if (t.scheduled)
                                        '${t.startString} · ${t.durationString}',
                                    ].join('  ·  '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: c.inkFaint,
                                      fontSize: T.micro,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(Ic.caretRight, size: I.md, color: c.inkFaint),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
