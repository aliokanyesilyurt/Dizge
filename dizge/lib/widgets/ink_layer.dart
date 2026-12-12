/// Kalem modu: uygulamanın tamamını yazılabilir yapan katman (kalem planı
/// K1, K2, K5).
///
/// Tek bir [InkLayer], `MaterialApp.builder` içinde her ekranın üstünde
/// durur. Ekranlar çizim kodu taşımaz; yalnız "buraya yazılırsa şu olur"
/// diyen [InkTarget]'lar koyar (Karar Ka).
///
/// Akış: vuruşlar öbeklenir (700 ms ya da uzağa/başka hedefe düşen vuruş),
/// öbek kapanınca mürekkep söner, yazı cihazda tanınır, hedef bir öneri
/// verir ve öneri ✓ ile kaydedilir (Karar Kc). Tanıma asla sessizce iş
/// oluşturmaz.
library;

import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../core/handwriting_recognizer.dart';
import '../core/ink_input.dart';
import '../core/ink_lines.dart';
import '../core/ink_logic.dart';
import '../core/usage_mode_controller.dart';
import '../core/web_mode.dart';
import '../data/app_store.dart';
import '../data/local_store.dart';
import '../data/persistence_providers.dart';
import '../models/agenda_page.dart';
import '../theme.dart';
import 'ink_stroke_recognizer.dart';
import 'undo_toast.dart';

// --- Mod ----------------------------------------------------------------------

/// Kalem modu şu an açık mı: mod seçili, web değil ve cihazda tanıma var
/// (ya da model iniyor).
final inkModeProvider = Provider<bool>((ref) {
  if (ref.watch(webModeProvider)) return false;
  if (ref.watch(usageModeProvider) != UsageMode.ajanda) return false;
  return ref.watch(handwritingRecognizerProvider).state !=
      RecognizerState.unavailable;
});

/// Bu cihazda kalem görüldü mü. Cihazın özelliği, tercih değil: hesaba
/// yazılmaz, yalnız bu cihazın deposunda durur (§4a).
const String kInkStylusSeenKey = 'device.inkStylusSeen';

class InkStylusMemory extends StateNotifier<bool> {
  InkStylusMemory(this._store) : super(_read(_store));

  /// Testlerde boş: yalnız bellekte tutulur.
  final LocalStore? _store;

  static bool _read(LocalStore? store) {
    try {
      return store?.readString(kInkStylusSeenKey) == '1';
    } catch (_) {
      return false;
    }
  }

  Future<void> seen() async {
    if (state) return;
    state = true;
    try {
      await _store?.writeString(kInkStylusSeenKey, '1');
    } catch (_) {
      // Depo kapalıysa bu oturumda hatırlamak da yeter.
    }
  }
}

final inkStylusSeenProvider = StateNotifierProvider<InkStylusMemory, bool>(
  (ref) => InkStylusMemory(ref.watch(localStoreProvider)),
);

// --- Hedef sözleşmesi ------------------------------------------------------------

/// Katmanın hedefe verdiği: tanınan metin ve yazının kapladığı alan (hedefin
/// kendi koordinatlarında).
@immutable
class InkDrop {
  const InkDrop({
    required this.text,
    required this.localBounds,
    required this.localStart,
    required this.finger,
  });

  final String text;
  final Rect localBounds;

  /// İlk vuruşun başladığı nokta: yazının **nereye** düştüğüne bu karar
  /// verir (§4a, telefon).
  final Offset localStart;

  /// Yazı parmakla mı yazıldı (süre yazının boyundan gelmez).
  final bool finger;
}

/// Hedefin yanıtı: ne olacağını anlatan bir etiket ve onaylanınca çalışacak
/// işlem. Hedef yazıyı istemiyorsa null döner.
@immutable
class InkProposal {
  const InkProposal({
    required this.where,
    required this.commit,
    this.immediate = false,
  });

  /// "Salı 14:00–15:00", "Havuz" gibi: yazının nereye gideceği.
  final String where;

  /// Onaylanınca (düzeltilmiş) metinle çalışır. Geri alma döndürürse geri
  /// alma bildirimi çıkar.
  final VoidCallback? Function(String text) commit;

  /// Onay beklemeden uygulanır: metin alanına yazmak gibi, sonucu zaten
  /// gözün önünde olan ve klavyeyle düzeltilebilen işler.
  final bool immediate;
}

typedef InkTextHandler = InkProposal? Function(InkDrop drop);

/// İşaret ([InkGesture]) bu hedefte uygulandıysa true.
typedef InkGestureHandler = bool Function(InkGesture gesture);

/// "Buraya yazılırsa şu olur" bildirimi. Kalem modu kapalıyken hiçbir şey
/// yapmaz; çocuğunu olduğu gibi çizer.
class InkTarget extends SingleChildRenderObjectWidget {
  const InkTarget({super.key, this.onText, this.onGesture, super.child});

  final InkTextHandler? onText;
  final InkGestureHandler? onGesture;

  @override
  RenderInkTarget createRenderObject(BuildContext context) =>
      RenderInkTarget(onText: onText, onGesture: onGesture);

  @override
  void updateRenderObject(BuildContext context, RenderInkTarget renderObject) {
    renderObject
      ..onText = onText
      ..onGesture = onGesture;
  }
}

/// Kendi çizim tuvali olan alan (ajanda yaprağı, görev eskizi): kalem
/// katmanı burada yazı almaz, kalem tuvale kalır.
class InkFree extends SingleChildRenderObjectWidget {
  const InkFree({super.key, super.child});

  @override
  RenderInkTarget createRenderObject(BuildContext context) =>
      RenderInkTarget(free: true);
}

/// Hedefin çizim nesnesi. Kendi kutusu içindeki her noktada isabet listesine
/// girer ama altını örtmez: dokunuşlar eskisi gibi çocuğa gider.
class RenderInkTarget extends RenderProxyBoxWithHitTestBehavior {
  RenderInkTarget({this.onText, this.onGesture, this.free = false})
    : super(behavior: HitTestBehavior.translucent);

  InkTextHandler? onText;
  InkGestureHandler? onGesture;

  /// [InkFree]: burada yazı yok.
  final bool free;
}

/// Hedef seçimi (Karar Ka): katman en üstte olduğu için Flutter'ın isabet
/// testi doğrudan sonuç vermez; katmanın **altındaki** ağaç elle sorulur.
/// İsabet listesi en derinden başlar: gün hücresinin içindeki blok, gün
/// hücresinden önce gelir. Açık bir sheet'in örttüğü ekran listeye hiç
/// girmez.
@visibleForTesting
List<RenderInkTarget> inkTargetsAt(RenderBox root, Offset global) {
  if (!root.attached || !root.hasSize) return const [];
  final result = BoxHitTestResult();
  root.hitTest(result, position: root.globalToLocal(global));
  return [
    for (final entry in result.path)
      if (entry.target case final RenderInkTarget t) t,
  ];
}

// --- Katman --------------------------------------------------------------------

/// Bekleyen öneri: hayalet önizleme.
class _Pending {
  _Pending({required this.proposal, required this.text, required this.anchor});

  final int id = _next++;
  static int _next = 0;
  final InkProposal proposal;
  String text;
  final Rect anchor;
}

/// Sönmekte olan mürekkep.
class _Fading {
  _Fading(this.strokes);
  final int id = _next++;
  static int _next = 0;
  final List<List<Offset>> strokes;
}

class InkLayer extends ConsumerStatefulWidget {
  const InkLayer({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<InkLayer> createState() => InkLayerState();
}

@visibleForTesting
class InkLayerState extends ConsumerState<InkLayer> {
  final _below = GlobalKey();
  final _overlay = GlobalKey<OverlayState>();
  late final OverlayEntry _previews = OverlayEntry(builder: _buildPreviews);

  final List<List<Offset>> _chunk = [];
  List<Offset>? _active;
  bool _chunkFinger = false;
  RenderInkTarget? _chunkTarget;
  Timer? _idle;

  final List<_Fading> _fading = [];
  bool _warmed = false;
  final List<_Pending> _pending = [];

  bool get _on => ref.read(inkModeProvider);

  InkLayout get _layout =>
      InkLayout.of(stylusSeen: ref.read(inkStylusSeenProvider));

  @override
  void dispose() {
    _idle?.cancel();
    super.dispose();
  }

  // --- Vuruşlar ---------------------------------------------------------------

  RenderBox? get _belowBox =>
      _below.currentContext?.findRenderObject() as RenderBox?;

  RenderInkTarget? _textTargetAt(Offset global) {
    final box = _belowBox;
    if (box == null) return null;
    for (final t in inkTargetsAt(box, global)) {
      if (t.onText != null) return t;
    }
    return null;
  }

  bool _allowAt(Offset global) {
    final box = _belowBox;
    if (box == null) return true;
    return !inkTargetsAt(box, global).any((t) => t.free);
  }

  void _down(PointerDownEvent e) {
    if (_on && isPenKind(e.kind)) {
      unawaited(ref.read(inkStylusSeenProvider.notifier).seen());
    }
  }

  void _start(List<Offset> points, PointerDeviceKind kind) {
    _idle?.cancel();
    final first = points.first;
    if (_chunk.isNotEmpty) {
      final target = _textTargetAt(first);
      if (inkStartsNewChunk(
        inkBounds(_chunk),
        first,
        targetChanged: target != _chunkTarget,
      )) {
        _close();
      }
    }
    if (_chunk.isEmpty) {
      _chunkTarget = _textTargetAt(first);
      _chunkFinger = false;
    }
    if (!isPenKind(kind)) _chunkFinger = true;
    setState(() => _active = List.of(points));
  }

  void _point(Offset p) {
    final active = _active;
    if (active == null) return;
    setState(() => active.add(p));
  }

  void _end() {
    final active = _active;
    if (active == null) return;
    setState(() {
      _chunk.add(active);
      _active = null;
    });
    _idle = Timer(kInkIdle, _close);
  }

  void _cancel() {
    setState(() => _active = null);
    if (_chunk.isNotEmpty) _idle = Timer(kInkIdle, _close);
  }

  /// Öbeği kapatır: mürekkep söner, öbek işlenir.
  void _close() {
    _idle?.cancel();
    if (_chunk.isEmpty) return;
    final strokes = List<List<Offset>>.of(_chunk);
    final finger = _chunkFinger;
    _chunk.clear();
    _chunkTarget = null;
    setState(() => _fading.add(_Fading(strokes)));
    if (inkIsStray(strokes)) return;
    unawaited(_process(strokes, finger: finger));
  }

  Future<void> _process(
    List<List<Offset>> strokes, {
    required bool finger,
  }) async {
    final box = _belowBox;
    if (box == null) return;
    final start = strokes.first.first;
    final targets = inkTargetsAt(box, start);

    // 1) İşaret mi? Tanımaya hiç gitmez (§7).
    for (final t in targets) {
      final onGesture = t.onGesture;
      if (onGesture == null || !t.attached) continue;
      final local = [
        for (final s in strokes) [for (final p in s) t.globalToLocal(p)],
      ];
      final gesture = classifyInkGesture(local, Offset.zero & t.size);
      if (gesture != null && onGesture(gesture)) {
        HapticFeedback.lightImpact();
        return;
      }
      break; // Yalnız en derindeki işaret hedefi sorulur.
    }

    // 2) Yazı: hedeflerin koordinatlarını tanıma uzun sürse de doğru
    // kalsın diye şimdi al. En derinden başlanır; yazıyı istemeyen (null
    // dönen) hedef sırayı bir üsttekine bırakır.
    final globalBounds = inkBounds(strokes);
    final candidates = [
      for (final t in targets)
        if (t.onText != null && t.attached)
          (
            handler: t.onText!,
            bounds: t.globalToLocal(globalBounds.topLeft) & globalBounds.size,
            start: t.globalToLocal(start),
          ),
    ];

    final recognizer = ref.read(handwritingRecognizerProvider);
    var text = '';
    if (recognizer.isAvailable) {
      try {
        text = inkTitle(
          await recognizer.recognizeLines(splitIntoLines(strokes)),
        );
      } catch (_) {
        text = '';
      }
    } else {
      unawaited(recognizer.warmUp());
    }
    if (!mounted) return;

    InkProposal? proposal;
    for (final c in candidates) {
      proposal = c.handler(
        InkDrop(
          text: text,
          localBounds: c.bounds,
          localStart: c.start,
          finger: finger,
        ),
      );
      if (proposal != null) break;
    }
    final chosen = proposal;
    if (chosen == null) {
      _toAgenda(strokes);
      return;
    }
    if (chosen.immediate) {
      if (text.isEmpty) {
        _toast(
          recognizer.isAvailable
              ? 'Yazı okunamadı'
              : 'Tanıma hazırlanıyor, biraz sonra yeniden dene',
        );
        return;
      }
      _commit(chosen, text);
      return;
    }
    setState(
      () => _pending.add(
        _Pending(proposal: chosen, text: text, anchor: globalBounds),
      ),
    );
    _previews.markNeedsBuild();
  }

  /// Hiçbir hedefe düşmeyen yazı kaybolmaz: bugünün ajanda yaprağına
  /// mürekkep olarak eklenir (§3).
  void _toAgenda(List<List<Offset>> strokes) {
    final store = ref.read(appStoreProvider);
    final today = DateTime.now();
    final page = store.agendaPage(today);
    final bounds = inkBounds(strokes);
    final existing = inkBounds([for (final s in page.strokes) s.points]);
    final top = page.strokes.isEmpty ? 24.0 : existing.bottom + 24;
    final shift = Offset(24, top) - bounds.topLeft;
    final color = context.colors.ink;
    store.saveAgendaPage(
      page.copyWith(
        strokes: [
          ...page.strokes,
          for (final s in strokes)
            InkStroke(points: [for (final p in s) p + shift], color: color),
        ],
      ),
    );
    _toast('Yazı bugünün ajanda yaprağına eklendi');
  }

  void _toast(String message) {
    // Katman ToastHost'un içinde duruyor; toaster bağlamdan bulunur.
    final sonner = ShadSonner.maybeOf(context);
    if (sonner == null) return;
    showToast(sonner, title: Text(message));
  }

  void _commit(InkProposal proposal, String text) {
    final undo = proposal.commit(text);
    HapticFeedback.lightImpact();
    if (undo != null) offerUndo(context, 'Eklendi: $text', undo);
  }

  void _accept(_Pending p) {
    final text = p.text.trim();
    if (text.isEmpty) return;
    _remove(p);
    _commit(p.proposal, text);
  }

  void _remove(_Pending p) {
    setState(() => _pending.remove(p));
    _previews.markNeedsBuild();
  }

  // --- Çizim ------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final on = ref.watch(inkModeProvider);
    if (on && !_warmed) {
      // Türkçe model ilk açılışta bir kez iner (§4a); motor idempotent.
      _warmed = true;
      unawaited(ref.read(handwritingRecognizerProvider).warmUp());
    }
    ref.listen(inkModeProvider, (_, now) {
      if (!now) _clearAll();
    });
    final c = context.colors;

    // Ağaç modla değişmez: katmanın altındaki Navigator yeniden kurulsaydı
    // açık sayfalar kapanırdı. Kapalıyken tanıyıcı yok, gerisi duruyor.
    return Stack(
      textDirection: TextDirection.ltr,
      children: [
        Positioned.fill(
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: _down,
            child: RawGestureDetector(
              behavior: HitTestBehavior.translucent,
              gestures: on
                  ? {
                      InkStrokeRecognizer:
                          GestureRecognizerFactoryWithHandlers<
                            InkStrokeRecognizer
                          >(() => InkStrokeRecognizer(debugOwner: this), (r) {
                            r.layout = () => _layout;
                            r.chunkOpen = () => _chunk.isNotEmpty;
                            r.allowAt = _allowAt;
                            r.onStrokeStart = _start;
                            r.onStrokePoint = _point;
                            r.onStrokeEnd = _end;
                            r.onStrokeCancel = _cancel;
                          }),
                    }
                  : const {},
              child: KeyedSubtree(key: _below, child: widget.child),
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: Stack(
              children: [
                for (final f in _fading)
                  Positioned.fill(
                    key: ValueKey('fade${f.id}'),
                    // Mürekkep küçülerek önizlemenin çıkacağı köşeye
                    // (yazının sol altı) kayar ve söner (§5).
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: const Duration(milliseconds: 420),
                      curve: Curves.easeInCubic,
                      onEnd: () => setState(() => _fading.remove(f)),
                      builder: (_, v, _) {
                        final pivot = inkBounds(f.strokes).bottomLeft;
                        final scale = 1 - 0.65 * v;
                        return Opacity(
                          opacity: (1 - v).clamp(0, 1),
                          child: Transform(
                            transform: Matrix4.identity()
                              ..translateByDouble(pivot.dx, pivot.dy, 0, 1)
                              ..scaleByDouble(scale, scale, 1, 1)
                              ..translateByDouble(-pivot.dx, -pivot.dy, 0, 1),
                            child: CustomPaint(
                              painter: _InkPainter(f.strokes, c.accent),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                Positioned.fill(
                  child: CustomPaint(
                    painter: _InkPainter([..._chunk, ?_active], c.accent),
                  ),
                ),
              ],
            ),
          ),
        ),
        // Önizlemeler kendi Overlay'inde: içlerindeki metin kutusu seçim
        // tutamaçlarını oraya çizer. Boş yerde dokunuş almaz.
        Positioned.fill(
          child: Overlay(key: _overlay, initialEntries: [_previews]),
        ),
      ],
    );
  }

  void _clearAll() {
    _idle?.cancel();
    _chunk.clear();
    _active = null;
    _chunkTarget = null;
    if (_pending.isEmpty && _fading.isEmpty) return;
    setState(() {
      _pending.clear();
      _fading.clear();
    });
    _previews.markNeedsBuild();
  }

  Widget _buildPreviews(BuildContext context) {
    if (_pending.isEmpty) return const SizedBox.shrink();
    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);
    const width = 300.0;
    return Stack(
      children: [
        for (final p in _pending)
          Positioned(
            key: ValueKey('ink${p.id}'),
            left: p.anchor.left
                .clamp(
                  S.sm,
                  (size.width - width - S.sm).clamp(S.sm, size.width),
                )
                .toDouble(),
            top: (p.anchor.bottom + S.xs)
                .clamp(
                  padding.top + S.sm,
                  (size.height - padding.bottom - 120).clamp(0, size.height),
                )
                .toDouble(),
            width: (size.width - 2 * S.sm).clamp(0, width).toDouble(),
            child: InkPreviewCard(
              where: p.proposal.where,
              text: p.text,
              onChanged: (t) => p.text = t,
              onAccept: () => _accept(p),
              onReject: () => _remove(p),
            ),
          ),
      ],
    );
  }
}

/// Hayalet önizleme: okunan metin, nereye gideceği, ✓ ve ✕ (§5).
class InkPreviewCard extends StatefulWidget {
  const InkPreviewCard({
    super.key,
    required this.where,
    required this.text,
    required this.onChanged,
    required this.onAccept,
    required this.onReject,
  });

  final String where;
  final String text;
  final ValueChanged<String> onChanged;
  final VoidCallback onAccept;
  final VoidCallback onReject;

  @override
  State<InkPreviewCard> createState() => _InkPreviewCardState();
}

class _InkPreviewCardState extends State<InkPreviewCard> {
  late final _controller = TextEditingController(text: widget.text);
  late bool _editing = widget.text.isEmpty;

  /// Önizlemenin üstünü karalamak iptal eder (§5). Kartın kendi düğmeleri
  /// dokunuşu alır; karalama ise kıpırdadığı için dokunuş sayılmaz.
  final List<Offset> _scrawl = [];

  void _scrawlEnd() {
    final box = context.findRenderObject() as RenderBox?;
    final points = List.of(_scrawl);
    _scrawl.clear();
    if (box == null || points.length < 3) return;
    final gesture = classifyInkGesture([points], Offset.zero & box.size);
    if (gesture == InkGesture.scribble) widget.onReject();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final empty = _controller.text.trim().isEmpty;
    return Listener(
      onPointerDown: (e) => _scrawl
        ..clear()
        ..add(e.localPosition),
      onPointerMove: (e) => _scrawl.add(e.localPosition),
      onPointerUp: (_) => _scrawlEnd(),
      onPointerCancel: (_) => _scrawl.clear(),
      child: Material(
        color: c.surface.withValues(alpha: 0.97),
        elevation: 6,
        shadowColor: Colors.black38,
        shape: RoundedRectangleBorder(
          borderRadius: R.radiusMd,
          side: BorderSide(color: c.accent.withValues(alpha: 0.6)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(S.md, S.xs, S.xs, S.xs),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.where,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.inkDim, fontSize: T.caption),
                    ),
                    if (_editing)
                      TextField(
                        controller: _controller,
                        autofocus: true,
                        style: TextStyle(color: c.ink, fontSize: T.strong),
                        decoration: const InputDecoration(
                          isDense: true,
                          border: InputBorder.none,
                          hintText: 'Okunamadı, yaz',
                        ),
                        onChanged: (t) {
                          widget.onChanged(t);
                          setState(() {});
                        },
                        onSubmitted: (_) => widget.onAccept(),
                      )
                    else
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(() => _editing = true),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: S.xs),
                          child: Text(
                            _controller.text,
                            style: TextStyle(
                              color: c.ink,
                              fontSize: T.strong,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox.square(
                dimension: 44,
                child: IconButton(
                  tooltip: 'Kaydet',
                  onPressed: empty ? null : widget.onAccept,
                  icon: Icon(Ic.check, color: empty ? c.inkFaint : c.accent),
                ),
              ),
              SizedBox.square(
                dimension: 44,
                child: IconButton(
                  tooltip: 'Vazgeç',
                  onPressed: widget.onReject,
                  icon: Icon(Ic.x, color: c.inkDim),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InkPainter extends CustomPainter {
  _InkPainter(this.strokes, this.color);

  final List<List<Offset>> strokes;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final s in strokes) {
      if (s.isEmpty) continue;
      if (s.length == 1) {
        canvas.drawCircle(s.first, 1.5, Paint()..color = color);
        continue;
      }
      final path = Path()..moveTo(s.first.dx, s.first.dy);
      for (final p in s.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  // Listeler yerinde büyüyor; her karede yeniden çizmek yeterince ucuz.
  @override
  bool shouldRepaint(_InkPainter old) => true;
}
