import 'dart:math';
import 'package:flutter/material.dart';
import '../core/special_days.dart';
import '../models/task.dart';
import '../theme.dart';
import 'ink_layer.dart';

/// Günü 24 saatlik bir disk olarak gösteren "saat pastası".
class DayPieChart extends StatelessWidget {
  final List<Task> tasks;

  /// Grafiğin çizildiği gün (tamamlanma durumu buna göre okunur).
  final DateTime date;

  /// Seçili/vurgulanan görev (saat o görevin rengiyle öne çıkar).
  final Task? selected;

  /// Çoklu seçimdeki işlerin kimlikleri: hepsi [selected] gibi öne çıkar.
  final Set<String> selectedIds;

  /// Bir işin dilimine Ctrl + tık (çoklu seçim planı §3): listeyi kaydırmadan
  /// işi seçime ekler/çıkarır. Ctrl'siz tık eskisi gibi [onHourTap].
  final void Function(Task task)? onSelectTask;

  /// Ctrl basılı mı; testler kendi cevabını verebilsin diye dışarıdan.
  final bool Function() modifierHeld;

  /// Saatin bir dilimine dokununca o saat (0-23) ile çağrılır.
  final void Function(double hour)? onHourTap;
  final void Function(Task task, double hour)? onDropTask;

  /// Kalem modunda diske yazılan: ilk vuruşun düştüğü saat dilimi
  /// (kalem planı §6). Dilim dışına yazılan yazı bir üst hedefe kalır.
  final InkProposal? Function(double hour, String text)? onInkAt;

  const DayPieChart({
    super.key,
    required this.tasks,
    required this.date,
    this.selected,
    this.selectedIds = const {},
    this.onSelectTask,
    this.modifierHeld = _noModifier,
    this.onHourTap,
    this.onDropTask,
    this.onInkAt,
    this.tint,
  });

  static bool _noModifier() => false;

  /// [hour]'da dilimi olan iş; üst üste binenlerde en kısası (küçük dilim
  /// büyüğünün içinde kaybolmasın). Yoksa null.
  static Task? taskAtHour(List<Task> tasks, double hour) {
    Task? best;
    var bestLength = double.infinity;
    for (final task in tasks) {
      if (!task.scheduled) continue;
      for (final (from, segmentEnd) in task.segments) {
        // Süresiz iş (Z2) diskte ince bir çizgi; 15 dakikalık pay tutulsun.
        final to = segmentEnd > from ? segmentEnd : from + 0.25;
        final inside = to > 24
            ? (hour >= from || hour < to - 24)
            : (hour >= from && hour < to);
        if (inside && (to - from) < bestLength) {
          best = task;
          bestLength = to - from;
        }
      }
    }
    return best;
  }

  /// Kadrandaki nokta → saat (0–24); kadran dışındaysa null.
  static double? hourAt(Offset local, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final dx = local.dx - center.dx;
    final dy = local.dy - center.dy;
    final radius = min(size.width, size.height) / 2;
    if (sqrt(dx * dx + dy * dy) > radius) return null;
    double angle = atan2(dy, dx) + pi / 2; // 0 = üst
    if (angle < 0) angle += 2 * pi;
    return (angle / (2 * pi)) * 24;
  }

  /// Bayram ya da doğum günü tonu: yalnız kadran boyanır, sayfa değil.
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final palette = context.colors;

    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        final chart = GestureDetector(
          onTapUp: (details) {
            final hour = hourAt(details.localPosition, size);
            if (hour == null) return;
            final select = onSelectTask;
            if (select != null && modifierHeld()) {
              final task = taskAtHour(tasks, hour);
              if (task != null) select(task);
              return;
            }
            onHourTap?.call(hour);
          },
          child: CustomPaint(
            painter: ClockPiePainter(
              tasks: tasks,
              date: date,
              selected: selected,
              selectedIds: selectedIds,
              palette: palette,
              tint: tint,
            ),
            size: size,
          ),
        );

        final ink = onInkAt;
        final written = ink == null
            ? chart
            : InkTarget(
                onText: (drop) {
                  final hour = hourAt(drop.localStart, size);
                  return hour == null ? null : ink(hour, drop.text);
                },
                child: chart,
              );

        if (onDropTask == null) return written;

        return DragTarget<Task>(
          onWillAcceptWithDetails: (details) => true,
          onAcceptWithDetails: (details) {
            final box = context.findRenderObject() as RenderBox?;
            if (box == null) return;

            // `details.offset` is the global top-left of the drag feedback.
            // We approximate the cursor by adding half the feedback size if we knew it,
            // but just using the local offset works well enough for a large pie chart.
            final local = box.globalToLocal(details.offset);
            // Center feedback adjustment (approximate 50x20 offset)
            final adjustedLocal = local + const Offset(50, 20);

            final center = Offset(size.width / 2, size.height / 2);
            final dx = adjustedLocal.dx - center.dx;
            final dy = adjustedLocal.dy - center.dy;

            double angle = atan2(dy, dx) + pi / 2;
            if (angle < 0) angle += 2 * pi;
            final hour = (angle / (2 * pi)) * 24;

            onDropTask!(details.data, hour);
          },
          builder: (context, candidateData, rejectedData) => written,
        );
      },
    );
  }
}

class ClockPiePainter extends CustomPainter {
  final List<Task> tasks;
  final DateTime date;
  final Task? selected;
  final Set<String> selectedIds;
  final AppPalette palette;
  final Color? tint;

  ClockPiePainter({
    required this.tasks,
    required this.date,
    required this.palette,
    this.selected,
    this.selectedIds = const {},
    this.tint,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = min(size.width / 2, size.height / 2) - 22;
    if (radius <= 0) return;

    final scheduled = tasks.where((t) => t.scheduled).toList();
    final hasSelection = selected != null || selectedIds.isNotEmpty;
    final rect = Rect.fromCircle(center: center, radius: radius);

    // Zemin: yumuşak gölge + zeminden ayrışan disk. Saat öne çıksın.
    canvas.drawShadow(
      Path()..addOval(rect),
      Colors.black,
      palette.isDark ? 10 : 6,
      false,
    );
    final face = tint == null
        ? palette.clockFace
        : Color.alphaBlend(
            tint!.withValues(alpha: kDayTintAlpha * 1.6),
            palette.clockFace,
          );
    canvas.drawCircle(center, radius, Paint()..color = face);

    for (final task in scheduled) {
      final isSel =
          identical(task, selected) || selectedIds.contains(task.id);
      final fade = hasSelection && !isSel;
      final done = task.isDoneOn(date);
      final alpha = fade ? 0.16 : (done ? 0.28 : 0.88);

      // Bölünmüş işte her parça kendi dilimi; ara boş kalır (İşi böl).
      for (final (from, to) in task.segments) {
        final startAngle = (from / 24) * 2 * pi - (pi / 2);
        final duration = to - from;
        final sweepAngle = (duration / 24) * 2 * pi;

        canvas.drawArc(
          rect,
          startAngle,
          sweepAngle,
          true,
          Paint()..color = task.color.withValues(alpha: alpha),
        );

        // Dilim kenarı — seçili olan vurgu rengiyle öne çıkar.
        canvas.drawArc(
          rect,
          startAngle,
          sweepAngle,
          true,
          Paint()
            ..color = isSel ? palette.accent : face.withValues(alpha: 0.75)
            ..style = PaintingStyle.stroke
            ..strokeWidth = isSel ? 2.5 : 1,
        );

        // Rutinleri dilim üstünde ince tarama ile ayırt et.
        if (task.isRoutine && !fade) {
          canvas.save();
          canvas.clipPath(
            Path()
              ..moveTo(center.dx, center.dy)
              ..arcTo(rect, startAngle, sweepAngle, false)
              ..close(),
          );
          final hatch = Paint()
            ..color = (palette.isDark ? Colors.white : Colors.black).withValues(
              alpha: 0.14,
            )
            ..strokeWidth = 1;
          for (double x = -radius * 2; x < radius * 2; x += 7) {
            canvas.drawLine(
              Offset(center.dx + x, center.dy - radius),
              Offset(center.dx + x + radius * 2, center.dy + radius),
              hatch,
            );
          }
          canvas.restore();
        }

        // Etiket (yeterince büyük dilimlerde).
        if (duration >= 1) {
          final sliceFill = Color.alphaBlend(
            task.color.withValues(alpha: alpha),
            face,
          );
          final labelColor = fade
              ? palette.inkFaint.withValues(alpha: 0.5)
              : inkOn(sliceFill);

          // Etiket dilimin ekseni boyunca yazılır: yatay yazı dar dilimden
          // taşıp komşu dilimlerin üstüne biniyordu.
          final mid = startAngle + sweepAngle / 2;
          final inner = radius * 0.24;
          final outer = radius * 0.94;
          final tp = TextPainter(
            text: TextSpan(
              text: done ? '✓ ${task.title}' : task.title,
              style: TextStyle(
                color: labelColor,
                fontSize: T.dense,
                fontWeight: FontWeight.w700,
                decoration: done ? TextDecoration.lineThrough : null,
              ),
            ),
            maxLines: 1,
            ellipsis: '…',
            textDirection: TextDirection.ltr,
          )..layout(maxWidth: outer - inner);
          // Dilimin yazının ortasındaki genişliği satır yüksekliğini
          // taşımıyorsa etiket hiç çizilmez; yarım yazı, yazısızlıktan kötü.
          final lr = inner + tp.width / 2;
          final chord = 2 * lr * sin(min(sweepAngle, pi) / 2);
          if (chord >= tp.height * 1.05) {
            // Sol yarıda yazı baş aşağı dönmesin diye 180° çevrilir.
            final leftHalf = cos(mid) < 0;
            canvas.save();
            canvas.translate(
              center.dx + cos(mid) * lr,
              center.dy + sin(mid) * lr,
            );
            canvas.rotate(leftHalf ? mid + pi : mid);
            tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
            canvas.restore();
          }
        }
      }
    }

    // 24 saatlik ince ayraçlar.
    final spokeBase = palette.isDark ? Colors.white : Colors.black;
    for (int i = 0; i < 24; i++) {
      final angle = (i / 24) * 2 * pi - (pi / 2);
      canvas.drawLine(
        center,
        Offset(
          center.dx + cos(angle) * radius,
          center.dy + sin(angle) * radius,
        ),
        Paint()
          ..color = spokeBase.withValues(alpha: i % 6 == 0 ? 0.10 : 0.04)
          ..strokeWidth = 0.8,
      );
    }

    // Dış halka.
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = palette.line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );

    // Şimdiki zaman ibresi (sadece bugün).
    final now = DateTime.now();
    if (Task.dayKey(now) == Task.dayKey(date)) {
      final h = now.hour + now.minute / 60.0;
      final angle = (h / 24) * 2 * pi - (pi / 2);
      canvas.drawLine(
        center,
        Offset(
          center.dx + cos(angle) * radius,
          center.dy + sin(angle) * radius,
        ),
        Paint()
          ..color = palette.nowLine
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawCircle(center, 4, Paint()..color = palette.nowLine);
    } else {
      canvas.drawCircle(center, 3, Paint()..color = palette.inkFaint);
    }

    // Saat çentikleri + rakamlar (her 2 saatte bir).
    final textPainter = TextPainter(textDirection: TextDirection.ltr);
    for (int i = 0; i < 24; i += 2) {
      final angle = (i / 24) * 2 * pi - (pi / 2);
      canvas.drawLine(
        Offset(
          center.dx + cos(angle) * (radius - 6),
          center.dy + sin(angle) * (radius - 6),
        ),
        Offset(
          center.dx + cos(angle) * radius,
          center.dy + sin(angle) * radius,
        ),
        Paint()
          ..color = palette.inkFaint
          ..strokeWidth = 1.2,
      );

      textPainter.text = TextSpan(
        text: i.toString(),
        style: TextStyle(
          color: palette.inkFaint,
          fontSize: T.dense,
          fontWeight: FontWeight.w600,
        ),
      );
      textPainter.layout();
      textPainter.paint(
        canvas,
        Offset(
          center.dx + cos(angle) * (radius + 13) - textPainter.width / 2,
          center.dy + sin(angle) * (radius + 13) - textPainter.height / 2,
        ),
      );
    }
  }

  @override
  bool shouldRepaint(covariant ClockPiePainter old) => true;
}
