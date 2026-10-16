/// Bölünmüş işin iki parçası arasındaki boşluk ("İşi böl" planı).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/gap_label_controller.dart';
import '../../models/task.dart';
import '../../theme.dart';

/// Parçaları birbirine bağlayan kesik çizgi; "Arayı yaz" açıksa ortada süre.
///
/// Boşluk bir blok değil: zemini boyamıyor, yalnız işin renginde ince bir
/// çizgi çiziyor. Araya başka bir iş konduğunda o iş bu çizginin **üstünde**
/// durur — ara zaten onun için açıldı.
class GapTile extends ConsumerWidget {
  const GapTile({
    super.key,
    required this.color,
    required this.length,
    required this.onTap,
  });

  final Color color;

  /// Aranın uzunluğu (saat).
  final double length;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final showLabel = ref.watch(gapLabelProvider);
    final c = context.colors;
    final label = 'Ara · ${Task.formatDuration(length)}';

    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(child: CustomPaint(painter: _DashPainter(color))),
              if (showLabel)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: S.xs,
                    vertical: S.hair,
                  ),
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: R.radiusPill,
                    border: Border.all(color: color.withValues(alpha: 0.5)),
                  ),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.fade,
                    softWrap: false,
                    style: TextStyle(
                      color: c.inkFaint,
                      fontSize: T.dense,
                      fontWeight: FontWeight.w600,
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

/// Bloğun şeridinin hizasında (sol kenar) kesik dikey çizgi: parçaların
/// aynı işin devamı olduğunu şerit sürüyormuş gibi söyler.
class _DashPainter extends CustomPainter {
  _DashPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.7)
      ..strokeWidth = 2;
    const dash = 4.0;
    const space = 3.0;
    const x = 1.5;
    var y = 0.0;
    while (y < size.height) {
      final end = (y + dash).clamp(0.0, size.height);
      canvas.drawLine(Offset(x, y), Offset(x, end), paint);
      y += dash + space;
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color;
}
