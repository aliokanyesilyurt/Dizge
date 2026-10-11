import 'package:flutter/material.dart';

import '../theme.dart';

/// Yükleme hâli: gelecek içeriğin **şeklinde** soluk bloklar (Taste T6).
///
/// Dönen daire "bir şey oluyor" der ama neyin geleceğini söylemez; iskelet
/// sayfanın düzenini önceden gösterir, içerik gelince yerine oturur ve ekran
/// zıplamaz. Bloklar yavaşça nefes alır (opaklık), hareket azaltılmışsa
/// durur.
class SkeletonPulse extends StatefulWidget {
  const SkeletonPulse({super.key, required this.child});

  final Widget child;

  @override
  State<SkeletonPulse> createState() => _SkeletonPulseState();
}

class _SkeletonPulseState extends State<SkeletonPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween(
        begin: 0.45,
        end: 0.9,
      ).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut)),
      child: widget.child,
    );
  }
}

/// Tek bir iskelet bloğu.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({super.key, this.width, this.height = T.body, this.radius});

  final double? width;
  final double height;
  final BorderRadius? radius;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: c.isDark ? c.surfaceAlt : c.hover,
        borderRadius: radius ?? R.radiusXs,
      ),
    );
  }
}

/// Liste satırları için iskelet: avatar/ikon + iki satır yazı.
class SkeletonList extends StatelessWidget {
  const SkeletonList({super.key, this.rows = 3});

  final int rows;

  @override
  Widget build(BuildContext context) {
    return SkeletonPulse(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < rows; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: S.sm),
              child: Row(
                children: [
                  SkeletonBox(width: I.xl, height: I.xl, radius: R.radiusPill),
                  const SizedBox(width: S.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Genişlikler satırdan satıra değişiyor: hepsi aynı
                        // olsaydı iskelet bir tablo gibi dururdu.
                        FractionallySizedBox(
                          widthFactor: const [0.55, 0.4, 0.62][i % 3],
                          child: const SkeletonBox(),
                        ),
                        const SizedBox(height: S.xs),
                        FractionallySizedBox(
                          widthFactor: const [0.3, 0.45, 0.25][i % 3],
                          child: const SkeletonBox(height: T.micro),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Haftalık ızgara için iskelet: yedi sütun, her birinde birkaç blok.
class SkeletonWeek extends StatelessWidget {
  const SkeletonWeek({super.key});

  // Blokların sütundaki yeri ve boyu (0..1). Rastgele değil, sabit: her
  // açılışta aynı iskelet görünsün, titreşmesin.
  static const _blocks = [
    [(0.08, 0.14), (0.38, 0.10)],
    [(0.14, 0.20), (0.52, 0.12)],
    [(0.05, 0.10), (0.30, 0.18), (0.66, 0.08)],
    [(0.20, 0.12)],
    [(0.10, 0.16), (0.44, 0.14)],
    [(0.34, 0.10)],
    [(0.18, 0.12)],
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SkeletonPulse(
      child: LayoutBuilder(
        builder: (context, box) => Row(
          children: [
            for (final column in _blocks)
              Expanded(
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: S.hair),
                  decoration: BoxDecoration(
                    border: Border(right: BorderSide(color: c.lineSoft)),
                  ),
                  child: Stack(
                    children: [
                      for (final (top, height) in column)
                        Positioned(
                          top: box.maxHeight * top,
                          left: S.xs,
                          right: S.xs,
                          height: box.maxHeight * height,
                          child: const SkeletonBox(),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
