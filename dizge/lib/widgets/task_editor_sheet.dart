import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/due_labels.dart';
import '../core/screen_shape.dart';
import '../core/special_days.dart';
import '../core/teams.dart';
import '../core/telemetry.dart';
import '../data/app_store.dart';
import '../models/task.dart';
import '../theme.dart';
import 'category_dialogs.dart';
import 'drawing_canvas.dart';
import 'due_badge.dart';
import 'editor/editor_controls.dart';
import 'editor/place_field.dart';
import 'editor/property_row.dart';
import 'editor/repeat_row.dart';
import 'editor/time_rows.dart';
import 'ink_field.dart';
import 'owner_avatar.dart';

/// İş editörü. Kaydedildiyse/silindiyse true döner.
///
/// [draft]: hızlı ekleme sayfasından devralınan, **henüz depoya yazılmamış**
/// taslak. Kullanıcı "Ayrıntılar"a bastığında yazdıkları kaybolmasın diye
/// başlangıç değerleri buradan okunur; vazgeçerse hiçbir kayıt oluşmaz.
///
/// [copy]: [existing] az önce kopyalanarak doğdu. Depoda duruyor ama
/// kullanıcı için yeni bir kayıt; bu yüzden Alışkanlık seçeneği de açık.
Future<bool?> showTaskEditor(
  BuildContext context, {
  required DateTime date,
  Task? existing,
  TimeOfDay? presetStart,
  Task? draft,
  bool special = false,
  bool copy = false,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    barrierColor: Colors.black.withValues(alpha: 0.32),
    builder: (_) => TaskEditorSheet(
      date: date,
      existing: existing,
      presetStart: presetStart,
      draft: draft,
      special: special,
      copy: copy,
    ),
  );
}

class TaskEditorSheet extends ConsumerStatefulWidget {
  final DateTime date;
  final Task? existing;
  final TimeOfDay? presetStart;
  final Task? draft;

  /// Yeni kayıt özel gün olarak mı açılsın (G2).
  final bool special;

  /// [existing] taze bir kopya mı (bkz. [showTaskEditor]).
  final bool copy;

  const TaskEditorSheet({
    super.key,
    required this.date,
    this.existing,
    this.presetStart,
    this.draft,
    this.special = false,
    this.copy = false,
  });

  @override
  ConsumerState<TaskEditorSheet> createState() => _TaskEditorSheetState();
}

class _TaskEditorSheetState extends ConsumerState<TaskEditorSheet> {
  late final TextEditingController _title;
  late final TextEditingController _note;
  late final TextEditingController _place;
  late final TextEditingController _birthYear;
  late final SketchController _sketch;

  late DateTime _date;
  late RepeatType _repeatType;
  late Set<int> _weekdays;
  late DateTime? _until;
  late double? _start;
  late double _duration;
  late double? _windowStart;
  late double? _windowEnd;
  late List<double> _times;

  /// Bölünmüş işin araları ("İşi böl"); kayıtta [normalizeGaps] ile süreye
  /// uydurulur.
  List<TaskGap> _gaps = [];

  /// Editördeki saat, süre ve aralarla işin şekli — parçaları hesaplamak
  /// için. Kaydedilen iş değil.
  Task get _shape => Task(
    title: '',
    color: _color,
    date: _date,
    startHour: _start,
    durationHours: _duration,
    timesOfDay: _start == null ? const [] : _times,
    gaps: _gaps,
  );

  void _mergeGap(int index) {
    final shape = _shape;
    if (!shape.mergeGap(index)) return;
    setState(() {
      _duration = shape.durationHours;
      _gaps = shape.gaps;
    });
  }

  late Color _color;
  late String _categoryName;
  late Energy? _energy;
  late bool _isFixed;
  late DateTime? _due;
  late bool _drawMode;

  /// Özel gün (G2): saatsiz, yıllık, yapılacaklara girmez.
  late bool _special;
  late SpecialKind _specialKind;

  /// Kayıt bir alışkanlığa bağlanacak. Yeni kayıtta alışkanlık açılır ve
  /// güne bir iş yazılır; var olan işte iş yerinde kalır (rutinse tekrarı
  /// da), yalnız aynı adlı alışkanlık geçmişiyle açılır (D1).
  bool _habit = false;
  int _habitTarget = 7;
  late bool _showPresetCategories = AppData.categories.any(
    (x) => x.isPreset && x.name == _categoryName,
  );
  late SpecialRemind _specialRemind;

  /// Aynı anda tek bir özellik satırı açık kalır (sade tutmak için).
  String? _open;

  bool get _isRoutine => _repeatType != RepeatType.once;

  @override
  void initState() {
    super.initState();
    // Alanların kaynağı: düzenlenen kayıt > hızlı ekleme taslağı > varsayılan.
    final e = widget.existing ?? widget.draft;
    _title = TextEditingController(text: e?.title ?? '');
    _note = TextEditingController(text: e?.note ?? '');
    _place = TextEditingController(text: e?.place ?? '');
    _sketch = SketchController(e?.sketch?.strokes);

    _date = e?.date ?? Task.dayKey(widget.date);
    _repeatType = e?.repeat.type ?? RepeatType.once;
    _weekdays = {...?e?.repeat.weekdays};
    _until = e?.repeat.until;
    _start =
        e?.startHour ??
        (widget.presetStart == null
            ? null
            : widget.presetStart!.hour + widget.presetStart!.minute / 60.0);
    _duration = e?.durationHours ?? 1.0;
    _windowStart = e?.windowStart;
    _windowEnd = e?.windowEnd;
    _times = [...?e?.timesOfDay];
    _gaps = [...?e?.gaps];
    final cat = AppData.categories.first;
    _color = e?.color ?? cat.color;
    _categoryName = e?.categoryName ?? cat.name;
    // Varsayılan yok: efor belirtmek isteğe bağlı kalmalı.
    _energy = e?.energy;
    // Varsayılanı esnek: kullanıcı hiçbir şey işaretlemezse "Günü kurtar"
    // çalışsın (bkz. plan K3).
    _isFixed = e?.isFixed ?? false;
    _due = e?.dueDate;
    _drawMode = e?.sketch != null && !e!.sketch!.isEmpty;
    _special = e?.special ?? widget.special;
    _specialKind = e?.specialKind ?? SpecialKind.birthday;
    _specialRemind = e?.specialRemind ?? SpecialRemind.none;
    _birthYear = TextEditingController(text: e?.birthYear?.toString() ?? '');
    _teamId = e?.teamId;

    ref
        .read(telemetryProvider)
        .capture(
          Ev.editorOpened,
          props: {
            'mode': widget.existing == null ? 'create' : 'edit',
            'from_draft': widget.draft != null,
          },
        );
  }

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    _place.dispose();
    _birthYear.dispose();
    super.dispose();
  }

  void _toggle(String key) => setState(() => _open = _open == key ? null : key);

  void _save() {
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _open = null);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('İşin bir başlığı olmalı.')));
      return;
    }
    // Taze kopya ve düzenlenen iş zaten depoda: alışkanlık açılır, iş de
    // aşağıda güncellenir (ikinci bir iş yazılmaz). Kopya tek günlük olur;
    // düzenlenen iş türünü korur, rutin rutin kalır.
    if (_habit && widget.existing == null) return _saveHabit(title);
    if (_habit) _addHabitIfMissing(title);
    final editing = widget.existing != null && !widget.copy;
    final special = _special;
    final repeat = special
        ? const Repeat(RepeatType.yearly)
        : (_habit && !editing) || _repeatType == RepeatType.once
        ? const Repeat.once()
        : Repeat(
            _repeatType,
            weekdays: _repeatType == RepeatType.weekly
                ? (_weekdays.isEmpty ? {_date.weekday} : _weekdays)
                : const {},
            until: _until,
          );

    final isNew = widget.existing == null;
    final task =
        widget.existing ??
        Task(
          title: title,
          color: _color,
          date: _date,
          // Hızlı eklemeden gelen hedef adımı bağı (H2) kaybolmasın.
          goalId: widget.draft?.goalId,
          stepId: widget.draft?.stepId,
        );
    task
      ..title = title
      ..note = _drawMode ? '' : _note.text.trim()
      ..place = _place.text.trim()
      ..sketch = (_drawMode && !_sketch.isEmpty)
          ? _sketch.toSketch(_color)
          : null
      ..startHour = _start
      ..durationHours = _duration
      // Süre kısaldıysa sığmayan ara burada düşüyor; kayıtta görünmeyen bir
      // ara kalmasın.
      ..gaps = normalizeGaps(_gaps, _duration)
      // Kımıldatılamaz işaretlenmişse pencere temizleniyor: satır gizliyken
      // arkada duran bir aralık, kullanıcının göremediği bir kısıt olurdu.
      ..windowStart = _isFixed ? null : _windowStart
      ..windowEnd = _isFixed ? null : _windowEnd
      ..setTimes(_start == null ? const [] : _times)
      // Özel günün rengi türünden gelir; kategori seçimi onu boyamaz.
      ..color = special ? specialKindColor(_specialKind) : _color
      ..categoryName = _categoryName
      ..energy = _energy
      ..teamId = _groupId == null ? null : _teamId
      ..isFixed = _isFixed
      // Rutinde son gün yok (S3): tür değiştirilince eskisi arkada kalmasın.
      ..dueDate = _isRoutine ? null : _due
      ..repeat = repeat
      ..date = _date
      ..special = special
      ..specialKind = special ? _specialKind : SpecialKind.birthday
      ..specialRemind = special ? _specialRemind : SpecialRemind.none
      // Doğum yılı yalnız doğum gününde: bayramın "yaşı" olmaz.
      ..birthYear = special && _specialKind == SpecialKind.birthday
          ? int.tryParse(_birthYear.text.trim())
          : null;
    // Özel gün bir işaret, iş değil: saat, süre, son gün taşımaz.
    if (special) {
      task
        ..startHour = null
        ..windowStart = null
        ..windowEnd = null
        ..setTimes(const [])
        ..isFixed = false
        ..energy = null
        ..dueDate = null;
    }

    // Mutasyon store üzerinden gider: dinleyen ekranlar tazelenir, değişiklik
    // şifreli depoya yazılır ve senkron kuyruğuna düşer.
    final store = ref.read(appStoreProvider);
    isNew ? store.addTask(task) : store.updateTask(task);
    Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    final e = widget.existing;
    if (e == null) return;
    if (e.isRoutine && !e.special) {
      final choice = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Rutini sil'),
          content: const Text('Bu bir rutin. Nasıl silelim?'),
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
              onPressed: () => Navigator.pop(ctx, 'from_now'),
              child: const Text('Bu günden itibaren'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'all'),
              child: Text('Tamamı', style: TextStyle(color: ctx.colors.danger)),
            ),
          ],
        ),
      );
      if (!mounted || choice == null) return;
      final store = ref.read(appStoreProvider);

      if (choice == 'all') {
        store.removeTask(e);
      } else if (choice == 'from_now') {
        store.endRoutineBefore(e, widget.date);
      } else if (choice == 'day') {
        store.excludeRoutineOn(e, widget.date, true);
      } else if (choice == 'week') {
        store.excludeRoutineForWeek(e, widget.date, true);
      }
    } else {
      ref.read(appStoreProvider).removeTask(e);
    }
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final maxHeight = MediaQuery.of(context).size.height * 0.92;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Padding(
        padding: EdgeInsets.only(bottom: sheetBottomInset(context)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _grabber(c),
            _titleField(c),
            Divider(height: 1, color: c.lineSoft),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: S.xs),
                children: [
                  _ownerRow(c),
                  _kindRow(c),
                  if (_habit) ...[
                    _habitTargetRow(),
                    // Alışkanlık da bir güne, istenirse bir saate oturur.
                    _dateRow(),
                    TimeRow(
                      start: _start,
                      open: _open == 'time',
                      onTap: () => _toggle('time'),
                      onChanged: (v) => setState(() => _start = v),
                    ),
                    if (_start != null)
                      DurationRow(
                        duration: _duration,
                        start: _start,
                        open: _open == 'duration',
                        onTap: () => _toggle('duration'),
                        onChanged: (v) => setState(() => _duration = v),
                      ),
                    _categoryRow(c),
                  ] else ...[
                    if (_isRoutine && !_special)
                      RepeatRow(
                        date: _date,
                        repeat: Repeat(
                          _repeatType,
                          weekdays: _weekdays,
                          until: _until,
                        ),
                        open: _open == 'repeat',
                        onTap: () => _toggle('repeat'),
                        onChanged: (r) => setState(() {
                          _repeatType = r.type;
                          _weekdays = {...r.weekdays};
                          _until = r.until;
                        }),
                      ),
                    if (widget.existing case final ex?
                        when ex.isRoutine && ex.excludedOn.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: S.md,
                          vertical: S.xs,
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: S.sm,
                            vertical: S.xs,
                          ),
                          decoration: BoxDecoration(
                            color: c.surfaceAlt,
                            borderRadius: R.radiusSm,
                          ),
                          child: Row(
                            children: [
                              Icon(Ic.info, size: I.xs, color: c.inkDim),
                              const SizedBox(width: S.xs),
                              Expanded(
                                child: Text(
                                  '${ex.excludedOn.length} gün takvimden gizlendi',
                                  style: TextStyle(
                                    color: c.inkDim,
                                    fontSize: T.caption,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: () {
                                  ref
                                      .read(appStoreProvider)
                                      .clearRoutineExclusions(ex);
                                  setState(() {});
                                },
                                child: const Text('Tümünü göster'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    _dateRow(),
                    if (_special && _specialKind == SpecialKind.birthday)
                      _birthYearRow(),
                    if (_special) _specialRemindRow(),
                    if (!_isRoutine && !_special) _dueRow(),
                    if (!_special) ...[
                      TimeRow(
                        start: _start,
                        open: _open == 'time',
                        onTap: () => _toggle('time'),
                        onChanged: (v) => setState(() {
                          _start = v;
                          _fitWindowToTask();
                        }),
                      ),
                      DurationRow(
                        duration: _duration,
                        start: _start,
                        open: _open == 'duration',
                        onTap: () => _toggle('duration'),
                        onChanged: (v) => setState(() {
                          _duration = v;
                          _fitWindowToTask();
                        }),
                      ),
                      if (_shape.hasGaps)
                        GapsRow(
                          shape: _shape,
                          open: _open == 'gaps',
                          onTap: () => _toggle('gaps'),
                          onMerge: _mergeGap,
                        ),
                      // Çoklu saat yalnız saatli işte anlamlı: saatsiz bir işin
                      // "birkaç kez"i tutunacak bir yer bulamaz.
                      if (_start != null)
                        TimesRow(
                          times: _times,
                          start: _start,
                          open: _open == 'times',
                          onTap: () => _toggle('times'),
                          onChanged: (v) => setState(() => _times = [...v]),
                        ),
                    ],
                    if (!_special) ...[
                      _categoryRow(c),
                      _teamRow(c),
                      _energyRow(c),
                      _fixedRow(c),
                      // Pencere yalnız esnek işte var: kımıldatılamaz işin zaten
                      // çivili bir saati vardır, orada aralık sormak anlamsız
                      // (plan §Zb).
                      if (!_isFixed)
                        WindowRow(
                          window: _windowStart != null && _windowEnd != null
                              ? (_windowStart!, _windowEnd!)
                              : null,
                          duration: _duration,
                          open: _open == 'window',
                          onTap: () => _toggle('window'),
                          onChanged: (w) => setState(() {
                            _windowStart = w?.$1;
                            _windowEnd = w?.$2;
                            if (_start != null &&
                                _windowStart != null &&
                                _windowEnd != null) {
                              if (_start! < _windowStart!) {
                                _start = _windowStart;
                              } else if (_start! + _duration > _windowEnd!) {
                                _start = (_windowEnd! - _duration).clamp(
                                  0.0,
                                  24.0,
                                );
                              }
                            }
                          }),
                        ),
                      _placeRow(),
                    ],
                    _noteRow(c),
                  ],
                ],
              ),
            ),
            _footer(c),
          ],
        ),
      ),
    );
  }

  /// "Bu işi kim yazdı" satırı (Y4.4f).
  ///
  /// Salt okunur ve öyle kalmalı: sahiplik bir tercih değil, satırın sunucuda
  /// yazılı geçmişi. Buraya bir seçici koymak, başkasının işini üstlenmeyi
  /// (ya da kendi işini başkasına yazmayı) mümkün kılardı.
  ///
  /// Kişisel bağlamda [OwnerLine] kendini gizliyor; o zaman bu satır sıfır
  /// yükseklikte bir boşluğa iniyor.
  Widget _ownerRow(AppPalette c) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: S.xl),
    child: OwnerLine(
      ownerId: widget.existing?.ownerId,
      style: TextStyle(
        color: c.inkFaint,
        fontSize: T.caption,
        fontWeight: FontWeight.w500,
      ),
    ),
  );

  Widget _grabber(AppPalette c) => Container(
    width: 36,
    height: 4,
    margin: const EdgeInsets.only(top: S.md, bottom: S.sm),
    decoration: BoxDecoration(color: c.line, borderRadius: R.radiusHair),
  );

  Widget _titleField(AppPalette c) => Padding(
    padding: const EdgeInsets.fromLTRB(S.lg, S.sm, S.md, S.lg),
    child: Row(
      children: [
        Container(
          width: 4,
          height: 28,
          decoration: BoxDecoration(color: _color, borderRadius: R.radiusHair),
        ),
        const SizedBox(width: S.md),
        Expanded(
          child: InkField(
            controller: _title,
            builder: (context, keyboardType, focus) => TextField(
              keyboardType: keyboardType,
              focusNode: focus,
              controller: _title,
              autofocus: widget.existing == null,
              textCapitalization: TextCapitalization.sentences,
              style: TextStyle(
                color: c.ink,
                fontSize: T.headline,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
              ),
              decoration: InputDecoration(
                isDense: true,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.zero,
                hintText: 'Başlıksız',
                hintStyle: TextStyle(
                  color: c.inkFaint,
                  fontSize: T.headline,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.4,
                ),
              ),
            ),
          ),
        ),
        if (widget.existing != null)
          IconButton(
            tooltip: 'Sil',
            icon: Icon(Ic.trash, size: I.md, color: c.inkDim),
            onPressed: _delete,
          ),
      ],
    ),
  );

  // ---- Özellik satırları ---------------------------------------------------

  Widget _kindRow(AppPalette c) {
    final kind = _habit
        ? 'Alışkanlık'
        : _special
        ? _specialKind.label
        : _isRoutine
        ? 'Rutin'
        : 'Tek Günlük';
    return PropertyRow(
      icon: _habit
          ? Ic.flameFill
          : _special
          ? specialKindIcon(_specialKind)
          : _isRoutine
          ? Ic.repeat
          : Ic.calendarDot,
      label: 'Tür',
      value: kind,
      valueColor: _isRoutine || _special || _habit ? c.accent : c.ink,
      open: _open == 'kind',
      onTap: () => _toggle('kind'),
      // Özel Gün kutusu üçe bölünüyor (O4); yüksekliği yanındakilerle aynı
      // kalsın diye satır en yüksek kutuya göre geriliyor.
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: BigChoice(
                icon: Ic.calendarDot,
                title: 'Tek Günlük',
                subtitle: 'Sadece seçilen günde',
                selected: !_isRoutine && !_special && !_habit,
                onTap: () => setState(() {
                  _special = false;
                  _habit = false;
                  _repeatType = RepeatType.once;
                }),
              ),
            ),
            const SizedBox(width: S.sm),
            Expanded(
              // Rutin kutusu ikiye bölünüyor: tekrar eden iş ya da alışkanlık.
              // İkisi de "sürekli yaptığım şey"; fark takvimde saati olup
              // olmaması. Var olan işte de bölünür (D1).
              child: SplitChoice(
                options: [
                  SplitOption(
                    key: const ValueKey('tur-rutin'),
                    icon: Ic.repeat,
                    title: 'Rutin',
                    selected: _isRoutine && !_special && !_habit,
                    onTap: _chooseRoutine,
                  ),
                  SplitOption(
                    key: const ValueKey('tur-aliskanlik'),
                    icon: Ic.flameFill,
                    title: 'Alışkanlık',
                    selected: _habit,
                    onTap: () => setState(() {
                      _habit = true;
                      _special = false;
                      _open = 'habitTarget';
                    }),
                  ),
                ],
              ),
            ),
            const SizedBox(width: S.sm),
            Expanded(
              child: SplitChoice(
                options: [
                  for (final k in SpecialKind.values)
                    SplitOption(
                      key: ValueKey('ozel-gun-${k.name}'),
                      icon: specialKindIcon(k),
                      title: k.label,
                      selected: _special && _specialKind == k,
                      onTap: () => setState(() {
                        _habit = false;
                        _special = true;
                        _specialKind = k;
                        _repeatType = RepeatType.yearly;
                      }),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _chooseRoutine() => setState(() {
    if (!_isRoutine || _special || _habit) {
      // Alışkanlıktan dönen rutin tekrarını korur; günleri sıfırlanmasın.
      if (!_isRoutine || _special) _repeatType = RepeatType.daily;
      _special = false;
      _habit = false;
      _open = 'repeat';
    }
  });

  /// Alışkanlığın haftalık hedefi: 1–7, 7 "her gün".
  Widget _habitTargetRow() => PropertyRow(
    icon: Ic.target,
    label: 'Hedef',
    value: _habitTarget >= 7 ? 'Her gün' : 'Haftada $_habitTarget',
    open: _open == 'habitTarget',
    onTap: () => _toggle('habitTarget'),
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var n = 1; n <= 7; n++)
          _chip(
            n == 7 ? 'Her gün' : '$n',
            _habitTarget == n,
            () => setState(() => _habitTarget = n),
          ),
      ],
    ),
  );

  /// Alışkanlık olarak kaydet: aynı adlı işlerin geçmiş tikleri de taşınır,
  /// seçilen güne (ve saate) de bir iş olarak yazılır. O adda alışkanlık zaten
  /// varsa ikincisi açılmaz; yalnız güne eklenir.
  void _saveHabit(String title) {
    _addHabitIfMissing(title);
    ref
        .read(appStoreProvider)
        .addTask(
          Task(title: title, color: _color, date: _date)
            ..startHour = _start
            ..durationHours = _duration
            ..categoryName = _categoryName,
        );
    Navigator.pop(context, true);
  }

  void _addHabitIfMissing(String title) {
    final store = ref.read(appStoreProvider);
    if (store.hasHabitTitled(title)) return;
    store.addHabitFromHistory(
      title: title,
      color: _color,
      targetPerWeek: _habitTarget,
    );
  }

  /// Özel günün hatırlatması: yok, o gün sabah ya da bir gün önce akşam.
  Widget _specialRemindRow() {
    return PropertyRow(
      icon: Ic.bell,
      label: 'Hatırlatma',
      value: _specialRemind.label,
      open: _open == 'specialRemind',
      onTap: () => _toggle('specialRemind'),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final r in SpecialRemind.values)
            _chip(
              r.label,
              _specialRemind == r,
              () => setState(() => _specialRemind = r),
            ),
        ],
      ),
    );
  }

  /// Doğum yılı (isteğe bağlı): şeritte "30 yaşında" yazmak için.
  Widget _birthYearRow() {
    final text = _birthYear.text.trim();
    return PropertyRow(
      icon: Ic.cake,
      label: 'Doğum yılı',
      value: text.isEmpty ? 'Yok' : text,
      open: _open == 'birthYear',
      onTap: () => _toggle('birthYear'),
      child: TextField(
        key: const ValueKey('dogum-yili'),
        controller: _birthYear,
        keyboardType: TextInputType.number,
        maxLength: 4,
        decoration: const InputDecoration(
          hintText: 'Örn. 1996. Doğum günü değilse boş bırak',
          counterText: '',
        ),
        onChanged: (_) => setState(() {}),
      ),
    );
  }

  Widget _dateRow() {
    final today = Task.dayKey(DateTime.now());
    final tomorrow = today.add(const Duration(days: 1));
    return PropertyRow(
      icon: Ic.calendarBlank,
      label: _isRoutine && !_special ? 'Başlangıç' : 'Tarih',
      value: fmtDate(_date),
      open: _open == 'date',
      onTap: () => _toggle('date'),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          _chip('Bugün', _date == today, () => setState(() => _date = today)),
          _chip(
            'Yarın',
            _date == tomorrow,
            () => setState(() => _date = tomorrow),
          ),
          _chip(
            'Takvimden seç…',
            _date != today && _date != tomorrow,
            () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _date,
                firstDate: DateTime(_date.year - 2),
                lastDate: DateTime(_date.year + 5),
              );
              if (picked != null) setState(() => _date = Task.dayKey(picked));
            },
          ),
        ],
      ),
    );
  }

  /// "En geç şu gün" (S3). Yalnız tek günlük işte — rutinde satır yok.
  Widget _dueRow() {
    final due = _due;
    return PropertyRow(
      icon: Ic.flagFill,
      label: kDueName,
      value: due == null ? 'Yok' : fmtDate(due),
      open: _open == 'due',
      onTap: () => _toggle('due'),
      child: DueChoices(
        value: due,
        onChanged: (next) => setState(() => _due = next),
      ),
    );
  }

  Widget _categoryRow(AppPalette c) {
    final presets = AppData.categories.where((x) => x.isPreset).toList();
    final customs = AppData.categories.where((x) => !x.isPreset).toList();
    return PropertyRow(
      icon: Ic.tag,
      label: 'Kategori',
      valueWidget: Tag(text: categoryLabel(_categoryName), color: _color),
      open: _open == 'category',
      onTap: () => _toggle('category'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Kendi kategorileri olan kullanıcıya hazırlar ancak isteyince
          // görünür; hiç özel kategori yoksa doğrudan listelenir.
          if (customs.isEmpty || _showPresetCategories) ...[
            _categoryGroupLabel(c, 'Hazır'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [for (final cat in presets) _categoryTag(cat)],
            ),
            const SizedBox(height: S.md),
          ],
          _categoryGroupLabel(c, 'Özel'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final cat in customs) _categoryTag(cat, editable: true),
              GestureDetector(
                onTap: _addCustomCategory,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: S.md,
                    vertical: S.sm,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: R.radiusXs,
                    border: Border.all(color: c.line),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Ic.plus, size: I.xs, color: c.inkDim),
                      const SizedBox(width: S.xs),
                      Text(
                        'Ekle',
                        style: TextStyle(color: c.inkDim, fontSize: T.body),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (customs.isNotEmpty) ...[
            const SizedBox(height: S.sm),
            TextButton(
              onPressed: () => setState(
                () => _showPresetCategories = !_showPresetCategories,
              ),
              child: Text(
                _showPresetCategories
                    ? 'Hazır kategorileri gizle'
                    : 'Hazır kategorileri göster',
              ),
            ),
            Text(
              'Düzenlemek ya da silmek için basılı tut',
              style: TextStyle(color: c.inkFaint, fontSize: T.micro),
            ),
          ],
        ],
      ),
    );
  }

  Widget _categoryGroupLabel(AppPalette c, String text) => Padding(
    padding: const EdgeInsets.only(bottom: S.xs),
    child: Text(
      text,
      style: TextStyle(color: c.inkFaint, fontSize: T.micro),
    ),
  );

  /// Özel kategoriye uzun basmak (masaüstünde sağ tık) düzenler/siler.
  Widget _categoryTag(TaskCategory cat, {bool editable = false}) {
    final sel = _categoryName == cat.name;
    Future<void> edit() async {
      await editCategoryFlow(context, ref, cat);
      if (!mounted) return;
      // Seçili kategori silindiyse iş adını ve rengini korur (K1); yalnız
      // rengi değiştiyse seçim yeni rengi alır.
      final now = AppData.categories
          .where((x) => x.name == cat.name)
          .firstOrNull;
      setState(() {
        if (sel && now != null) _color = now.color;
      });
    }

    return GestureDetector(
      key: ValueKey('kategori-${cat.name}'),
      onTap: () => setState(() {
        _color = cat.color;
        _categoryName = cat.name;
      }),
      onLongPress: editable ? edit : null,
      onSecondaryTap: editable ? edit : null,
      child: Tag(text: cat.label, color: cat.color, selected: sel),
    );
  }

  /// Efor seçici.
  ///
  /// Kategori satırının hemen altında: ikisi de "bu iş ne türden bir iş"
  /// sorusunun parçası. Saat/süre satırlarının arasına girseydi zaman kararıyla
  /// karışırdı.
  /// İşin ekibi (B4); null ise grubun herkesi görür.
  String? _teamId;

  /// İşin grubu: düzenlenen kaydınki, yeni kayıtta etkin bağlam.
  String? get _groupId {
    final existing = widget.existing;
    if (existing != null) return existing.groupId;
    final active = ref.read(appStoreProvider).activeGroupId;
    return active == '*all*' ? null : active;
  }

  /// Ekip satırı yalnız grup işinde ve grubun ekibi varken görünür: kişisel
  /// takvimde "kim görsün" sorusu yok.
  Widget _teamRow(AppPalette c) {
    final groupId = _groupId;
    if (groupId == null) return const SizedBox.shrink();
    final teams = ref.watch(teamsProvider(groupId)).valueOrNull ?? const [];
    if (teams.isEmpty) return const SizedBox.shrink();
    final current = teams.where((t) => t.id == _teamId).firstOrNull;
    return PropertyRow(
      icon: Ic.usersThree,
      label: 'Ekip',
      value: current?.name ?? 'Herkes',
      valueColor: current == null ? c.inkFaint : c.ink,
      open: _open == 'team',
      onTap: () => _toggle('team'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Ekibe bağlı işi yalnız ekibin üyeleri ve grubun sahibi görür.',
            style: TextStyle(color: c.inkFaint, fontSize: T.caption),
          ),
          const SizedBox(height: S.sm),
          Wrap(
            spacing: S.sm,
            runSpacing: S.sm,
            children: [
              _chip('Herkes', _teamId == null, () {
                setState(() => _teamId = null);
              }),
              for (final t in teams)
                _chip(t.name, _teamId == t.id, () {
                  setState(() => _teamId = t.id);
                }),
            ],
          ),
        ],
      ),
    );
  }

  Widget _energyRow(AppPalette c) {
    return PropertyRow(
      icon: Ic.lightning,
      label: 'Efor',
      value: _energy?.label ?? 'Belirtilmemiş',
      // Boş hâl sessiz kalmalı: efor isteğe bağlı, seçilmemiş olması bir eksik
      // değil.
      valueColor: _energy == null ? c.inkFaint : c.ink,
      open: _open == 'energy',
      onTap: () => _toggle('energy'),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final level in Energy.values)
            _chip(
              level.label,
              _energy == level,
              // Seçili kademeye tekrar dokunmak seçimi kaldırır: aksi hâlde
              // yanlışlıkla işaretlenen bir iş bir daha "belirtilmemiş"e
              // dönemezdi.
              () => setState(() => _energy = _energy == level ? null : level),
            ),
        ],
      ),
    );
  }

  /// "Sabit" anahtarı — "Günü kurtar" bu işe dokunmasın.
  ///
  /// Eforun hemen altında, çünkü ikisi de aynı soruyu ayrı eksenlerden
  /// soruyor: efor "ne kadar yorar", sabitlik "kımıldatılabilir mi". Öncelikle
  Widget _fixedRow(AppPalette c) {
    return PropertyRow(
      icon: _isFixed ? Ic.pushPinFill : Ic.pushPin,
      label: 'Sabit',
      value: _isFixed ? 'Kımıldatılamaz' : 'Esnek',
      // Varsayılan olan "Esnek" sessiz kalıyor: işaretlenen şey istisna.
      valueColor: _isFixed ? c.ink : c.inkFaint,
      open: _open == 'fixed',
      onTap: () => _toggle('fixed'),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Randevu, ders, uçuş gibi kımıldatılamayan işler. '
              '"Günü kurtar" bunlara dokunmaz.',
              style: TextStyle(
                color: c.inkDim,
                fontSize: T.caption,
                height: 1.35,
              ),
            ),
          ),
          const SizedBox(width: S.md),
          Switch(
            value: _isFixed,
            onChanged: (v) => setState(() => _isFixed = v),
          ),
        ],
      ),
    );
  }

  Widget _placeRow() {
    return PropertyRow(
      icon: Ic.mapPin,
      label: 'Yer',
      value: _place.text.trim().isEmpty ? 'Boş' : _place.text.trim(),
      open: _open == 'place',
      onTap: () => _toggle('place'),
      // Öneriler var olan işlerin yer alanlarından geliyor (plan K7′);
      // dışarıya sorulan bir yer servisi yok.
      child: PlaceField(
        controller: _place,
        history: [for (final t in ref.read(appStoreProvider).tasks) t.place],
        onChanged: (_) => setState(() {}),
      ),
    );
  }

  Widget _noteRow(AppPalette c) {
    final hasNote = _drawMode ? !_sketch.isEmpty : _note.text.trim().isNotEmpty;
    return PropertyRow(
      icon: Ic.notepad,
      label: 'Açıklama',
      value: hasNote ? (_drawMode ? 'Çizim' : _note.text.trim()) : 'Boş',
      open: _open == 'note',
      onTap: () => _toggle('note'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SegToggle(
            drawMode: _drawMode,
            onChanged: (v) => setState(() => _drawMode = v),
          ),
          const SizedBox(height: S.md),
          if (_drawMode)
            DrawingCanvas(controller: _sketch, color: _color)
          else
            InkField(
              controller: _note,
              onChanged: (_) => setState(() {}),
              builder: (context, keyboardType, focus) => TextField(
                keyboardType: keyboardType,
                focusNode: focus,
                controller: _note,
                minLines: 2,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                style: TextStyle(color: c.ink, fontSize: T.strong),
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(hintText: 'Bir şeyler yaz…'),
              ),
            ),
        ],
      ),
    );
  }

  Widget _footer(AppPalette c) {
    return Container(
      padding: const EdgeInsets.fromLTRB(S.lg, S.md, S.lg, S.lg),
      decoration: BoxDecoration(
        color: c.surfaceAlt,
        border: Border(top: BorderSide(color: c.lineSoft)),
        boxShadow: c.shadowSm,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              _summary(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: c.inkFaint,
                fontSize: T.caption,
                height: 1.35,
              ),
            ),
          ),
          const SizedBox(width: S.md),
          ElevatedButton(
            onPressed: _save,
            child: Text(widget.existing == null ? 'Ekle' : 'Kaydet'),
          ),
        ],
      ),
    );
  }

  /// Saat ya da süre değişince aralık işi içine alacak kadar genişler.
  void _fitWindowToTask() {
    final start = _start;
    final ws = _windowStart;
    final we = _windowEnd;
    if (start == null || ws == null || we == null) return;
    if (start < ws) _windowStart = start;
    if (start + _duration > we) _windowEnd = start + _duration;
  }

  String _summary() {
    final parts = <String>[
      _isRoutine
          ? Repeat(_repeatType, weekdays: _weekdays).describe(_date)
          : fmtDate(_date),
      if (_start != null)
        _duration > 0
            ? '${Task.formatTime(_start!)} · ${Task.formatDuration(_duration)}'
            : Task.formatTime(_start!),
      if (_place.text.trim().isNotEmpty) _place.text.trim(),
    ];
    return parts.join('  ·  ');
  }

  Future<void> _addCustomCategory() async {
    final added = await addCategoryFlow(context, ref);
    if (added == null || !mounted) return;
    setState(() {
      _color = added.color;
      _categoryName = added.name;
    });
  }

  Widget _chip(String text, bool selected, VoidCallback onTap) =>
      ChoiceChipTile(text: text, selected: selected, onTap: onTap);
}
