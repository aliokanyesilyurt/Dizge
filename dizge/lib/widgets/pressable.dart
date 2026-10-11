import 'package:flutter/widgets.dart';

import '../theme.dart';

/// Basılınca hafifçe içeri çöken sarmalayıcı (Taste T5).
///
/// Neden: düğmelere dokunmak hiçbir şey hissettirmiyordu. Dalga efekti
/// (`InkSparkle`) kalktı; yerine parmağın altındaki nesne [Motion.pressScale]
/// kadar küçülür ve bırakınca yerine döner. Fark edilir ama zıplatmaz.
///
/// Dokunmayı **yakalamaz**: [Listener] yalnız dinler, `onTap` ve sürükleme
/// altındaki widget'ta olduğu gibi çalışmaya devam eder. Hareket azaltılmışsa
/// ölçek değişmez.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.enabled = true,
    this.scale = Motion.pressScale,
  });

  final Widget child;

  /// Kapalıyken sarmalayıcı hiçbir şey yapmaz (pasif düğme çökmemeli).
  final bool enabled;

  /// Basılı hâldeki ölçek. Büyük yüzeylerde (blok, kart) 0.98 yeter.
  final double scale;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool down) {
    if (_down == down || !mounted) return;
    setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || Motion.reduced(context)) return widget.child;
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: Motion.fast,
        curve: Motion.curve,
        child: widget.child,
      ),
    );
  }
}
