import 'package:dizge/models/task.dart';
import 'package:dizge/widgets/week_grid/event_block.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// Süre küçültülürken blok 34 px'in hemen üstünde iki satırlık başlık +
/// saat satırıyla taşıyordu (16 Ekim hata kaydı).
void main() {
  for (final height in [34.0, 36.0, 40.0, 44.0]) {
    testWidgets('dar ve kısa blok taşmıyor ($height px)', (tester) async {
      final task = Task(
        title: 'Çok uzun bir iş başlığı ki iki satıra sarsın',
        color: const Color(0xFF38BDF8),
        date: DateTime(2026, 10, 12),
        startHour: 9,
        durationHours: 0.75,
      );
      await pumpApp(
        tester,
        Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 70,
              height: height,
              child: EventBlock(
                task: task,
                day: DateTime(2026, 10, 12),
                done: false,
                skipped: false,
                compact: height < 34,
                onEdit: () {},
                onToggleDone: () {},
                onDuplicate: () {},
                onDelete: () {},
                onLongPressStart: (_) {},
                onLongPressMoveUpdate: (_) {},
                onLongPressEnd: (_) {},
                onResizeStart: () {},
                onResizeUpdate: (_) {},
                onResizeEnd: () {},
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    });
  }
}
