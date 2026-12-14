import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/due_labels.dart';
import '../core/goal_progress.dart';
import '../core/navigation_controller.dart';
import '../core/screen_shape.dart';
import '../core/telemetry.dart';
import '../core/time_grid.dart';
import '../core/usage_mode_controller.dart';
import '../data/app_store.dart';
import '../models/node.dart';
import '../models/task.dart';
import '../theme.dart';
import 'due_badge.dart';
import 'ink_field.dart';
import 'task_editor_sheet.dart';

/// Hızlı ekleme sayfasını açar. İş eklendiyse `true` döner.
///
/// Tasarım niyeti: **tek nefeslik akış.** Kullanıcı ızgarada bir saate
/// dokunduğunda gün ve saat zaten belli; geriye tek bir şey kalıyor — ne
/// yapacağı. Bu yüzden klavye anında açılır, Enter kaydeder, sayfa ekranın
/// yalnızca alt kısmını kaplar ve arkadaki takvim görünür kalır.
/// Ayrıntı gerekiyorsa "Ayrıntılar" tam editöre devreder — girilenler kaybolmaz.
Future<bool?> showQuickAdd(
  BuildContext context, {
  required DateTime date,
  double? startHour,
  bool toPool = false,
  Note? goal,
  GoalStep? step,
}) {
  // Ajanda modunda görev yazmanın kapısı klavye değil, kalem: sheet hiç
  // açılmaz, o günün yaprağına gidilir (A2).
  //
  // Yönlendirmenin burada olması bilinçli — on çağrı yeri bu tek fonksiyona
  // iniyor. Her ekranın kendi koşulunu yazması, on birinci çağrı yerinde
  // unutulacak bir kural demekti.
  // Havuza yazmak ajandaya gitmez: havuzun bir yaprağı yok.
  final container = ProviderScope.containerOf(context, listen: false);
  // Hedef adımı ajandaya gitmez: adımın bağlantısı kalemle yazılan yaprakta
  // taşınamaz, iş hedefe hiç sayılmazdı.
  if (!toPool &&
      step == null &&
      container.read(usageModeProvider).opensAgendaFirst) {
    container.read(navigationProvider.notifier).openAgenda(date);
    return Future.value(false);
  }

  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    // Arkadaki takvim seçilebilir kalsın diye hafif karartma.
    barrierColor: Colors.black.withValues(alpha: 0.32),
    builder: (_) => QuickAddSheet(
      date: date,
      startHour: startHour,
      toPool: toPool,
      goal: goal,
      step: step,
    ),
  );
}

class QuickAddSheet extends ConsumerStatefulWidget {
  const QuickAddSheet({
    super.key,
    required this.date,
    this.startHour,
    this.toPool = false,
    this.goal,
    this.step,
  });

  final DateTime date;
  final double? startHour;

  /// Doluysa iş bu hedefin [step] adımı olarak yazılır (H2): başlık ve renk
  /// hazır gelir, kayıt adıma bağlanır.
  final Note? goal;
  final GoalStep? step;

  /// Açılışta "Havuz" seçili mi (havuz ekranının "Yeni"si).
  final bool toPool;

  @override
  ConsumerState<QuickAddSheet> createState() => _QuickAddSheetState();
}

class _QuickAddSheetState extends ConsumerState<QuickAddSheet> {
  final _title = TextEditingController();
  final _focus = FocusNode();

  late DateTime _date = Task.dayKey(widget.date);
  late double? _start = widget.startHour;
  double _duration = 1.0;
  // Kendi kategorisi varsa ilk onun: hazırlar ancak hiç özel yokken öne çıkar.
  late TaskCategory _category = AppData.categories.firstWhere(
    (x) => !x.isPreset,
    orElse: () => AppData.categories.first,
  );

  /// İş bir güne değil havuza yazılacak (plan H4). Seçiliyken gün ve saat
  /// hapları kalkar: havuzdaki işin günü yok, sonra sürüklenerek alacak.
  late bool _toPool = widget.toPool;

  /// "En geç şu gün" (S3). Havuzdaki işte de anlamlı — orada tek takvim izi.
  DateTime? _due;

  bool _saving = false;

  /// Adım işinin rengi hedefinki; kategori seçimi onu boyamaz.
  Color get _color => widget.goal?.goal?.color ?? _category.color;

  @override
  void initState() {
    super.initState();
    final goal = widget.goal;
    final step = widget.step;
    if (goal != null && step != null) _title.text = stepTaskTitle(goal, step);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _focus.requestFocus();
        ref
            .read(telemetryProvider)
            .capture(
              Ev.quickAddOpened,
              props: {'from_grid': widget.startHour != null},
            );
      }
    });
  }

  @override
  void dispose() {
    _title.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool get _canSave => _title.text.trim().isNotEmpty;

  void _save() {
    final title = _title.text.trim();
    if (title.isEmpty || _saving) return;
    _saving = true;

    final store = ref.read(appStoreProvider);
    if (_toPool) {
      final task = store.addToPool(title, category: _category)..dueDate = _due;
      if (widget.step != null) {
        store.updateTask(
          task
            ..color = _color
            ..goalId = widget.goal?.id
            ..stepId = widget.step?.id,
        );
      }
    } else {
      store.addTask(
        Task(
          title: title,
          color: _color,
          categoryName: _category.name,
          date: _date,
          startHour: _start,
          durationHours: _duration,
          dueDate: _due,
          goalId: widget.goal?.id,
          stepId: widget.step?.id,
        ),
      );
    }
    HapticFeedback.lightImpact();
    Navigator.pop(context, true);
  }

  /// Bu sayfada "alışkanlık yap" önerisi kapatıldı mı?
  bool _habitHintClosed = false;

  /// Aynı ad en az bu kadar kez iş olarak eklendiyse öneri çıkar.
  static const int _habitHintMin = 3;

  /// Aynı başlığı tekrar tekrar iş olarak ekleyen kullanıcıya önerilir:
  /// alışkanlık, geçmiş tikleriyle birlikte açılır; işler yerinde kalır.
  int get _habitHintCount {
    if (_habitHintClosed || _toPool || widget.step != null) return 0;
    final title = _title.text.trim();
    if (title.isEmpty) return 0;
    final store = ref.read(appStoreProvider);
    if (store.hasHabitTitled(title)) return 0;
    final n = store.countTasksTitled(title);
    return n >= _habitHintMin ? n : 0;
  }

  /// Alışkanlığı açar ve girilen işi de seçilen güne (ve saate) yazar:
  /// kullanıcı zaten o gün için bir iş ekliyordu.
  void _makeHabit() {
    final title = _title.text.trim();
    if (title.isEmpty || _saving) return;
    _saving = true;
    final store = ref.read(appStoreProvider);
    store.addHabitFromHistory(
      title: title,
      color: _category.color,
      targetPerWeek: store.suggestedHabitTarget(title),
    );
    store.addTask(
      Task(
        title: title,
        color: _category.color,
        categoryName: _category.name,
        date: _date,
        startHour: _start,
        durationHours: _duration,
        dueDate: _due,
      ),
    );
    HapticFeedback.lightImpact();
    final messenger = ScaffoldMessenger.maybeOf(context);
    Navigator.pop(context, true);
    messenger?.showSnackBar(
      SnackBar(content: Text('$title alışkanlıklara eklendi.')),
    );
  }

  /// Girilenleri kaybetmeden tam editöre geç.
  Future<void> _openFullEditor() async {
    final draft = Task(
      title: _title.text.trim(),
      color: _color,
      categoryName: _category.name,
      date: _date,
      startHour: _start,
      durationHours: _duration,
      goalId: widget.goal?.id,
      stepId: widget.step?.id,
    );

    // Taslak henüz depoya girmedi; editöre "yeni kayıt" olarak veriyoruz ki
    // kullanıcı vazgeçerse ortada yarım iş kalmasın.
    Navigator.pop(context, false);
    await showTaskEditor(context, date: _date, draft: draft);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final bottomInset = sheetBottomInset(context);

    // Sayfayı yukarı itmek "Ayrıntılar" demek: küçük sayfa büyümek isteyen
    // bir hareketi geri itiyordu, bozuk hissettiriyordu. Aşağı itmek eskisi
    // gibi kapatır (iç dinleyici sürüklemeyi sayfadan aldığı için elle).
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onVerticalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v < -_swipeVelocity) {
          _openFullEditor();
        } else if (v > _swipeVelocity) {
          Navigator.pop(context, false);
        }
      },
      child: _content(c, bottomInset),
    );
  }

  /// Bir kaydırmanın "yukarı/aşağı it" sayılacağı hız (px/sn).
  static const double _swipeVelocity = 250;

  Widget _content(AppPalette c, double bottomInset) {
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Grabber(),

          // --- Başlık satırı: renk noktası + tek satırlık alan ---
          Padding(
            padding: const EdgeInsets.fromLTRB(S.lg, S.xs, S.lg, S.xs),
            child: Row(
              children: [
                _ColorDot(color: _category.color, onTap: _pickCategory),
                const SizedBox(width: S.md),
                Expanded(
                  child: InkField(
                    controller: _title,
                    focusNode: _focus,
                    onChanged: (_) => setState(() {}),
                    builder: (context, keyboardType, focus) => TextField(
                      keyboardType: keyboardType,
                      focusNode: focus,
                      controller: _title,
                      textInputAction: TextInputAction.done,
                      textCapitalization: TextCapitalization.sentences,
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (_) => _save(),
                      style: TextStyle(
                        color: c.ink,
                        fontSize: T.headline,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.3,
                      ),
                      decoration: InputDecoration(
                        isDense: true,
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: EdgeInsets.zero,
                        hintText: 'Ne yapacaksın?',
                        hintStyle: TextStyle(
                          color: c.inkFaint,
                          fontSize: T.headline,
                          fontWeight: FontWeight.w500,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          if (_habitHintCount > 0) _habitHint(c, _habitHintCount),

          // --- Hızlı özellikler ---
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: S.lg),
              children: [
                _Pill(
                  icon: Ic.tray,
                  label: 'Havuz',
                  highlighted: _toPool,
                  onTap: () => setState(() => _toPool = !_toPool),
                ),
                const SizedBox(width: S.sm),
                if (!_toPool) ...[
                  _Pill(
                    icon: Ic.calendarBlank,
                    label: _dateLabel,
                    onTap: _pickDate,
                  ),
                  const SizedBox(width: S.sm),
                  _Pill(
                    icon: Ic.clock,
                    label: _start == null
                        ? 'Saatsiz'
                        : Task.formatTime(_start!),
                    highlighted: _start != null,
                    onTap: _pickTime,
                  ),
                  const SizedBox(width: S.sm),
                ],
                if (!_toPool && _start != null) ...[
                  _Pill(
                    icon: Ic.timer,
                    label: Task.formatDuration(_duration),
                    onTap: _cycleDuration,
                  ),
                  const SizedBox(width: S.sm),
                ],
                _Pill(
                  icon: Ic.flagFill,
                  label: _due == null
                      ? kDueName
                      : dueShortLabel(_due!, DateTime.now()),
                  highlighted: _due != null,
                  onTap: _pickDue,
                ),
                const SizedBox(width: S.sm),
                _Pill(
                  icon: Ic.tag,
                  label: _category.name,
                  color: _category.color,
                  onTap: _pickCategory,
                ),
              ],
            ),
          ),

          const SizedBox(height: S.xs),
          Divider(height: 1, color: c.lineSoft),

          // --- Alt eylem çubuğu ---
          Padding(
            padding: const EdgeInsets.fromLTRB(S.md, S.md, S.lg, S.lg),
            child: Row(
              children: [
                TextButton.icon(
                  onPressed: _openFullEditor,
                  icon: const Icon(Ic.slidersHorizontal, size: I.sm),
                  label: const Text('Ayrıntılar'),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: _canSave ? _save : null,
                  style: FilledButton.styleFrom(
                    disabledBackgroundColor: c.hover,
                    disabledForegroundColor: c.inkFaint,
                  ),
                  child: const Text('Ekle'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _habitHint(AppPalette c, int count) => Padding(
    padding: const EdgeInsets.fromLTRB(S.lg, 0, S.sm, S.xs),
    child: Row(
      children: [
        Icon(Ic.flameFill, size: I.sm, color: c.accent),
        const SizedBox(width: S.sm),
        Expanded(
          child: Text(
            'Bunu $count kez ekledin. Alışkanlık yapalım mı?',
            style: TextStyle(color: c.inkDim, fontSize: T.body),
          ),
        ),
        TextButton(
          key: const ValueKey('aliskanlik-yap'),
          onPressed: _makeHabit,
          child: const Text('Alışkanlık yap'),
        ),
        IconButton(
          tooltip: 'Kapat',
          visualDensity: VisualDensity.compact,
          icon: Icon(Ic.x, size: I.sm, color: c.inkFaint),
          onPressed: () => setState(() => _habitHintClosed = true),
        ),
      ],
    ),
  );

  // --- Özellik seçiciler -----------------------------------------------------

  Future<void> _pickDue() => showModalBottomSheet<void>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(S.lg),
        child: DueChoices(
          value: _due,
          onChanged: (next) {
            setState(() => _due = next);
            Navigator.pop(ctx);
          },
        ),
      ),
    ),
  );

  static const _months = [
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

  String get _dateLabel {
    final today = Task.dayKey(DateTime.now());
    if (_date == today) return 'Bugün';
    if (_date == today.add(const Duration(days: 1))) return 'Yarın';
    return '${_date.day} ${_months[_date.month - 1]}';
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(_date.year - 2),
      lastDate: DateTime(_date.year + 5),
    );
    if (picked != null && mounted) setState(() => _date = Task.dayKey(picked));
  }

  Future<void> _pickTime() async {
    if (_start != null) {
      // İkinci dokunuş saati kaldırır: "saatsiz"e dönüş tek dokunuş uzakta.
      setState(() => _start = null);
      return;
    }
    final picked = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 9, minute: 0),
      builder: (ctx, child) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked != null && mounted) {
      setState(() => _start = snapHour(picked.hour + picked.minute / 60));
    }
  }

  static const _durations = [0.5, 1.0, 1.5, 2.0, 3.0];

  void _cycleDuration() {
    final i = _durations.indexOf(_duration);
    setState(() => _duration = _durations[(i + 1) % _durations.length]);
  }

  Future<void> _pickCategory() async {
    final customs = AppData.categories.where((x) => !x.isPreset).toList();
    final presets = AppData.categories.where((x) => x.isPreset).toList();
    final picked = await showModalBottomSheet<TaskCategory>(
      context: context,
      // Uzun listede sayfa ekranın üstüne dek uzayabilsin ve kaysın.
      isScrollControlled: true,
      builder: (ctx) => _CategoryPicker(
        customs: customs,
        presets: presets,
        selected: _category.name,
      ),
    );
    if (picked != null && mounted) setState(() => _category = picked);
  }
}

/// Hızlı eklemenin kategori seçicisi.
///
/// Kullanıcının kendi kategorileri varsa yalnız onlar görünür; hazırlar bir
/// dokunuşla açılan katlanır bölümde bekler. Hiç özel kategori yoksa
/// hazırlar doğrudan listelenir — seçicinin boş açılması anlamsız olurdu.
class _CategoryPicker extends StatefulWidget {
  const _CategoryPicker({
    required this.customs,
    required this.presets,
    required this.selected,
  });

  final List<TaskCategory> customs;
  final List<TaskCategory> presets;
  final String selected;

  @override
  State<_CategoryPicker> createState() => _CategoryPickerState();
}

class _CategoryPickerState extends State<_CategoryPicker> {
  late bool _showPresets =
      widget.customs.isEmpty ||
      widget.presets.any((p) => p.name == widget.selected);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.75;

    Widget tile(TaskCategory cat) => ListTile(
      dense: true,
      leading: Container(
        width: 14,
        height: 14,
        decoration: BoxDecoration(color: cat.color, borderRadius: R.radiusXs),
      ),
      title: Text(
        cat.label,
        style: TextStyle(color: c.ink, fontSize: T.strong),
      ),
      trailing: cat.name == widget.selected
          ? Icon(Ic.check, size: I.md, color: c.accent)
          : null,
      onTap: () => Navigator.pop(context, cat),
    );

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _Grabber(),
            Text('Kategori', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: S.sm),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final cat in widget.customs) tile(cat),
                  if (widget.customs.isNotEmpty)
                    ListTile(
                      dense: true,
                      leading: Icon(
                        _showPresets ? Ic.caretUp : Ic.caretDown,
                        size: I.sm,
                        color: c.inkDim,
                      ),
                      title: Text(
                        'Hazır kategoriler',
                        style: TextStyle(color: c.inkDim, fontSize: T.body),
                      ),
                      onTap: () => setState(() => _showPresets = !_showPresets),
                    ),
                  if (_showPresets)
                    for (final cat in widget.presets) tile(cat),
                  const SizedBox(height: S.sm),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Sheet'lerin tepesindeki tutamak.
class _Grabber extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: 36,
      height: 4,
      margin: const EdgeInsets.only(top: S.md, bottom: S.md),
      decoration: BoxDecoration(color: c.line, borderRadius: R.radiusHair),
    );
  }
}

class _ColorDot extends StatelessWidget {
  const _ColorDot({required this.color, required this.onTap});

  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: AnimatedContainer(
          duration: Motion.fast,
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.2),
            shape: BoxShape.circle,
            border: Border.all(color: color, width: 2.5),
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
    this.highlighted = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final active = highlighted || color != null;
    final tint = color ?? (highlighted ? c.accent : c.inkDim);

    return GestureDetector(
      onTap: onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: AnimatedContainer(
          duration: Motion.fast,
          padding: const EdgeInsets.symmetric(horizontal: S.md),
          decoration: BoxDecoration(
            color: active
                ? tint.withValues(alpha: c.isDark ? 0.14 : 0.10)
                : c.surface,
            borderRadius: R.radiusSm,
            border: Border.all(
              color: active ? tint.withValues(alpha: 0.45) : c.line,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: I.xs, color: tint),
              const SizedBox(width: S.sm),
              Text(
                label,
                style: TextStyle(
                  color: active ? tint : c.inkDim,
                  fontSize: T.body,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
