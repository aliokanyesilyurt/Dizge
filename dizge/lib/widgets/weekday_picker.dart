/// Haftanın yedi günü için çoklu seçim düğmeleri.
library;

import 'package:flutter/material.dart';

import '../models/task.dart' show Repeat;
import '../theme.dart';

/// Pzt … Paz. [selected] 1 = Pazartesi … 7 = Pazar. Haftalık rutin
/// düzenleyicisi ve alışkanlık kartı (H4) aynı düğmeleri kullanıyor.
class WeekdayPicker extends StatelessWidget {
  const WeekdayPicker({
    super.key,
    required this.selected,
    required this.onChanged,
    this.height = 40,
  });

  final Set<int> selected;
  final ValueChanged<Set<int>> onChanged;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return Row(
      spacing: 6,
      children: List.generate(7, (i) {
        final day = i + 1;
        final sel = selected.contains(day);
        return Expanded(
          child: Semantics(
            button: true,
            selected: sel,
            child: GestureDetector(
              onTap: () {
                final next = {...selected};
                sel ? next.remove(day) : next.add(day);
                onChanged(next);
              },
              child: AnimatedContainer(
                duration: Motion.fast,
                height: height,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: sel ? c.accentSoft : c.surface,
                  borderRadius: R.radiusSm,
                  border: Border.all(color: sel ? c.accent : c.line),
                ),
                child: Text(
                  Repeat.weekdayShort[i],
                  style: TextStyle(
                    fontSize: T.caption,
                    fontWeight: FontWeight.w600,
                    color: sel ? c.navActiveInk : c.inkDim,
                  ),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }
}
