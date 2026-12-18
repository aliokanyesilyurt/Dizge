/// Saatsiz işler şeridi ve içindeki çipler.
library;

import 'package:flutter/material.dart';

import '../../core/due_labels.dart';
import '../../core/special_days.dart';
import '../../core/task_selection.dart';
import '../../models/task.dart';
import '../../theme.dart';
import '../../widgets/due_badge.dart';
import '../../widgets/ink_layer.dart';
import '../../widgets/selection/selection_scope.dart';
import '../../widgets/task_editor_sheet.dart';
import 'day_drop_target.dart';

/// Google Takvim'deki "tüm gün" şeridinin karşılığı. Saati olmayan işler
/// ızgarada bir yere konamaz; burada gün sütununun tepesinde durur.
///
/// Yükseklik içeriğe göre büyür ama üst sınırı vardır: kalabalık bir gün
/// ızgarayı yutmasın diye şerit kendi içinde kaydırılır.
///
/// Bayram ve özel günler de burada, işlerin üstünde, adlarıyla durur —
/// Google Takvim'in tüm gün etkinliği gibi. İşi olmayan bir bayram günü de
/// şeridi açar: gün "boş" görünmesin.
class UntimedRow extends StatelessWidget {
  const UntimedRow({
    super.key,
    required this.monday,
    required this.tasksByDay,
    this.marksByDay,
    required this.energyLimit,
    required this.onTapTask,
    required this.onToggle,
    this.onDropTask,
    this.habitProgressOf,
    this.inkFor,
  });

  final DateTime monday;
  final List<List<Task>> tasksByDay;

  /// Günlerin bayram ve özel gün işaretleri (`dayMarksOn`), [tasksByDay]
  /// ile aynı sırada. Null ya da boşsa yalnız işler.
  final List<List<DayMark>>? marksByDay;

  /// Izgarayla aynı kural: enerjinin üstündeki işler burada da soluklaşır.
  /// Saatsiz olmak işi kolaylaştırmıyor.
  final Energy? energyLimit;
  final void Function(Task, DateTime) onTapTask;
  final void Function(Task, DateTime) onToggle;

  /// Şeridin bir gün sütununa iş bırakıldı: o güne saatsiz iner (plan H5).
  final void Function(Task task, DateTime day)? onDropTask;

  /// Alışkanlığa bağlı işin köşesindeki ince "1/3" (bkz. [EventBlock]).
  final String? Function(Task task, DateTime day)? habitProgressOf;

  /// Kalem modunda şeride yazılan: o güne saatsiz iş (kalem planı §6).
  final InkTextHandler Function(DateTime day)? inkFor;

  static const double _chipHeight = 24.0;
  static const double _maxRows = 3;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    final untimed = [
      for (final day in tasksByDay) day.where((t) => !t.scheduled).toList(),
    ];
    List<DayMark> marksOf(int i) {
      final all = marksByDay;
      return all == null || i >= all.length ? const [] : all[i];
    }

    var maxCount = 0;
    for (var i = 0; i < untimed.length; i++) {
      final n = untimed[i].length + marksOf(i).length;
      if (n > maxCount) maxCount = n;
    }
    if (maxCount == 0) return const SizedBox.shrink();

    final rows = maxCount.clamp(1, _maxRows.toInt());
    final height = rows * (_chipHeight + 4) + 10;

    return Container(
      height: height,
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: c.lineSoft)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: kTimeGutterWidth,
            child: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.only(right: S.sm, top: S.sm),
                child: Text(
                  'Saatsiz',
                  style: TextStyle(
                    color: c.inkFaint,
                    fontSize: T.dense,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
            ),
          ),
          for (var i = 0; i < tasksByDay.length; i++)
            Expanded(child: _column(i, untimed[i], marksOf(i))),
        ],
      ),
    );
  }

  Widget _column(int i, List<Task> tasks, List<DayMark> marks) {
    final day = monday.add(Duration(days: i));
    final list = ListView(
      padding: const EdgeInsets.fromLTRB(S.xs, S.xs, S.xs, S.xs),
      children: [
        for (final mark in marks) DayMarkChip(mark: mark, day: day),
        for (final task in tasks)
          _UntimedChip(
            task: task,
            day: day,
            dimmed: task.exceedsEnergy(energyLimit),
            habitProgress: habitProgressOf?.call(task, day),
            onTap: onTapTask,
            onToggle: onToggle,
          ),
      ],
    );
    final ink = inkFor;
    final written = ink == null
        ? list
        : InkTarget(onText: ink(day), child: list);
    final drop = onDropTask;
    if (drop == null) return written;
    return DayDropTarget(day: day, onDrop: drop, child: written);
  }
}

class _UntimedChip extends StatelessWidget {
  const _UntimedChip({
    required this.task,
    required this.day,
    required this.dimmed,
    required this.onTap,
    required this.onToggle,
    this.habitProgress,
  });

  final Task task;
  final DateTime day;
  final bool dimmed;
  final String? habitProgress;
  final void Function(Task, DateTime) onTap;
  final void Function(Task, DateTime) onToggle;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final done = task.isDoneOn(day);
    // Atlanan rutin şeritte de üstü çizili ve solgun görünmeli: "Günü kurtar"
    // saatsiz rutinlere de dokunuyor, ızgarada değişip burada değişmemesi
    // düğmenin yarım çalıştığı izlenimi verirdi.
    final skipped = task.isSkippedOn(day);
    final style = c.tag(task.color);
    // Çoklu seçim (plan §3): Ctrl + tık düzenleyiciyi açmaz, seçer.
    final selection = SelectionScope.maybeOf(context);
    final selected = selection?.contains(task, day) ?? false;

    return GestureDetector(
      onTap: () {
        if (selection != null && selectionModifierHeld) {
          return selection.toggle(task, day);
        }
        onTap(task, day);
      },
      onLongPress: () => onToggle(task, day),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Draggable<Task>(
          data: task,
          feedback: Material(
            color: Colors.transparent,
            child: Opacity(
              opacity: 0.8,
              child: SizedBox(
                width: 120, // Arbitrary width for drag feedback
                child: AnimatedContainer(
                  duration: Motion.fast,
                  height: UntimedRow._chipHeight,
                  padding: const EdgeInsets.symmetric(horizontal: S.sm),
                  decoration: BoxDecoration(
                    color: style.fill.withValues(alpha: done ? 0.45 : 1),
                    borderRadius: R.radiusXs,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        done
                            ? Ic.checkCircleFill
                            : (skipped ? Ic.arrowUUpRight : Ic.circle),
                        size: I.xs,
                        color: style.text.withValues(alpha: 0.85),
                      ),
                      const SizedBox(width: S.xs),
                      Expanded(
                        child: Text(
                          task.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: style.text,
                            fontSize: T.micro,
                            fontWeight: FontWeight.w600,
                            decoration: (done || skipped)
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          childWhenDragging: Opacity(
            opacity: 0.3,
            child: _chip(c, done, skipped, style, dimmed, selected),
          ),
          child: _chip(c, done, skipped, style, dimmed, selected),
        ),
      ),
    );
  }

  Widget _chip(
    AppPalette c,
    bool done,
    bool skipped,
    TagStyle style,
    bool dimmed,
    bool selected,
  ) {
    return Opacity(
      opacity: (dimmed || skipped) ? 0.4 : 1,
      child: AnimatedContainer(
        duration: Motion.fast,
        height: UntimedRow._chipHeight,
        margin: const EdgeInsets.only(bottom: S.xs),
        padding: const EdgeInsets.symmetric(horizontal: S.sm),
        decoration: BoxDecoration(
          color: style.fill.withValues(alpha: done ? 0.45 : 1),
          borderRadius: R.radiusXs,
          border: selected ? Border.all(color: c.accent, width: 2) : null,
        ),
        child: Row(
          children: [
            Icon(
              done
                  ? Ic.checkCircleFill
                  : (skipped ? Ic.arrowUUpRight : Ic.circle),
              size: I.xs,
              color: style.text.withValues(alpha: 0.85),
            ),
            const SizedBox(width: S.xs),
            Expanded(
              child: Text(
                task.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: style.text,
                  fontSize: T.micro,
                  fontWeight: FontWeight.w600,
                  decoration: (done || skipped)
                      ? TextDecoration.lineThrough
                      : null,
                ),
              ),
            ),
            if (habitProgress case final p?) ...[
              const SizedBox(width: S.xs),
              Text(
                p,
                style: TextStyle(
                  color: style.text.withValues(alpha: 0.6),
                  fontSize: T.dense,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if (showsDue(task)) ...[
              const SizedBox(width: S.xs),
              DueBadge(task: task, compact: true, color: style.text),
            ],
          ],
        ),
      ),
    );
  }
}

/// Şeritteki bayram / özel gün satırı: simge + ad, işaretin renginde.
///
/// İş değil: sürüklenmez, işaretlenmez. Dar sütunda ad kısalır; dokununca
/// tam adı görünür (telefonda fare ipucu yok), kullanıcının kendi özel günüyse
/// düzenleyici açılır.
class DayMarkChip extends StatelessWidget {
  const DayMarkChip({super.key, required this.mark, required this.day});

  final DayMark mark;
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final chip = Container(
      height: UntimedRow._chipHeight,
      margin: const EdgeInsets.only(bottom: S.xs),
      padding: const EdgeInsets.symmetric(horizontal: S.xs),
      decoration: BoxDecoration(
        color: mark.color.withValues(alpha: 0.14),
        borderRadius: R.radiusXs,
        border: Border.all(color: mark.color.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Icon(mark.icon, size: I.xs, color: mark.color),
          const SizedBox(width: S.hair),
          Expanded(
            child: Text(
              mark.title,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: c.ink,
                fontSize: T.micro,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
    final task = mark.task;
    if (task == null) {
      return Tooltip(
        message: mark.title,
        triggerMode: TooltipTriggerMode.tap,
        child: chip,
      );
    }
    return Tooltip(
      message: mark.title,
      child: GestureDetector(
        onTap: () => showTaskEditor(context, date: day, existing: task),
        child: MouseRegion(cursor: SystemMouseCursors.click, child: chip),
      ),
    );
  }
}
