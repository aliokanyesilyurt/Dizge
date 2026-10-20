import 'package:dizge/core/screen_shape.dart';
import 'package:dizge/widgets/undo_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'helpers.dart';

/// Bildirimler ekrana oturmalı: telefonda alt menünün ve sistem çubuğunun
/// üstünde, tam görünür (plan K3).
void main() {
  var undone = 0;

  Widget trigger() => Builder(
    builder: (context) => Scaffold(
      body: Center(
        child: TextButton(
          onPressed: () => offerUndo(context, 'İş taşındı', () => undone++),
          child: const Text('tetik'),
        ),
      ),
    ),
  );

  Future<void> show(WidgetTester tester) async {
    await tester.pumpWidget(testApp(home: trigger()));
    await tester.tap(find.text('tetik'));
    await tester.pumpAndSettle();
  }

  setUp(() => undone = 0);

  testWidgets('telefonda alt menünün ve sistem çubuğunun üstünde, ortada', (
    tester,
  ) async {
    useScreenSize(tester, const Size(400, 800));
    // Sistem gezinme çubuğu: 48 mantıksal px.
    tester.view.viewPadding = const FakeViewPadding(bottom: 48);
    addTearDown(tester.view.resetViewPadding);
    await show(tester);

    final rect = tester.getRect(find.byType(ShadToast));
    expect(rect.bottom, lessThanOrEqualTo(800 - 48 - bottomNavHeight));
    expect(rect.center.dx, closeTo(200, 1));
  });

  testWidgets('geniş ekranda sağ altta', (tester) async {
    useScreenSize(tester, const Size(1400, 900));
    await show(tester);

    final rect = tester.getRect(find.byType(ShadToast));
    expect(rect.right, greaterThan(1300));
    expect(rect.bottom, greaterThan(800));
  });

  // Kaydırarak kapatma (plan K2).
  for (final size in const [Size(400, 800), Size(1400, 900)]) {
    testWidgets('yana kaydırılan bildirim kapanır (${size.width})', (
      tester,
    ) async {
      useScreenSize(tester, size);
      await show(tester);
      expect(find.text('İş taşındı'), findsOneWidget);

      await tester.drag(find.text('İş taşındı'), const Offset(300, 0));
      await tester.pumpAndSettle();
      expect(find.text('İş taşındı'), findsNothing);
      // Kaydırmak geri almak değil: iş yerinde kalır.
      expect(undone, 0);
    });
  }

  testWidgets('az kaydırılan bildirim yerine döner', (tester) async {
    useScreenSize(tester, const Size(400, 800));
    await show(tester);
    final before = tester.getRect(find.byType(ShadToast).last);

    final gesture = await tester.startGesture(
      tester.getCenter(find.text('İş taşındı')),
    );
    for (var i = 0; i < 4; i++) {
      await gesture.moveBy(const Offset(10, 0));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await gesture.up();
    await tester.pumpAndSettle();

    expect(find.text('İş taşındı'), findsOneWidget);
    expect(tester.getRect(find.byType(ShadToast).last), before);
  });

  testWidgets('geri al düğmesi kaydırma sarmalının içinde de çalışır', (
    tester,
  ) async {
    useScreenSize(tester, const Size(400, 800));
    await show(tester);
    await tester.tap(find.text('Geri al'));
    await tester.pumpAndSettle();
    expect(undone, 1);
    expect(find.text('İş taşındı'), findsNothing);
  });
}
