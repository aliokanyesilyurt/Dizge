/// Günün başlığındaki özel gün ve bayram şeridi (G2/G3).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/holidays.dart';
import '../core/special_days.dart';
import '../data/app_store.dart';
import '../theme.dart';
import 'task_editor_sheet.dart';

/// [day] günündeki işaretler. Boş günde hiçbir yer kaplamaz.
class SpecialDayStrip extends ConsumerWidget {
  const SpecialDayStrip({super.key, required this.day, this.padding});

  final DateTime day;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final marks = dayMarksOn(
      day,
      tasks: ref.watch(appStoreProvider).tasks,
      holidays: ref.watch(holidaysEnabledProvider),
    );
    if (marks.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: padding ?? EdgeInsets.zero,
      child: Wrap(
        spacing: S.sm,
        runSpacing: S.xs,
        children: [for (final m in marks) DayMarkPill(mark: m, day: day)],
      ),
    );
  }
}

/// Tek bir işaret. Kullanıcının özel günüyse dokununca düzenleyici açılır.
class DayMarkPill extends StatelessWidget {
  const DayMarkPill({super.key, required this.mark, required this.day});

  final DayMark mark;
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final task = mark.task;
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: S.sm, vertical: S.hair),
      decoration: BoxDecoration(
        color: mark.color.withValues(alpha: 0.14),
        borderRadius: R.radiusPill,
        border: Border.all(color: mark.color.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(mark.icon, size: I.xs, color: mark.color),
          const SizedBox(width: S.xs),
          Flexible(
            child: Text(
              mark.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: c.ink,
                fontSize: T.caption,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
    if (task == null) return pill;
    return InkWell(
      borderRadius: R.radiusPill,
      onTap: () => showTaskEditor(context, date: day, existing: task),
      child: pill,
    );
  }
}
