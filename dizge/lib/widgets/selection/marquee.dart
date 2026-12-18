/// Kutu çizerek seçim (çoklu seçim planı §3): masaüstündeki gibi boş bir
/// yerde farenin sol tuşuyla sürükle, kutuya değen işler seçilsin.
library;

import 'dart:async';

import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kPrimaryMouseButton;
import 'package:flutter/widgets.dart';

import '../../core/task_selection.dart';
import '../../models/task.dart';
import '../../theme.dart';
import 'selection_scope.dart';

/// Altındaki [SelectableItem]'ları kutuyla seçtiren alan.
///
/// Yalnız fare: parmakta aynı hareket kaydırma, kalemde yazı. Kutu bir işin
/// **üstünden** başlamaz — orası işin kendi jestlerinin (önizleme, taşıma);
/// gezginde de dosyanın üstünden başlayan sürükleme dosyayı taşır.
///
/// [slop]'tan kısa bir hareket kutu sayılmaz: boş yere tık eskisi gibi tık
/// kalsın (haftalıkta o saate iş ekler). Kutu çizildiyse arkasından gelen
/// tık yutulmalı; altındaki dokunma hedefleri bunu [consumedTap] ile sorar.
class MarqueeSelect extends StatefulWidget {
  const MarqueeSelect({super.key, required this.child, this.canStartAt});

  final Widget child;

  /// Kutu bu basıştan başlayabilir mi ([local] alanın kendi koordinatı).
  /// Verilmezse: nokta kayıtlı bir işin üstünde değilse evet.
  final bool Function(PointerDownEvent event, Offset local)? canStartAt;

  /// Kutunun sayılması için en az bu kadar sürüklenmeli (piksel).
  static const double slop = 6;

  /// Bir kutu şu an çiziliyor ya da az önce bitti mi. Ekranın her yerinden
  /// sayfa çeviren fırlatma ([PageSwipe]) buna bakar: hızlı çizilen yatay bir
  /// kutu ayı değiştirmesin.
  static bool get busy => _busy;
  static bool _busy = false;

  /// [context]'in üstündeki alanda az önce bir kutu çizildi mi; çizildiyse
  /// bu tık kutunun bitişidir, bir şey açmamalı.
  static bool consumedTap(BuildContext context) =>
      context.findAncestorStateOfType<MarqueeSelectState>()?.tapConsumed ??
      false;

  @override
  State<MarqueeSelect> createState() => MarqueeSelectState();
}

class MarqueeSelectState extends State<MarqueeSelect> {
  final Set<_SelectableItemState> _items = {};

  int? _pointer;
  Offset _origin = Offset.zero;
  Offset _lastGlobal = Offset.zero;
  Rect? _rect;
  bool _additive = false;
  List<SelectedTask> _base = const [];
  bool _swallowTap = false;

  Timer? _autoScroll;
  double _velocity = 0;
  static const double _edgeZone = 48;
  static const double _maxScrollPerTick = 14;

  /// Kutu şu an çiziliyor mu.
  bool get active => _rect != null;

  /// Son basış bir kutu çizerek bitti mi; bittiyse arkasından gelen tık
  /// yutulmalı. Bir sonraki basışta sıfırlanır.
  bool get tapConsumed => _swallowTap;

  @override
  void dispose() {
    _stopAutoScroll();
    if (_pointer != null) MarqueeSelect._busy = false;
    super.dispose();
  }

  RenderBox? get _box {
    final box = context.findRenderObject() as RenderBox?;
    return (box != null && box.attached && box.hasSize) ? box : null;
  }

  /// Kayıtlı bir işin bu alandaki dikdörtgeni.
  Rect? _rectOf(_SelectableItemState item, RenderBox host) {
    if (!item.mounted) return null;
    final box = item.context.findRenderObject() as RenderBox?;
    if (box == null || !box.attached || !box.hasSize) return null;
    return MatrixUtils.transformRect(
      box.getTransformTo(host),
      Offset.zero & box.size,
    );
  }

  bool _onItem(Offset local) {
    final host = _box;
    if (host == null) return false;
    return _items.any((i) => _rectOf(i, host)?.contains(local) ?? false);
  }

  void _down(PointerDownEvent e) {
    _swallowTap = false;
    if (e.kind != PointerDeviceKind.mouse ||
        e.buttons != kPrimaryMouseButton ||
        _pointer != null) {
      return;
    }
    final scope = context.getInheritedWidgetOfExactType<SelectionScope>();
    if (scope == null || !scope.marquee) return;
    final host = _box;
    if (host == null) return;
    final local = host.globalToLocal(e.position);
    if (!(widget.canStartAt?.call(e, local) ?? !_onItem(local))) return;

    _pointer = e.pointer;
    _origin = local;
    _lastGlobal = e.position;
    _additive = selectionModifierHeld;
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _lastGlobal = e.position;
    final host = _box;
    if (host == null) return;
    final local = host.globalToLocal(e.position);
    if (_rect == null) {
      if ((local - _origin).distance < MarqueeSelect.slop) return;
      final selection = SelectionScope.read(context);
      if (selection == null) return;
      _base = _additive ? selection.entries : const [];
      MarqueeSelect._busy = true;
    }
    _update(local);
    _updateAutoScroll(e.position);
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    _stopAutoScroll();
    if (_rect == null) return;
    _swallowTap = true;
    setState(() => _rect = null);
    // Fırlatma jesti bu olayın içinde sonuçlanıyor; kapı ondan sonra açılsın.
    scheduleMicrotask(() => MarqueeSelect._busy = false);
  }

  void _update(Offset local) {
    final host = _box;
    final selection = SelectionScope.read(context);
    if (host == null || selection == null) return;
    final rect = Rect.fromPoints(_origin, local);
    setState(() => _rect = rect);

    final hits = <SelectedTask>[
      ..._base,
      for (final item in _items)
        if (_rectOf(item, host)?.overlaps(rect) ?? false)
          (task: item.widget.task, day: item.widget.day),
    ];
    selection.replaceWith(hits);
  }

  // --- Kenarda kendiliğinden kaydırma ----------------------------------------

  ScrollableState? get _vertical {
    final s = context.findAncestorStateOfType<ScrollableState>();
    if (s == null || axisDirectionToAxis(s.axisDirection) != Axis.vertical) {
      return null;
    }
    return s;
  }

  void _updateAutoScroll(Offset global) {
    final scrollable = _vertical;
    final box = scrollable?.context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final y = box.globalToLocal(global).dy;
    final h = box.size.height;

    var v = 0.0;
    if (y < _edgeZone) {
      v = -(1 - (y / _edgeZone).clamp(0.0, 1.0)) * _maxScrollPerTick;
    } else if (y > h - _edgeZone) {
      v = (1 - ((h - y) / _edgeZone).clamp(0.0, 1.0)) * _maxScrollPerTick;
    }
    _velocity = v;
    if (v == 0) return _stopAutoScroll();
    _autoScroll ??= Timer.periodic(
      const Duration(milliseconds: 16),
      (_) => _tick(),
    );
  }

  void _tick() {
    final position = _vertical?.position;
    if (!mounted || _rect == null || position == null) {
      return _stopAutoScroll();
    }
    final target = (position.pixels + _velocity).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (target == position.pixels) return;
    position.jumpTo(target);
    // İçerik kaydı, parmak yerinde: kutunun ucu içerikte ilerledi.
    final host = _box;
    if (host != null) _update(host.globalToLocal(_lastGlobal));
  }

  void _stopAutoScroll() {
    _autoScroll?.cancel();
    _autoScroll = null;
    _velocity = 0;
  }

  @override
  Widget build(BuildContext context) {
    final rect = _rect;
    final c = context.colors;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: _up,
      onPointerCancel: _up,
      child: Stack(
        fit: StackFit.passthrough,
        clipBehavior: Clip.none,
        children: [
          widget.child,
          if (rect != null)
            Positioned.fromRect(
              rect: rect,
              child: IgnorePointer(
                child: DecoratedBox(
                  key: const ValueKey('marquee-rect'),
                  decoration: BoxDecoration(
                    color: c.accent.withValues(alpha: 0.12),
                    border: Border.all(color: c.accent),
                    borderRadius: R.radiusXs,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Kutunun bulabileceği bir iş (haftalık blok, aylık satır).
///
/// Üstündeki [MarqueeSelect]'e kendini kaydeder; kutu çizilirken alan
/// kayıtlıların ekrandaki yerine bakar. Alan yoksa hiçbir şey yapmaz.
class SelectableItem extends StatefulWidget {
  const SelectableItem({
    super.key,
    required this.task,
    required this.day,
    required this.child,
  });

  final Task task;
  final DateTime day;
  final Widget child;

  @override
  State<SelectableItem> createState() => _SelectableItemState();
}

class _SelectableItemState extends State<SelectableItem> {
  MarqueeSelectState? _host;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final host = context.findAncestorStateOfType<MarqueeSelectState>();
    if (host == _host) return;
    _host?._items.remove(this);
    _host = host?.._items.add(this);
  }

  @override
  void dispose() {
    _host?._items.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Seçili işin köşesindeki ✓: renk tek başına bilgi taşımasın (WCAG 1.4.1).
class SelectedMark extends StatelessWidget {
  const SelectedMark({super.key, this.size = 14});

  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      key: const ValueKey('selected-mark'),
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: c.accent,
        shape: BoxShape.circle,
        border: Border.all(color: c.surface, width: 1.5),
      ),
      child: Icon(Ic.check, size: size - 5, color: c.onAccent),
    );
  }
}
