import 'package:dizge/models/task.dart';
import 'package:dizge/screens/week_view_screen.dart';
import 'package:dizge/widgets/color_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// Önizleme kartında satır içi başlık ve renk değişimi.
void main() {
  setUp(TaskRepository.all.clear);

  const wide = Size(1400, 1000);

  DateTime thisMonday() {
    final today = Task.dayKey(DateTime.now());
    return today.subtract(Duration(days: today.weekday - 1));
  }

  Future<Task> pumpWeekWithTask(
    WidgetTester tester, {
    String title = 'BBG Çalışma',
    Color? color,
  }) async {
    useScreenSize(tester, wide);
    final monday = thisMonday();
    late Task task;

    await pumpApp(
      tester,
      const WeekViewScreen(),
      seed: (store) {
        task = Task(
          title: title,
          color: color ?? kTaskColors.first,
          categoryName: 'Ders Çalışma',
          date: monday,
          startHour: 14,
          durationHours: 2,
        );
        store.addTask(task);
      },
    );
    return task;
  }

  Future<void> openPreview(WidgetTester tester, String title) async {
    await tester.tap(find.text(title).first);
    await tester.pumpAndSettle();
    expect(find.text('Düzenle'), findsOneWidget, reason: 'önizleme açılmalı');
  }

  testWidgets('önizlemede başlığa tıklayıp Enter ile ad değiştirilebilir', (
    tester,
  ) async {
    final task = await pumpWeekWithTask(tester);
    await openPreview(tester, 'BBG Çalışma');

    await tester.tap(find.byKey(const ValueKey('preview-title')));
    await tester.pumpAndSettle();

    final field = find.byKey(const ValueKey('preview-title-field'));
    expect(field, findsOneWidget);

    await tester.enterText(field, 'Algoritma Çalışma');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(task.title, 'Algoritma Çalışma');
    expect(field, findsNothing);
    // Önizleme açık kalır ve yeni başlığı gösterir (blokta + önizlemede).
    expect(find.text('Düzenle'), findsOneWidget);
    expect(find.text('Algoritma Çalışma'), findsNWidgets(2));
  });

  testWidgets(
    'başlık düzenlerken Backspace veya Space işi silmez / kartı kapatmaz',
    (tester) async {
      final task = await pumpWeekWithTask(tester);
      await openPreview(tester, 'BBG Çalışma');

      await tester.tap(find.byKey(const ValueKey('preview-title')));
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();

      // İş hâlâ depoda ve önizleme açık.
      expect(TaskRepository.all.any((t) => t.id == task.id), isTrue);
      expect(find.byKey(const ValueKey('preview-title-field')), findsOneWidget);
      expect(find.text('Düzenle'), findsOneWidget);
    },
  );

  testWidgets('Escape başlık düzenlemeyi iptal eder, kart açık kalır', (
    tester,
  ) async {
    final task = await pumpWeekWithTask(tester);
    await openPreview(tester, 'BBG Çalışma');

    await tester.tap(find.byKey(const ValueKey('preview-title')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('preview-title-field')),
      'Yanlış Ad',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(task.title, 'BBG Çalışma');
    expect(find.byKey(const ValueKey('preview-title-field')), findsNothing);
    expect(find.text('Düzenle'), findsOneWidget);
  });

  testWidgets('boş bırakılan başlık eski adına döner', (tester) async {
    final task = await pumpWeekWithTask(tester);
    await openPreview(tester, 'BBG Çalışma');

    await tester.tap(find.byKey(const ValueKey('preview-title')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('preview-title-field')),
      '   ',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(task.title, 'BBG Çalışma');
    expect(find.byKey(const ValueKey('preview-title-field')), findsNothing);
  });

  testWidgets('alan dışına dokunmak yeni başlığı kaydeder', (tester) async {
    final task = await pumpWeekWithTask(tester);
    await openPreview(tester, 'BBG Çalışma');

    await tester.tap(find.byKey(const ValueKey('preview-title')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('preview-title-field')),
      'Fizik Tekrar',
    );
    // Önizleme içindeki detay satırına dokun.
    await tester.tap(find.text('Ders Çalışma'));
    await tester.pumpAndSettle();

    expect(task.title, 'Fizik Tekrar');
    expect(find.byKey(const ValueKey('preview-title-field')), findsNothing);
  });

  testWidgets('renk noktasına tıklayıp renk değiştirilebilir', (tester) async {
    final task = await pumpWeekWithTask(tester, color: kTaskColors[0]);
    await openPreview(tester, 'BBG Çalışma');

    expect(find.byType(ColorDots), findsNothing);

    await tester.tap(find.byKey(const ValueKey('preview-color-trigger')));
    await tester.pumpAndSettle();
    expect(find.byType(ColorDots), findsOneWidget);

    await tester.tap(find.byTooltip('mavi'));
    await tester.pumpAndSettle();

    expect(task.color, kTaskColors[1]);
    // Önizleme ve renk seçici açık kalır; tekrar dokununca seçici kapanır.
    expect(find.byType(ColorDots), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('preview-color-trigger')));
    await tester.pumpAndSettle();
    expect(find.byType(ColorDots), findsNothing);
  });

  testWidgets('önizlemedeki renk seçiciden özel renk seçilebilir', (
    tester,
  ) async {
    final task = await pumpWeekWithTask(tester, color: kTaskColors[0]);
    await openPreview(tester, 'BBG Çalışma');

    await tester.tap(find.byKey(const ValueKey('preview-color-trigger')));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Özel renk'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('custom-color-hex')),
      'AB12CD',
    );
    await tester.pump();
    await tester.tap(find.text('Seç'));
    await tester.pumpAndSettle();

    expect(task.color, const Color(0xFFAB12CD));
  });
}
