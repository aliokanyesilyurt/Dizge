/// Izgaranın üstündeki gün başlıkları: gün adı, tarih ve günün özeti.
library;

import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../core/screen_shape.dart';
import '../../core/special_days.dart';
import '../../models/task.dart';
import '../../theme.dart';
import '../../widgets/ink_layer.dart';
import 'day_drop_target.dart';

class DayHeaderRow extends StatelessWidget {
  const DayHeaderRow({
    super.key,
    required this.monday,
    required this.today,
    required this.labels,
    required this.tasksByDay,
    required this.onTapDay,
    this.onDropTask,
    this.inkFor,
    this.dueByDay,
    this.marksByDay,
  });

  final DateTime monday;
  final DateTime today;
  final List<String> labels;

  /// Gün başına iş sayısı rozetini beslemek için. Izgaranın kendisi zaten bu
  /// listeyi alıyor; başlık ikinci bir sorgu açmıyor.
  final List<List<Task>> tasksByDay;

  final ValueChanged<DateTime> onTapDay;

  /// Başlığa bir iş bırakıldı: iş o güne **saatsiz** iner (plan H5).
  /// null ise başlık bırakma hedefi değil.
  final void Function(Task task, DateTime day)? onDropTask;

  /// Kalem modunda başlığa yazılan: o güne saatsiz iş (kalem planı §6).
  final InkTextHandler Function(DateTime day)? inkFor;

  /// Gün başına son günü o gün olan açık işler (S4). İşin kendisi başka
  /// günde ya da havuzda olabilir — başlık "bugün şunun son günü" diyor.
  final List<List<Task>>? dueByDay;

  /// Gün başına bayram ve özel gün işaretleri (G2/G3).
  final List<List<DayMark>>? marksByDay;

  /// Bu genişliğin altında sayaç rozeti düşer. 390px'te bir gün sütunu ~47px;
  /// rozet oraya sığmıyor ve sığdırmaya çalışmak gün sayısını kırpardı.
  static const double _badgeMinWidth = 700;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final showBadges = MediaQuery.sizeOf(context).width >= _badgeMinWidth;
    final compact = isShortScreen(context);

    return Padding(
      padding: const EdgeInsets.only(top: S.xs, bottom: S.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // Saat sütununun hizasında duran zaman dilimi rozeti.
          SizedBox(
            width: kTimeGutterWidth,
            child: Padding(
              padding: const EdgeInsets.only(right: S.sm, bottom: S.xs),
              child: Text(
                _utcOffsetLabel(),
                textAlign: TextAlign.right,
                style: TextStyle(
                  color: c.inkFaint,
                  fontSize: T.dense,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.2,
                ),
              ),
            ),
          ),
          for (var i = 0; i < tasksByDay.length; i++)
            Expanded(child: _cell(i, showBadges, compact)),
        ],
      ),
    );
  }

  Widget _cell(int i, bool showBadges, bool compact) {
    final day = monday.add(Duration(days: i));
    final cell = _DayHeaderCell(
      day: day,
      label: labels[i],
      isToday: day == today,
      isWeekend: day.weekday >= 6,
      taskCount: showBadges ? tasksByDay[i].length : 0,
      due: dueByDay?[i] ?? const [],
      marks: marksByDay?[i] ?? const [],
      compact: compact,
      onTap: () => onTapDay(day),
    );
    final ink = inkFor;
    final written = ink == null
        ? cell
        : InkTarget(onText: ink(day), child: cell);
    final drop = onDropTask;
    if (drop == null) return written;
    return DayDropTarget(day: day, onDrop: drop, child: written);
  }

  /// "GMT+3" — Google Takvim'in sol üst köşesindeki küçük bilgi.
  static String _utcOffsetLabel() {
    final offset = DateTime.now().timeZoneOffset;
    final sign = offset.isNegative ? '-' : '+';
    final hours = offset.inHours.abs();
    final minutes = offset.inMinutes.abs() % 60;
    return minutes == 0
        ? 'GMT$sign$hours'
        : 'GMT$sign$hours:${minutes.toString().padLeft(2, '0')}';
  }
}

class _DayHeaderCell extends StatelessWidget {
  const _DayHeaderCell({
    required this.day,
    required this.label,
    required this.isToday,
    required this.isWeekend,
    required this.taskCount,
    this.due = const [],
    this.marks = const [],
    this.compact = false,
    required this.onTap,
  });

  final DateTime day;
  final String label;
  final bool isToday;
  final bool isWeekend;

  /// 0 ise rozet çizilmez — hem boş gün sessiz kalır hem dar ekranda
  /// [DayHeaderRow] sayacı bu değeri sıfırlayarak rozeti düşürür.
  final int taskCount;

  /// Son günü bu gün olan açık işler — ⚑ işareti, adlar ipucunda.
  final List<Task> due;

  /// Bayram ve özel gün işaretleri — simge, adlar ipucunda.
  final List<DayMark> marks;

  /// Alçak ekran: gün adı sayının üstünde değil yanında, sayı küçük. Başlık
  /// ~75 dp'den ~36 dp'ye iniyor (mobil düzen planı K3).
  final bool compact;

  final VoidCallback onTap;

  /// Bugünün sayı dairesi. 34px, 20px yazıyı 1.3 ölçeğe kadar taşır.
  static const double _circle = 34;

  /// Alçak ekranın dairesi: 16px yazı için.
  static const double _circleCompact = 26;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tint = dayTintOf(marks);

    return Semantics(
      button: true,
      // Ekran okuyucu "3" değil, ne olduğunu duysun.
      label: _semanticLabel(),
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: R.radiusSm,
        hoverColor: c.hover,
        child: DecoratedBox(
          // Hafta sonu ayrımı yalnız zeminde ve çok hafif. Yazıyı soluklaştırıp
          // renkle bağırmak, cumartesiyi okunmaz yapıp hiçbir şey kazandırmaz.
          decoration: BoxDecoration(
            // Bayram ya da doğum günü: sütunun ızgaradaki tonuyla aynı.
            color: tint != null
                ? tint.withValues(alpha: kDayTintAlpha * 2)
                : isWeekend
                ? c.gridWeekend
                : Colors.transparent,
            borderRadius: R.radiusSm,
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: compact ? S.hair : S.xs),
            child: Flex(
              direction: compact ? Axis.horizontal : Axis.vertical,
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.clip,
                  style: TextStyle(
                    // `inkFaint` 11px'te zemine karşı 3.2:1 kalıyordu. Gün adı
                    // hangi sütunun hangi güne ait olduğunu söyleyen tek yazı;
                    // sessiz kalmalı ama okunmalı — `inkDim` ikisini de verir.
                    color: isToday ? c.accent : c.inkDim,
                    fontSize: T.micro,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.5,
                  ),
                ),
                compact
                    ? const SizedBox(width: S.xs)
                    : const SizedBox(height: S.xs),
                // Rozet sayının *yanında* duruyor, üstünde değil: üstte olsaydı
                // ya satır yüksekliğini büyütürdü ya gün adını iterdi.
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedContainer(
                      duration: Motion.fast,
                      curve: Motion.curve,
                      width: compact ? _circleCompact : _circle,
                      height: compact ? _circleCompact : _circle,
                      alignment: Alignment.center,
                      // Daire değil, köşesi yumuşatılmış kare: bugünü
                      // işaretleyen şey de uygulamanın köşe dilini konuşsun
                      // (Taste T9).
                      decoration: BoxDecoration(
                        color: isToday ? c.accent : Colors.transparent,
                        borderRadius: R.radiusSm,
                      ),
                      child: Text(
                        '${day.day}',
                        maxLines: 1,
                        style: TextStyle(
                          color: isToday ? c.onAccent : c.ink,
                          fontSize: compact ? T.title : T.headline,
                          fontWeight: isToday
                              ? FontWeight.w600
                              : FontWeight.w500,
                          letterSpacing: -0.4,
                        ),
                      ),
                    ),
                    if (taskCount > 0) ...[
                      const SizedBox(width: S.xs),
                      ShadBadge.secondary(
                        padding: const EdgeInsets.symmetric(
                          horizontal: S.xs,
                          vertical: S.hair,
                        ),
                        child: Text(
                          '$taskCount',
                          style: const TextStyle(
                            fontSize: T.dense,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                    if (due.isNotEmpty) ...[
                      const SizedBox(width: S.xs),
                      _DueFlag(due: due, day: day),
                    ],
                    if (marks.isNotEmpty) ...[
                      const SizedBox(width: S.xs),
                      Tooltip(
                        message: marks.map((m) => m.title).join('\n'),
                        child: Icon(
                          marks.first.icon,
                          size: I.xs,
                          color: marks.first.color,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _semanticLabel() {
    final buffer = StringBuffer('$label ${day.day}');
    if (isToday) buffer.write(', bugün');
    if (taskCount > 0) buffer.write(', $taskCount iş');
    if (due.isNotEmpty) buffer.write(', ${due.length} işin son günü');
    for (final m in marks) {
      buffer.write(', ${m.title}');
    }
    return buffer.toString();
  }
}

/// Başlıktaki ⚑: kaç işin son günü olduğu, adları ipucunda. Geçmiş bir
/// günde kalan açık iş tehlike renginde — son günü geçti demek.
class _DueFlag extends StatelessWidget {
  const _DueFlag({required this.due, required this.day});

  final List<Task> due;
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final overdue = Task.dayKey(day).isBefore(Task.dayKey(DateTime.now()));
    final tint = overdue ? c.danger : c.accent;

    return Tooltip(
      message: [
        for (final t in due) '⚑ ${t.title.isEmpty ? 'Başlıksız' : t.title}',
      ].join('\n'),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Ic.flagFill, size: I.xs, color: tint),
          if (due.length > 1)
            Text(
              '${due.length}',
              style: TextStyle(
                color: tint,
                fontSize: T.dense,
                fontWeight: FontWeight.w700,
              ),
            ),
        ],
      ),
    );
  }
}
