/// Kalem planı K0: haftalık ızgaranın üstünde çıplak bir yazı katmanı.
///
/// Amacı ölçmek: bu cihazda kalem `stylus` olarak geliyor mu, kalem yazarken
/// parmak kaydırabiliyor mu, kalemsiz cihazda parmakla yazmak dokunma ve
/// kaydırmayla yan yana durabiliyor mu, Türkçe model iniyor mu. Yazı hiçbir
/// yere kaydedilmez; okunan metin yalnız panelde görünür.
///
/// Hesap → Sürüm'deki "Kalem denemesi" anahtarıyla açılır, uygulama kapanınca
/// kapanır. K1'de yerini gerçek `InkLayer` alır.
library;

import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/handwriting_recognizer.dart';
import '../core/ink_input.dart';
import '../core/ink_lines.dart';
import '../theme.dart';
import 'ink_stroke_recognizer.dart';

/// Denemenin açık olup olmadığı. Bilerek yalnız bellekte: bir ölçüm aracı,
/// ayar değil.
final inkProbeProvider = StateProvider<bool>((ref) => false);

/// Öbek bu kadar süre yeni vuruş gelmezse kapanır ve okunur (plan §5).
const Duration kInkIdle = Duration(milliseconds: 700);

class InkProbeLayer extends ConsumerStatefulWidget {
  const InkProbeLayer({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<InkProbeLayer> createState() => _InkProbeLayerState();
}

class _InkProbeLayerState extends ConsumerState<InkProbeLayer> {
  final _box = GlobalKey();

  /// Cihazda kalem görüldü mü. K0'da bellekte; K1'de cihaza yazılır.
  bool _stylusSeen = false;

  /// Panelden elle seçilen düzen; null ise kalemin görülüp görülmediğine
  /// bakılır. Kalemli tablette parmak düzenini de denemek için.
  InkLayout? _forced;

  PointerDeviceKind? _lastKind;
  final List<List<Offset>> _strokes = [];
  List<Offset>? _active;
  Timer? _idle;
  String _read = '';
  bool _reading = false;

  InkLayout get _layout => _forced ?? InkLayout.of(stylusSeen: _stylusSeen);

  @override
  void initState() {
    super.initState();
    final recognizer = ref.read(handwritingRecognizerProvider);
    unawaited(
      recognizer.warmUp().then((_) {
        if (mounted) setState(() {});
      }),
    );
  }

  @override
  void dispose() {
    _idle?.cancel();
    super.dispose();
  }

  Offset _local(Offset global) {
    final box = _box.currentContext?.findRenderObject() as RenderBox?;
    return box == null ? global : box.globalToLocal(global);
  }

  void _seen(PointerDownEvent e) {
    final pen =
        e.kind == PointerDeviceKind.stylus ||
        e.kind == PointerDeviceKind.invertedStylus;
    setState(() {
      _lastKind = e.kind;
      if (pen) _stylusSeen = true;
    });
  }

  void _start(List<Offset> points) {
    _idle?.cancel();
    setState(() => _active = points.map(_local).toList());
  }

  void _point(Offset p) {
    final active = _active;
    if (active == null) return;
    setState(() => active.add(_local(p)));
  }

  void _end() {
    final active = _active;
    if (active == null) return;
    setState(() {
      _strokes.add(active);
      _active = null;
    });
    _idle = Timer(kInkIdle, _recognize);
  }

  void _cancel() {
    setState(() => _active = null);
    if (_strokes.isNotEmpty) _idle = Timer(kInkIdle, _recognize);
  }

  Future<void> _recognize() async {
    final strokes = List.of(_strokes);
    if (strokes.isEmpty) return;
    final recognizer = ref.read(handwritingRecognizerProvider);
    setState(() => _reading = true);
    final lines = splitIntoLines(strokes);
    final texts = recognizer.isAvailable
        ? await recognizer.recognizeLines(lines)
        : const <String>[];
    if (!mounted) return;
    setState(() {
      _reading = false;
      _strokes.clear();
      _read = texts.where((t) => t.isNotEmpty).join(' / ');
      if (_read.isEmpty) {
        _read = recognizer.isAvailable ? '(okunamadı)' : '(tanıma yok)';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final recognizer = ref.watch(handwritingRecognizerProvider);

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _seen,
      child: RawGestureDetector(
        behavior: HitTestBehavior.translucent,
        gestures: {
          InkStrokeRecognizer:
              GestureRecognizerFactoryWithHandlers<InkStrokeRecognizer>(
                () => InkStrokeRecognizer(debugOwner: this),
                (r) {
                  r.layout = () => _layout;
                  r.onStrokeStart = _start;
                  r.onStrokePoint = _point;
                  r.onStrokeEnd = _end;
                  r.onStrokeCancel = _cancel;
                },
              ),
        },
        child: Stack(
          key: _box,
          children: [
            Positioned.fill(child: widget.child),
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _ProbePainter(
                    strokes: _strokes,
                    active: _active,
                    color: c.accent,
                  ),
                ),
              ),
            ),
            Positioned(
              left: S.sm,
              right: S.sm,
              bottom: S.sm,
              child: _Panel(
                layout: _layout,
                forced: _forced != null,
                lastKind: _lastKind,
                stylusSeen: _stylusSeen,
                model: recognizer.state,
                read: _reading ? 'okunuyor…' : _read,
                onSwitch: () => setState(
                  () => _forced = _layout == InkLayout.pen
                      ? InkLayout.finger
                      : InkLayout.pen,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.layout,
    required this.forced,
    required this.lastKind,
    required this.stylusSeen,
    required this.model,
    required this.read,
    required this.onSwitch,
  });

  final InkLayout layout;
  final bool forced;
  final PointerDeviceKind? lastKind;
  final bool stylusSeen;
  final RecognizerState model;
  final String read;
  final VoidCallback onSwitch;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final small = TextStyle(color: c.inkDim, fontSize: T.caption);
    final modelLabel = switch (model) {
      RecognizerState.ready => 'hazır',
      RecognizerState.preparing => 'iniyor…',
      RecognizerState.unavailable => 'yok',
    };

    return Material(
      color: c.surface.withValues(alpha: 0.94),
      borderRadius: R.radiusMd,
      child: Padding(
        padding: const EdgeInsets.all(S.md),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Kalem denemesi · ${layout.label}${forced ? ' (elle)' : ''}',
                    style: TextStyle(
                      color: c.ink,
                      fontSize: T.body,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: S.hair),
                  Text(
                    'Son giriş: ${lastKind == null ? '—' : inkKindLabel(lastKind!)}'
                    ' · Kalem görüldü: ${stylusSeen ? 'evet' : 'hayır'}'
                    ' · Model: $modelLabel',
                    style: small,
                  ),
                  if (read.isNotEmpty) ...[
                    const SizedBox(height: S.hair),
                    Text(
                      'Okunan: $read',
                      style: TextStyle(color: c.accent, fontSize: T.body),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: S.sm),
            TextButton(onPressed: onSwitch, child: const Text('Düzen')),
          ],
        ),
      ),
    );
  }
}

class _ProbePainter extends CustomPainter {
  _ProbePainter({
    required this.strokes,
    required this.active,
    required this.color,
  });

  final List<List<Offset>> strokes;
  final List<Offset>? active;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final s in [...strokes, ?active]) {
      if (s.length == 1) {
        canvas.drawCircle(s.first, 1.5, paint..style = PaintingStyle.fill);
        paint.style = PaintingStyle.stroke;
        continue;
      }
      final path = Path()..moveTo(s.first.dx, s.first.dy);
      for (final p in s.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  // Liste yerinde büyüyor; her karede yeniden çizmek ölçüm için yeterli.
  @override
  bool shouldRepaint(_ProbePainter old) => true;
}
