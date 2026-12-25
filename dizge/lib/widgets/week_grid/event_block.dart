/// Izgaradaki tek bir işi çizen blok ve süre tutamağının jest tanıyıcısı.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../core/due_labels.dart';
import '../../core/task_selection.dart';
import '../../models/task.dart';
import '../../theme.dart';
import '../cancel_action.dart';
import '../due_badge.dart';
import '../owner_avatar.dart';
import '../pressable.dart';
import '../selection/marquee.dart' show SelectedMark;
import 'block_preview.dart';

class EventBlock extends StatefulWidget {
  const EventBlock({
    super.key,
    required this.task,
    required this.day,
    required this.done,
    required this.skipped,
    required this.compact,
    this.dimmed = false,
    this.onCancel,
    required this.onEdit,
    this.onRename,
    this.onColorChange,
    required this.onToggleDone,
    required this.onDuplicate,
    required this.onDelete,
    this.onDeleteWeek,
    required this.onLongPressStart,
    required this.onLongPressMoveUpdate,
    required this.onLongPressEnd,
    required this.onResizeStart,
    required this.onResizeUpdate,
    required this.onResizeEnd,
    this.timeLabel,
    this.continued = false,
    this.resizable = true,
    this.onSplit,
    this.habitProgress,
    this.onPopoverOpened,
    this.onPopoverClosed,
    this.selected = false,
    this.onSelectToggle,
    this.modifierHeld,
  });

  final Task task;
  final DateTime day;
  final bool done;

  /// Rutin bugünlüğüne atlandı mı? Tamamlanmadan ayrı bir durum: ikisi de üstü
  /// çizili görünür ama atlanan iş **yapılmadı**, yalnız bugünlüğüne geçildi.
  /// Ayrımı yalnız ekran okuyucu cümlesi ve [Task.completedOn] taşıyor.
  final bool skipped;

  /// Blok kısaysa başlık ve saat tek satırda birleşir.
  final bool compact;

  /// Enerji filtresi bu bloğu eledi mi? Solgunluğu üstteki [Opacity] veriyor;
  /// burada yalnızca ekran okuyucuya söylemek için duruyor — solgunluk göze
  /// görünüyorsa kulağa da görünmeli.
  final bool dimmed;

  /// İşin bu gününü iptal eder / iptali geri alır.
  ///
  /// Tek bir geri çağrı, çünkü kullanıcı için tek bir eylem: "bugün bunu
  /// geçiyorum". Rutinde günün atlanması, tek günlük işte havuza alınması
  /// demek — ama bloğun bunu bilmesi gerekmiyor (plan K3). Eskiden burada
  /// `onMoveToPool` ve `onToggleSkip` diye iki alan vardı ve menüde iki ayrı
  /// satır olarak görünüyorlardı.
  final VoidCallback? onCancel;

  /// Tam düzenleyiciyi açar. Bloğa tıklamak artık doğrudan buraya gitmiyor —
  /// önce hafif bir önizleme açılıyor, "Düzenle" oradan çağırıyor.
  final VoidCallback onEdit;

  /// Önizleme kartında başlığa tıklayınca hızlı ad değişimi.
  final ValueChanged<String>? onRename;

  /// Önizleme kartında renk noktasına tıklayınca hızlı renk değişimi.
  final ValueChanged<Color>? onColorChange;

  /// İşin bu gününü tamamlar / geri alır. Önizleme kartındaki kutu ve sağ tık
  /// menüsündeki "Yaptım" aynı yere gidiyor.
  final VoidCallback onToggleDone;

  final VoidCallback onDuplicate;
  final VoidCallback onDelete;
  final VoidCallback? onDeleteWeek;

  final void Function(LongPressStartDetails) onLongPressStart;
  final void Function(LongPressMoveUpdateDetails) onLongPressMoveUpdate;
  final void Function(LongPressEndDetails) onLongPressEnd;
  final VoidCallback onResizeStart;
  final void Function(DragUpdateDetails) onResizeUpdate;
  final VoidCallback onResizeEnd;

  /// Bölünmüş işin bir parçasında o parçanın saati ("09:00 – 10:30"); null
  /// ise işin kendi saati.
  final String? timeLabel;

  /// Bölünmüş işin ilk parçası değil: başlık hafifçe geri çekilir, iş aynı
  /// ama göz ilk parçadan okumaya başlasın.
  final bool continued;

  /// Süre tutamağı var mı? Bölünmüş işte yalnız son parçada var: süreyi
  /// değiştirmek son parçayı uzatmak demek.
  final bool resizable;

  /// "İşi böl"; null ise satır görünmez (çoklu saat, süresiz iş).
  ///
  /// Uzun basıp bırakınca açılan menüden geldiyse basılan nokta (küresel),
  /// sağ tık ya da önizlemeden geldiyse null — ızgara ortadan böler.
  final void Function(Offset? globalPosition)? onSplit;

  /// Aynı adlı alışkanlığın bu haftaki yapılan/hedefi ("1/3"); null ise yok.
  final String? habitProgress;

  /// Önizleme ya da seçenek menüsü açıldığında çağrılır; kapatma işlevini iletir.
  final void Function(VoidCallback close)? onPopoverOpened;

  /// Önizleme ve seçenek menüsünün ikisi de kapandığında çağrılır.
  final VoidCallback? onPopoverClosed;

  /// Çoklu seçimde mi (çoklu seçim planı §3): vurgu çerçevesi ve köşede ✓.
  final bool selected;

  /// Ctrl + tık: önizleme açılmaz, blok seçime girer / çıkar. Null ise Ctrl
  /// + tık düz tık gibi önizleme açar.
  final VoidCallback? onSelectToggle;

  /// Ctrl basılı mı; verilmezse klavyenin kendisine bakılır.
  final bool Function()? modifierHeld;

  @override
  State<EventBlock> createState() => _EventBlockState();
}

class _EventBlockState extends State<EventBlock> {
  /// Bloğa tıklayınca açılan önizleme. Her blok kendi denetleyicisini tutuyor;
  /// ızgara ortak bir tane taşısaydı hangi bloğun açık olduğunu ayrıca
  /// izlemek gerekirdi.
  final _preview = ShadPopoverController();

  /// Uzun basıp **oynatmadan** bırakınca açılan seçenek menüsü (16 Ekim
  /// kararı). Sağ tık menüsüyle aynı satırlar; dokunmatikte sağ tık yok.
  final _menu = ShadContextMenuController();
  bool _popoverReportedOpen = false;

  @override
  void initState() {
    super.initState();
    _preview.addListener(_onPopoverChanged);
    _menu.addListener(_onPopoverChanged);
  }

  void _onPopoverChanged() {
    final isOpen = _preview.isOpen || _menu.isOpen;
    if (isOpen && !_popoverReportedOpen) {
      _popoverReportedOpen = true;
      widget.onPopoverOpened?.call(_closePopover);
    } else if (!isOpen && _popoverReportedOpen) {
      _popoverReportedOpen = false;
      widget.onPopoverClosed?.call();
    }
  }

  void _closePopover() {
    if (_preview.isOpen) _preview.hide();
    if (_menu.isOpen) _menu.hide();
  }
  Offset? _pressAt;
  Offset? _menuAt;

  /// Parmak bu kadar kıpırdadıysa taşımadır, menü açılmaz.
  static const double _stillSlop = 8;

  /// Düz tık önizlemeyi açar; Ctrl + tık bloğu seçime ekler/çıkarır.
  void _onTap() {
    final select = widget.onSelectToggle;
    final held = widget.modifierHeld?.call() ?? selectionModifierHeld;
    if (select != null && held) return select();
    _preview.toggle();
  }

  void _onLongPressStart(LongPressStartDetails d) {
    _pressAt = d.globalPosition;
    widget.onLongPressStart(d);
  }

  void _onLongPressEnd(LongPressEndDetails d) {
    widget.onLongPressEnd(d);
    final at = _pressAt;
    _pressAt = null;
    if (at == null || (d.globalPosition - at).distance > _stillSlop) return;
    setState(() => _menuAt = at);
    _menu.show();
  }

  /// Sağ tık menüsü ile uzun basma menüsünün ortak satırları. [splitAt] menü
  /// bir noktadan açıldıysa o nokta.
  List<Widget> _menuItems(bool done, {Offset? splitAt}) {
    void close(VoidCallback f) {
      _menu.hide();
      f();
    }

    return [
      // En üstte: uzun basmanın asıl sebebi bu satır.
      if (widget.onSplit case final split?)
        ShadContextMenuItem(
          leading: const Icon(Ic.scissors, size: I.sm),
          onPressed: () => close(() => split(splitAt)),
          child: const Text('İşi böl'),
        ),
      // Sağ tık menüsünün en sık istenen satırı. Fare kullanıcısının
      // kestirmesi, önizlemedeki kutuyu açmayı beklemesin.
      ShadContextMenuItem(
        leading: Icon(done ? Ic.xCircle : Ic.check, size: I.sm),
        onPressed: () => close(widget.onToggleDone),
        child: Text(done ? 'Geri al' : 'Yaptım'),
      ),
      ShadContextMenuItem(
        leading: const Icon(Ic.pencilSimple, size: I.sm),
        onPressed: () => close(widget.onEdit),
        child: const Text('Düzenle'),
      ),
      ShadContextMenuItem(
        leading: const Icon(Ic.copy, size: I.sm),
        onPressed: () => close(widget.onDuplicate),
        child: const Text('Kopyala'),
      ),
      // Tek satır: rutin de tek günlük iş de aynı etiketi görüyor. Ne olduğu
      // (gün atlandı / kenara alındı) bildirimde yazıyor — kullanıcıya
      // seçtirilmiyor, yalnız söyleniyor (plan K3).
      if (widget.onCancel case final cancel?)
        ShadContextMenuItem(
          leading: Icon(cancelIcon(widget.skipped), size: I.sm),
          onPressed: () => close(cancel),
          child: Text(cancelLabel(widget.skipped)),
        ),
      if (widget.task.isRoutine && widget.onDeleteWeek != null)
        ShadContextMenuItem(
          leading: const Icon(Ic.calendarX, size: I.sm),
          onPressed: () => close(widget.onDeleteWeek!),
          child: const Text('Bu haftayı sil'),
        ),
      ShadContextMenuItem(
        leading: const Icon(Ic.trash, size: I.sm),
        onPressed: () => close(widget.onDelete),
        child: const Text('Sil'),
      ),
    ];
  }

  /// Klavye odağı. Düğüm açıkça tutuluyor: `Focus`'un kendi ürettiği düğüme
  /// dışarıdan erişilemiyor ve blok, ızgaranın tek klavye hedefi.
  late final FocusNode _focusNode = FocusNode(
    debugLabel: 'blok-${widget.task.id}',
  );

  bool _focused = false;

  /// Fare bloğun üstünde mi? Süre tutamacı masaüstünde yalnız o zaman
  /// görünür (Taste: her blokta duran çizgi gürültüydü).
  bool _hovered = false;

  /// Dokunmatik cihazda üzerine gelme yok; tutamaç orada hep görünür kalır,
  /// yoksa süreyi değiştirmenin yolu kaybolur.
  static bool get _pointerIsMouse => switch (defaultTargetPlatform) {
    TargetPlatform.windows ||
    TargetPlatform.macOS ||
    TargetPlatform.linux => true,
    _ => false,
  };

  @override
  void dispose() {
    if (_popoverReportedOpen) {
      widget.onPopoverClosed?.call();
    }
    _preview.removeListener(_onPopoverChanged);
    _menu.removeListener(_onPopoverChanged);
    _focusNode.dispose();
    _preview.dispose();
    _menu.dispose();
    super.dispose();
  }

  /// Odaklıyken Enter düzenler, Delete/Backspace siler.
  ///
  /// Fare olmadan bir bloğa erişmenin başka yolu yoktu: ızgara tamamen jest
  /// üzerine kuruluydu ve klavyeyle yalnız başlık çubuğuna ulaşılabiliyordu.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (!node.hasPrimaryFocus) return KeyEventResult.ignored;
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    switch (event.logicalKey) {
      case LogicalKeyboardKey.enter:
      case LogicalKeyboardKey.numpadEnter:
        widget.onEdit();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.delete:
      case LogicalKeyboardKey.backspace:
        widget.onDelete();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.space:
        _preview.toggle();
        return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// Ekran okuyucunun duyduğu cümle: "Toplantı, Salı 14:00 – 15:30, Ali Okan,
  /// tamamlandı".
  ///
  /// Blok içindeki parçalar `excludeSemantics` ile susturuluyor; yoksa okuyucu
  /// başlığı, saati ve ikonları ayrı ayrı, bağlamsız okurdu.
  ///
  /// [ownerName] grup bağlamında dolu, kişiselde null (Y4.4f): rozet göze
  /// görünüyorsa kulağa da görünmeli — tersi, gören kullanıcının bildiği bir
  /// şeyi görmeyenden saklamak olurdu.
  String _semanticLabelWith(String? ownerName) {
    final task = widget.task;
    final parts = <String>[
      task.title.isEmpty ? 'Başlıksız' : task.title,
      '${_weekdayNames[widget.day.weekday - 1]} ${task.timeString}',
      ?ownerName,
      if (task.isRoutine) 'rutin',
      if (widget.done) 'tamamlandı',
      // Üstü çizili iki farklı sebeple olabiliyor; ekranda ikisi de aynı
      // görünüyorsa kulağa ayrı gelmeli.
      if (widget.skipped) 'bugünlük atlandı',
      if (widget.dimmed) 'bugünkü enerjinin üstünde',
      if (showsDue(task))
        '${kDueName.toLowerCase()} ${dueBadgeLabel(task, DateTime.now())}',
    ];
    return parts.join(', ');
  }

  static const _weekdayNames = [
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
    final task = widget.task;
    final done = widget.done;
    final compact = widget.compact;
    final c = context.colors;
    final style = c.event(task.color, done: done);
    final title = task.title.isEmpty ? 'Başlıksız' : task.title;

    final titleStyle = TextStyle(
      color: widget.continued ? style.ink.withValues(alpha: 0.75) : style.ink,
      fontSize: T.micro,
      height: 1.2,
      fontWeight: FontWeight.w600,
      decoration: (done || widget.skipped) ? TextDecoration.lineThrough : null,
      decorationColor: style.ink.withValues(alpha: 0.7),
    );
    final timeStyle = TextStyle(
      color: style.ink.withValues(alpha: 0.82),
      fontFamily: kMonoFamily,
      fontFamilyFallback: kFontFallback,
      letterSpacing: -0.3,
      fontSize: T.dense,
      height: 1.2,
      fontWeight: FontWeight.w500,
    );

    // Tamamlandı yalnız renge/çizgiye dayanmaz: ✓ ikonu da var (WCAG 1.4.1).
    final marks = <Widget>[
      if (done) Icon(Ic.check, size: compact ? 10 : 11, color: style.ink),
      // Atlanan gün de kendi işaretini taşıyor. ✓ ile aynı ikonu paylaşsaydı
      // "yaptım" ile "geçtim" ekranda ayırt edilemezdi.
      if (widget.skipped && !done)
        Icon(
          Ic.arrowUUpRight,
          size: compact ? 10 : 11,
          color: style.ink.withValues(alpha: 0.85),
        ),
      if (task.isRoutine)
        Icon(
          Ic.repeat,
          size: compact ? 9.5 : 10,
          color: style.ink.withValues(alpha: 0.85),
        ),
      // Süresiz iş (Z2): bir an. Blok 15 dakikalık yer kaplasa da işaret
      // "bu bir aralık değil" diyor.
      if (task.isPointInTime)
        Icon(
          Ic.target,
          size: compact ? 10 : 11,
          color: style.ink.withValues(alpha: 0.85),
        ),
      // Son gün (S4): blokta yalnız ⚑, metni ipucunda. Blok zaten dar ve
      // tarih yazısı başlığı yerdi; renk (yakın/geçti) ve ipucu yetiyor.
      if (showsDue(task)) DueBadge(task: task, compact: true, color: style.ink),
      // Alışkanlığa bağlı iş: haftanın ilerlemesi, soluk ve küçük. Blok
      // bozulmuyor; yalnız "bu haftanın kaçıncısı" diye fısıldıyor.
      if (widget.habitProgress case final p?)
        Text(
          p,
          style: TextStyle(
            color: style.ink.withValues(alpha: 0.6),
            fontSize: T.dense,
            height: 1.2,
            fontWeight: FontWeight.w600,
          ),
        ),
    ];

    // Sahiplik rozeti sağ üstte (Y4.4d). Kişisel bağlamda [OwnerAvatar]
    // kendini gizliyor, yani bu satır orada boş bir `SizedBox`tan ibaret.
    //
    // Başlığın **sonuna** konuyor, başına değil: baştaki her piksel başlığın
    // okunabilir uzunluğundan gidiyor ve 15 dakikalık blokta o pikseller
    // "Kahve"yi "Kah…" yapardı.
    final owner = <Widget>[
      if (task.ownerId != null) ...[
        const SizedBox(width: S.xs),
        OwnerAvatar(ownerId: task.ownerId, size: compact ? 12 : 14),
      ],
    ];

    final body = Container(
      padding: EdgeInsets.fromLTRB(S.xs, compact ? S.hair : S.xs, S.xs, S.hair),
      child: compact
          // Kısa blok: "Başlık · 09:00" tek satır.
          ? Row(
              children: [
                for (final mark in marks) ...[
                  mark,
                  const SizedBox(width: S.xs),
                ],
                Flexible(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: titleStyle,
                  ),
                ),
                const SizedBox(width: S.xs),
                Text(
                  widget.timeLabel?.split(' ').first ?? task.startString,
                  maxLines: 1,
                  style: timeStyle,
                ),
                ...owner,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Başlık kalan yüksekliğe sığdırılıyor: süre küçültülürken blok
                // 34 px'in hemen üstündeyken iki satırlık başlık + saat
                // satırı sığmıyordu (RenderFlex taşması). Saat satırı önde.
                Flexible(
                  child: Row(
                    children: [
                      for (final mark in marks) ...[
                        mark,
                        const SizedBox(width: S.xs),
                      ],
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: titleStyle,
                        ),
                      ),
                      ...owner,
                    ],
                  ),
                ),
                Text(
                  widget.timeLabel ?? task.timeString,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: timeStyle,
                ),
              ],
            ),
    );

    final showHandle = !_pointerIsMouse || _hovered || _focused;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Pressable(
        scale: 0.98,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              // Sahip adı cümlenin içine `Consumer` üzerinden giriyor: bloğun geri
              // kalanı bir provider'a bağlı değil ve öyle kalsın — burada uyanan
              // tek şey etiket.
              child: Consumer(
                builder: (context, ref, child) => Semantics(
                  button: true,
                  selected: widget.selected,
                  label: _semanticLabelWith(ownerNameFor(ref, task.ownerId)),
                  excludeSemantics: true,
                  onTap: widget.onEdit,
                  child: child,
                ),
                child: Focus(
                  key: ValueKey('focus-${task.id}'),
                  focusNode: _focusNode,
                  onKeyEvent: _onKey,
                  onFocusChange: (has) => setState(() => _focused = has),
                  child: DecoratedBox(
                    // Odak halkası bloğun *dışına* çiziliyor: içeri çizilseydi
                    // 15 dakikalık bir blokta yazının üstüne binerdi.
                    decoration: BoxDecoration(
                      borderRadius: R.radiusSm,
                      border: Border.all(
                        color: (_focused || widget.selected)
                            ? c.accent
                            : Colors.transparent,
                        width: 2,
                      ),
                    ),
                    position: DecorationPosition.foreground,
                    // Önizleme burada: bloğun tamamına çapalanır, böylece açılan
                    // kart bloğun kenarından çıkar, içindeki bir metnin yanından
                    // değil.
                    child: ShadPopover(
                      controller: _preview,
                      popover: (context) => Preview(
                        task: task,
                        day: widget.day,
                        done: done,
                        onEdit: () {
                          _preview.hide();
                          widget.onEdit();
                        },
                        onRename: widget.onRename,
                        onColorChange: widget.onColorChange,
                        // Kart kapanmıyor: bir işi işaretledikten sonra kartın
                        // kaybolması, "oldu mu" sorusunu cevapsız bırakırdı.
                        // Kutunun kendisi cevabı gösteriyor.
                        onToggleDone: widget.onToggleDone,
                        cancelled: widget.skipped,
                        onSplit: widget.onSplit == null
                            ? null
                            : () {
                                _preview.hide();
                                widget.onSplit!(null);
                              },
                        onCancel: widget.onCancel == null
                            ? null
                            : () {
                                _preview.hide();
                                widget.onCancel!();
                              },
                        onDeleteWeek: widget.onDeleteWeek == null
                            ? null
                            : () {
                                _preview.hide();
                                widget.onDeleteWeek!();
                              },
                      ),
                      // Sağ tık menüsü: içerideki uzun basma sürükleme başlatıyor ve
                      // `longPressEnabled` açık olsaydı taşımaya çalışan her el hareketi
                      // menüyü açardı. Menü yalnız sağ tıkla gelir.
                      child: ShadContextMenuRegion(
                        longPressEnabled: false,
                        // Dokunmatikte Shad dokunuşta da menü açıyor; burada
                        // dokunuş önizlemenin, uzun basma taşımanın ve
                        // seçeneklerin (`_menu`). Bu menü yalnız sağ tık.
                        tapEnabled: false,
                        items: _menuItems(done),
                        child: ShadContextMenu(
                          controller: _menu,
                          anchor: _menuAt == null
                              ? null
                              : ShadGlobalAnchor(_menuAt!),
                          items: _menuItems(done, splitAt: _menuAt),
                          child: GestureDetector(
                            onTap: _onTap,
                            onLongPressStart: _onLongPressStart,
                            onLongPressMoveUpdate: widget.onLongPressMoveUpdate,
                            onLongPressEnd: _onLongPressEnd,
                            child: MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: style.fill,
                                  borderRadius: R.radiusXs,
                                  // Yan yana aynı renkli iki blok birbirine karışmasın.
                                  border: Border.all(
                                    color: style.edge,
                                    width: 0.8,
                                  ),
                                ),
                                child: ClipRRect(
                                  borderRadius: R.radiusXs,
                                  child: Row(
                                    // Şerit bloğun tam boyunca inmeli; stretch olmazsa
                                    // içeriğin yüksekliği kadar kalıp yarım şerit gibi durur.
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      SizedBox(
                                        width: 3,
                                        child: ColoredBox(color: style.stripe),
                                      ),
                                      Expanded(
                                        child: compact
                                            // Kısa blokta başlık kırpılıyor; tam adı yalnız
                                            // burada tooltip veriyor. Uzun blokta zaten
                                            // görünüyor, orada tooltip gürültü olurdu.
                                            ? ShadTooltip(
                                                builder: (context) =>
                                                    Text(title),
                                                child: body,
                                              )
                                            : body,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Alt kenardaki süre tutamacı. Dikey sürükleme bu çocukta başladığı
            // için jest arenasında bloğun uzun basmasından önce gelir.
            //
            // Şerit bloğun İÇİNDE kalır: Stack sınırının dışına taşan piksel
            // dokunuş almaz, yani "bottom: -2" gibi bir taşma tutamağı sessizce
            // küçültürdü.
            if (widget.resizable)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 12,
                child: RawGestureDetector(
                  key: ValueKey('resize-${task.id}'),
                  behavior: HitTestBehavior.translucent,
                  gestures: {
                    _EagerVerticalDragRecognizer:
                        GestureRecognizerFactoryWithHandlers<
                          _EagerVerticalDragRecognizer
                        >(_EagerVerticalDragRecognizer.new, (recognizer) {
                          // Not: burada cascade (`..`) kullanılamaz — ok gövdeli
                          // lambda içinde cascade geri çağırıma bağlanır.
                          recognizer.onStart = (_) => widget.onResizeStart();
                          recognizer.onUpdate = widget.onResizeUpdate;
                          recognizer.onEnd = (_) => widget.onResizeEnd();
                          recognizer.onCancel = widget.onResizeEnd;
                        }),
                  },
                  child: MouseRegion(
                    cursor: SystemMouseCursors.resizeUpDown,
                    child: Center(
                      child: AnimatedOpacity(
                        opacity: showHandle ? 1 : 0,
                        duration: Motion.of(context, Motion.fast),
                        child: Container(
                          width: 20,
                          height: 2.5,
                          decoration: BoxDecoration(
                            color: style.ink.withValues(alpha: 0.35),
                            borderRadius: R.radiusHair,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (widget.selected)
              const Positioned(top: -5, left: -5, child: SelectedMark()),
          ],
        ),
      ),
    );
  }
}

/// Kaydırılabilir ızgara içindeki süre tutamağı için dikey sürükleme tanıyıcısı.
///
/// Neden özel: tutamak, dikey kaydırma yapan [SingleChildScrollView]'ın içinde
/// duruyor. İkisi de dikey sürüklemeyi tanıdığı için jest arenasında kaydırma
/// kazanıyor ve tutamak **hiç çalışmıyordu** — parmak tutamaktan aşağı
/// çekildiğinde blok yerine sayfa kayıyordu.
///
/// Çözüm: parmak tutamağa değdiği anda jesti sahiplen. Tutamak zaten 12
/// piksellik dar ve amacı belli bir hedef; oraya kasten dokunan kullanıcı
/// sayfayı kaydırmak istemiyordur.
class _EagerVerticalDragRecognizer extends VerticalDragGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }

  @override
  String get debugDescription => 'süre tutamağı (öncelikli dikey sürükleme)';
}
