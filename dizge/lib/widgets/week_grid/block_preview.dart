/// Bloğun iki hafif kopyası: tıklayınca açılan önizleme ve sürüklenen hayalet.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../models/task.dart';
import '../../theme.dart';
import '../cancel_action.dart';
import '../color_picker.dart';
import '../owner_avatar.dart';
import '../pressable.dart';
import '../task_check.dart';

/// Bloğa tıklayınca açılan hafif önizleme.
///
/// Neden doğrudan düzenleyici değil: bir işin ne olduğuna bakmak, onu
/// değiştirmekten çok daha sık yapılan bir şey. Tam sheet ekranı kaplayıp
/// takvimi gizliyordu; burada hafta arkada durmaya devam ediyor. Başlık ve
/// renk gibi hafif dokunuşlar kartın içinde anında yapılabiliyor; daha fazlası
/// için "Düzenle" tek tık uzakta.
class Preview extends StatefulWidget {
  const Preview({
    super.key,
    required this.task,
    required this.day,
    required this.done,
    required this.onEdit,
    required this.onToggleDone,
    this.cancelled = false,
    this.onCancel,
    this.onDeleteWeek,
    this.onSplit,
    this.onRename,
    this.onColorChange,
  });

  final Task task;
  final DateTime day;
  final bool done;
  final VoidCallback onEdit;

  /// İşin **bu gününü** tamamlar / geri alır.
  ///
  /// Kart açıldığında görünen ilk şey bu kutu. Eskiden burada yalnız
  /// tamamlanmışlığı *bildiren* soluk bir ✓ ikonu vardı: takvimden bir işi
  /// yaptım demenin hiçbir yolu yoktu, tek yer gün görünümüydü.
  final VoidCallback onToggleDone;

  /// İş bu gün için iptal edilmiş mi? Başlığın üstü çizili görünmesini de bu
  /// belirliyor: iptal edilen iş, tamamlanan iş gibi "bugünkü listeden düştü".
  final bool cancelled;

  /// İşin bu gününü iptal eder / iptali geri alır. Tek düğme, tek etiket:
  /// rutinde günü atlamak, tek günlük işte havuza almak demek ama kart bunu
  /// bilmiyor (plan K3). Havuz bağlanmamışken null.
  final VoidCallback? onCancel;

  /// Rutini bu haftanın tüm günlerinden siler / gizler.
  final VoidCallback? onDeleteWeek;

  /// "İşi böl" — dokunmatikte sağ tık yok, uzun basmayı bilmeyen de buradan
  /// ulaşsın. Bölünemeyen işte null.
  final VoidCallback? onSplit;

  /// Başlığa dokununca satır içi yeniden adlandırma; null ise salt okunur.
  final ValueChanged<String>? onRename;

  /// Renk noktasına dokununca hızlı renk değişimi; null ise salt okunur.
  final ValueChanged<Color>? onColorChange;

  @override
  State<Preview> createState() => _PreviewState();
}

class _PreviewState extends State<Preview> {
  late final TextEditingController _titleController = TextEditingController(
    text: widget.task.title,
  );
  late final FocusNode _titleFocus = FocusNode(
    debugLabel: 'preview-title',
    onKeyEvent: _onTitleKey,
  );

  bool _editingTitle = false;
  bool _cancellingTitle = false;
  bool _titleHovered = false;
  bool _pickingColor = false;
  bool _colorHovered = false;

  @override
  void initState() {
    super.initState();
    _titleFocus.addListener(_onTitleFocusChanged);
  }

  @override
  void didUpdateWidget(Preview old) {
    super.didUpdateWidget(old);
    if (old.task.id != widget.task.id) {
      _editingTitle = false;
      _pickingColor = false;
      _titleController.text = widget.task.title;
    } else if (!_editingTitle && _titleController.text != widget.task.title) {
      _titleController.text = widget.task.title;
    }
  }

  @override
  void dispose() {
    _titleFocus.removeListener(_onTitleFocusChanged);
    _titleFocus.dispose();
    _titleController.dispose();
    super.dispose();
  }

  KeyEventResult _onTitleKey(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape) {
      _cancelEditingTitle();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _onTitleFocusChanged() {
    if (!_titleFocus.hasFocus && _editingTitle && !_cancellingTitle) {
      _commitTitle();
    }
  }

  void _startEditingTitle() {
    if (widget.onRename == null || _editingTitle) return;
    _cancellingTitle = false;
    _titleController.text = widget.task.title;
    _titleController.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _titleController.text.length,
    );
    setState(() {
      _editingTitle = true;
      _pickingColor = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _editingTitle) _titleFocus.requestFocus();
    });
  }

  void _cancelEditingTitle() {
    if (!_editingTitle) return;
    _cancellingTitle = true;
    _titleController.text = widget.task.title;
    setState(() => _editingTitle = false);
    _titleFocus.unfocus();
    _cancellingTitle = false;
  }

  void _commitTitle() {
    if (!_editingTitle) return;
    final next = _titleController.text.trim();
    setState(() => _editingTitle = false);
    if (next.isNotEmpty && next != widget.task.title) {
      widget.onRename?.call(next);
    } else {
      _titleController.text = widget.task.title;
    }
  }

  void _toggleColorPicker() {
    if (widget.onColorChange == null) return;
    if (_editingTitle) _commitTitle();
    setState(() => _pickingColor = !_pickingColor);
  }

  Widget _buildColorIndicator(AppPalette c, EventStyle style) {
    if (widget.onColorChange == null) {
      // Bloktaki şeridin küçük yankısı: hangi bloğu açtığın belli olsun.
      return Container(
        width: 3,
        height: 16,
        margin: const EdgeInsets.only(top: S.hair, right: S.sm),
        decoration: BoxDecoration(
          color: style.stripe,
          borderRadius: R.radiusHair,
        ),
      );
    }

    final active = _pickingColor || _colorHovered;
    return Padding(
      padding: const EdgeInsets.only(right: S.xs),
      child: Semantics(
        button: true,
        toggled: _pickingColor,
        label: 'Rengi değiştir',
        child: Tooltip(
          message: 'Rengi değiştir',
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _colorHovered = true),
            onExit: (_) => setState(() => _colorHovered = false),
            child: GestureDetector(
              key: const ValueKey('preview-color-trigger'),
              behavior: HitTestBehavior.opaque,
              onTap: _toggleColorPicker,
              child: AnimatedContainer(
                duration: Motion.of(context, Motion.fast),
                curve: Motion.curve,
                padding: const EdgeInsets.all(S.xs),
                decoration: BoxDecoration(
                  color: active ? c.hover : Colors.transparent,
                  borderRadius: R.radiusXs,
                ),
                child: AnimatedContainer(
                  duration: Motion.of(context, Motion.fast),
                  curve: Motion.curve,
                  width: I.xs,
                  height: I.xs,
                  decoration: BoxDecoration(
                    color: style.stripe,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: _pickingColor
                          ? c.ink
                          : (_colorHovered ? c.inkDim : Colors.transparent),
                      width: 1.5,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTitle(AppPalette c) {
    final task = widget.task;
    final titleText = task.title.isEmpty ? 'Başlıksız' : task.title;
    final titleStyle = TextStyle(
      color: c.ink,
      fontSize: T.strong,
      fontWeight: FontWeight.w600,
      height: 1.25,
    );

    if (_editingTitle) {
      return Container(
        padding: const EdgeInsets.symmetric(
          horizontal: S.xs,
          vertical: S.hair,
        ),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: R.radiusXs,
          border: Border.all(color: c.accent),
        ),
        child: TextField(
          key: const ValueKey('preview-title-field'),
          controller: _titleController,
          focusNode: _titleFocus,
          autofocus: true,
          maxLines: 1,
          textInputAction: TextInputAction.done,
          textCapitalization: TextCapitalization.sentences,
          style: titleStyle,
          onSubmitted: (_) => _commitTitle(),
          onTapOutside: (_) => _commitTitle(),
          decoration: InputDecoration(
            isDense: true,
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            contentPadding: EdgeInsets.zero,
            hintText: 'Başlıksız',
            hintStyle: titleStyle.copyWith(color: c.inkFaint),
          ),
        ),
      );
    }

    final text = Text(
      titleText,
      style: titleStyle.copyWith(
        decoration: (widget.done || widget.cancelled)
            ? TextDecoration.lineThrough
            : null,
      ),
    );

    if (widget.onRename == null) return text;

    return Semantics(
      button: true,
      hint: 'Başlığı düzenlemek için dokun',
      child: Tooltip(
        message: 'Başlığı düzenle',
        waitDuration: const Duration(milliseconds: 500),
        child: MouseRegion(
          cursor: SystemMouseCursors.text,
          onEnter: (_) => setState(() => _titleHovered = true),
          onExit: (_) => setState(() => _titleHovered = false),
          child: GestureDetector(
            key: const ValueKey('preview-title'),
            behavior: HitTestBehavior.opaque,
            onTap: _startEditingTitle,
            child: AnimatedContainer(
              duration: Motion.of(context, Motion.fast),
              curve: Motion.curve,
              padding: const EdgeInsets.symmetric(
                horizontal: S.xs,
                vertical: S.hair,
              ),
              decoration: BoxDecoration(
                color: _titleHovered ? c.hover : Colors.transparent,
                borderRadius: R.radiusXs,
              ),
              child: text,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final task = widget.task;
    final style = c.event(task.color, done: widget.done);

    // Bloğun kendisinde yer yok diye kırpılan alanlar burada tam görünür.
    final details = <(IconData, String)>[
      (Ic.clock, task.timeString),
      // Bölünmüş işte parçalar ve net süre: "09:00–12:00 · 13:00–15:00".
      if (task.hasGaps)
        (
          Ic.scissors,
          '${task.segmentsString} · ${task.durationString} çalışma',
        ),
      if (task.repeat.type != RepeatType.once)
        (Ic.repeat, task.repeat.describe(task.date)),
      if (task.categoryName.isNotEmpty) (Ic.tag, task.categoryName),
      if (task.place.isNotEmpty) (Ic.mapPin, task.place),
      if (task.note.isNotEmpty) (Ic.notepad, task.note),
    ];

    return ConstrainedBox(
      // 260px'ti; "Kenara al" eklenince iki düğme 43 piksel taştı. Düğmelerden
      // birini ikona indirmek yerine kart genişledi: ikisi de tek kelimeyle
      // anlaşılmayan eylemler.
      constraints: const BoxConstraints(maxWidth: 320),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildColorIndicator(c, style),
              Expanded(child: _buildTitle(c)),
              // Durum bildiren ikonun yerinde artık dokunulabilir bir kutu
              // var. Aynı köşe, aynı boy — fark, işe yarıyor olması.
              TaskCheck(
                done: widget.done,
                onToggle: widget.onToggleDone,
                label: task.title.isEmpty ? 'Başlıksız' : task.title,
              ),
            ],
          ),
          AnimatedSize(
            duration: Motion.of(context, Motion.fast),
            curve: Motion.curve,
            alignment: Alignment.topCenter,
            child: _pickingColor && widget.onColorChange != null
                ? Padding(
                    padding: const EdgeInsets.only(top: S.sm),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(S.sm),
                      decoration: BoxDecoration(
                        color: c.surface,
                        borderRadius: R.radiusSm,
                        border: Border.all(color: c.lineSoft),
                      ),
                      child: ColorDots(
                        colors: kTaskColors,
                        names: kTaskColorNames,
                        selected: task.color,
                        size: I.lg,
                        onPick: widget.onColorChange!,
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          const SizedBox(height: S.sm),
          // "Kimin işi" satırı (Y4.4f). Detay listesinin **üstünde**: saatten
          // önce gelen soru, paylaşılan bir takvimde "bu benim mi" sorusu.
          // Kişisel bağlamda kendini gizliyor.
          if (task.ownerId != null)
            Padding(
              padding: const EdgeInsets.only(bottom: S.xs),
              child: OwnerLine(
                ownerId: task.ownerId,
                style: TextStyle(
                  color: c.inkDim,
                  fontSize: T.caption,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          for (final (icon, text) in details)
            Padding(
              padding: const EdgeInsets.only(bottom: S.xs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: I.xs, color: c.inkFaint),
                  const SizedBox(width: S.xs),
                  Expanded(
                    child: Text(
                      text,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: c.inkDim,
                        fontSize: T.caption,
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: S.sm),
          // İki kat: üstte ikincil eylemler, altta tam genişlikte "Düzenle".
          // Eskiden hepsi tek `Wrap`'teydi; üç ikincil eylem varken "Düzenle"
          // tek başına ikinci satıra düşüp sağda sarkıyordu — kart taşmış
          // gibi görünüyordu. Artık ikinci satır her zaman var ve kasıtlı.
          // İkinciller hâlâ `Wrap`: "İptali geri al" ya da büyük metin
          // ölçeğinde kendi içinde kırılabilsinler.
          Wrap(
            spacing: S.xs,
            runSpacing: S.xs,
            children: [
              // "Bugün iptal" burada, sağ tık menüsünde olduğu gibi: sağ tık
              // dokunmatik ekranda hiç yok, menüye orada ulaşılamıyor.
              // Önizleme her iki girdi türünde de tek dokunuşla açılıyor.
              //
              // Tek düğme: eskiden rutin "Bugün atla", tek günlük iş "Kenara
              // al" diyordu ve kart hangisini çizeceğine kendisi karar
              // veriyordu. İki etiket aynı niyetin iki adıydı.
              //
              // İkonsuz: iki kelimelik etiketin yanında ikon, sıranın
              // kırılma eşiğini boş yere aşağı çekiyordu.
              if (widget.onCancel != null)
                Pressable(
                  child: ShadButton.ghost(
                    size: ShadButtonSize.sm,
                    onPressed: widget.onCancel,
                    child: Text(cancelLabel(widget.cancelled)),
                  ),
                ),
              if (widget.onDeleteWeek != null && task.isRoutine)
                Pressable(
                  child: ShadButton.ghost(
                    size: ShadButtonSize.sm,
                    onPressed: widget.onDeleteWeek,
                    child: const Text('Bu haftayı sil'),
                  ),
                ),
              if (widget.onSplit != null)
                Pressable(
                  child: ShadButton.ghost(
                    size: ShadButtonSize.sm,
                    onPressed: widget.onSplit,
                    child: const Text('İşi böl'),
                  ),
                ),
            ],
          ),
          const SizedBox(height: S.xs),
          Pressable(
            child: ShadButton.outline(
              size: ShadButtonSize.sm,
              width: double.infinity,
              onPressed: widget.onEdit,
              child: const Text('Düzenle'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Sürüklenirken parmağı takip eden yükseltilmiş kopya + canlı saat rozeti.
class DragPreview extends StatelessWidget {
  const DragPreview({super.key, required this.task, required this.label});

  final Task task;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final style = c.event(task.color);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: style.fill,
        borderRadius: R.radiusXs,
        border: Border.all(color: c.surface, width: 1.5),
        boxShadow: c.shadowLg,
      ),
      // Sürüklenen kopya da yerdeki blokla aynı dili konuşur: solda şerit,
      // gövdede aynı soluk zemin. Farklı görünseydi parmağın altındaki şeyin
      // bırakılınca neye dönüşeceği belirsiz kalırdı.
      child: ClipRRect(
        borderRadius: R.radiusXs,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(width: 3, child: ColoredBox(color: style.stripe)),
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(S.xs, S.xs, S.xs, S.xs),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          color: style.ink,
                          fontFamily: kMonoFamily,
                          fontFamilyFallback: kFontFallback,
                          fontSize: T.micro,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: S.hair),
                      Flexible(
                        child: Text(
                          task.title.isEmpty ? 'Başlıksız' : task.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: style.ink.withValues(alpha: 0.9),
                            fontSize: T.micro,
                            height: 1.15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
