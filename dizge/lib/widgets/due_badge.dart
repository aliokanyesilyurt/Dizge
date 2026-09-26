/// Son gün rozeti ve seçicisi — bütün ekranlar aynısını kullanır (S4).
library;

import 'package:flutter/material.dart';

import '../core/due_labels.dart';
import '../models/task.dart';
import '../theme.dart';
import 'editor/editor_controls.dart';

/// ⚑ + kısa metin. İş son gün taşımıyorsa, rutinse ya da bittiyse hiçbir
/// şey çizmez — çağrı yerleri koşul yazmak zorunda kalmasın.
///
/// Renk üç kademe: uzak son gün sönük, bugün/yarın vurgu, geçen tehlike.
/// Bilgi yalnız renge bağlı değil (WCAG 1.4.1): geçende metin "2 gün geçti".
class DueBadge extends StatelessWidget {
  const DueBadge({
    super.key,
    required this.task,
    this.today,
    this.color,
    this.compact = false,
  });

  final Task task;

  /// Test edilebilirlik için; boşsa şimdi.
  final DateTime? today;

  /// Uzak son günün rengi (bloğun kendi mürekkebi gibi). Boşsa sönük metin.
  final Color? color;

  /// Yalnız ⚑ işareti, metin yok — dar bloklar için. Metin ipucunda.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final now = today ?? DateTime.now();
    final state = task.dueState(now);
    if (state == DueState.none) return const SizedBox.shrink();

    final c = context.colors;
    final tint = switch (state) {
      DueState.overdue => c.danger,
      DueState.soon => c.accent,
      _ => color ?? c.inkFaint,
    };
    final label = dueBadgeLabel(task, now);

    final icon = Icon(Icons.flag_rounded, size: I.xs, color: tint);
    return Tooltip(
      message: '$kDueName: $label',
      child: Semantics(
        label: '$kDueName $label',
        child: compact
            ? icon
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  icon,
                  const SizedBox(width: S.hair),
                  Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      color: tint,
                      fontSize: T.dense,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Son gün seçenekleri: Yok · Yarın · 1 hafta · Takvimden. Düzenleyicinin
/// satırı ve hızlı eklemenin sayfası aynı çipleri gösteriyor.
class DueChoices extends StatelessWidget {
  const DueChoices({super.key, required this.value, required this.onChanged});

  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;

  @override
  Widget build(BuildContext context) {
    final today = Task.dayKey(DateTime.now());
    final tomorrow = today.add(const Duration(days: 1));
    final week = today.add(const Duration(days: 7));
    final v = value == null ? null : Task.dayKey(value!);

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        ChoiceChipTile(
          text: 'Yok',
          selected: v == null,
          onTap: () => onChanged(null),
        ),
        ChoiceChipTile(
          text: 'Yarın',
          selected: v == tomorrow,
          onTap: () => onChanged(tomorrow),
        ),
        ChoiceChipTile(
          text: '1 hafta',
          selected: v == week,
          onTap: () => onChanged(week),
        ),
        ChoiceChipTile(
          text: v != null && v != tomorrow && v != week
              ? dueShortLabel(v, today)
              : 'Takvimden seç…',
          selected: v != null && v != tomorrow && v != week,
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: v ?? tomorrow,
              firstDate: DateTime(today.year - 1),
              lastDate: DateTime(today.year + 5),
            );
            if (picked != null) onChanged(Task.dayKey(picked));
          },
        ),
      ],
    );
  }
}
