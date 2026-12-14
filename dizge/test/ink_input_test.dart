import 'dart:ui';

import 'package:dizge/core/ink_input.dart';
import 'package:dizge/widgets/ink_stroke_recognizer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Kalem planı §4a: marka değil giriş türü. Kalem yazar/parmak gezer, kalem
/// yoksa parmak yazar, kısa dokunuş ve iki parmak ekrana kalır.
void main() {
  group('kural', () {
    test('kalem görülünce kalem düzeni, görülmezse parmak düzeni', () {
      expect(InkLayout.of(stylusSeen: true), InkLayout.pen);
      expect(InkLayout.of(stylusSeen: false), InkLayout.finger);
    });

    test('kalem her düzende yazar, parmak yalnız parmak düzeninde', () {
      for (final layout in InkLayout.values) {
        expect(inkClaims(layout, PointerDeviceKind.stylus), isTrue);
      }
      expect(inkClaims(InkLayout.pen, PointerDeviceKind.touch), isFalse);
      expect(inkClaims(InkLayout.finger, PointerDeviceKind.touch), isTrue);
      expect(inkClaims(InkLayout.finger, PointerDeviceKind.trackpad), isFalse);
    });

    test('kalemsiz bilgisayarda fare parmak gibi yazar, kalemlide gezinir', () {
      expect(inkClaims(InkLayout.finger, PointerDeviceKind.mouse), isTrue);
      expect(inkClaims(InkLayout.pen, PointerDeviceKind.mouse), isFalse);
      expect(inkWritesAtOnce(PointerDeviceKind.mouse), isFalse);
    });

    test('parmak eşiği geçmeden yazmaz', () {
      expect(inkStartsWriting(Offset.zero, const Offset(3, 0)), isFalse);
      expect(inkStartsWriting(Offset.zero, const Offset(0, 6)), isTrue);
    });
  });

  group('tanıyıcı, kaydırılan liste ve düğme altında', () {
    late List<String> log;
    late int taps;
    late ScrollController scroll;

    Future<void> pump(
      WidgetTester tester,
      InkLayout layout, {
      bool chunkOpen = true,
    }) async {
      log = [];
      taps = 0;
      scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: RawGestureDetector(
            behavior: HitTestBehavior.translucent,
            gestures: {
              InkStrokeRecognizer:
                  GestureRecognizerFactoryWithHandlers<InkStrokeRecognizer>(
                    InkStrokeRecognizer.new,
                    (r) {
                      r.layout = () => layout;
                      r.chunkOpen = () => chunkOpen;
                      r.onStrokeStart = (_, _) => log.add('başla');
                      r.onStrokeEnd = () => log.add('bitti');
                      r.onStrokeCancel = () => log.add('iptal');
                    },
                  ),
            },
            child: ListView(
              controller: scroll,
              children: [
                SizedBox(
                  height: 100,
                  child: GestureDetector(
                    onTap: () => taps++,
                    child: const ColoredBox(color: Color(0xFF000000)),
                  ),
                ),
                const SizedBox(height: 3000),
              ],
            ),
          ),
        ),
      );
    }

    Future<void> drag(
      WidgetTester tester,
      PointerDeviceKind kind, {
      Offset at = const Offset(200, 300),
    }) async {
      final g = await tester.startGesture(at, kind: kind);
      for (var i = 0; i < 10; i++) {
        await g.moveBy(const Offset(0, -10));
        await tester.pump();
      }
      await g.up();
      await tester.pumpAndSettle();
    }

    testWidgets('kalem düzeninde kalem yazar, liste kaymaz', (tester) async {
      await pump(tester, InkLayout.pen);
      await drag(tester, PointerDeviceKind.stylus);
      expect(log, ['başla', 'bitti']);
      expect(scroll.offset, 0);
    });

    testWidgets('yazı yokken de kıpırdayan kalem yazar, liste kaymaz', (
      tester,
    ) async {
      await pump(tester, InkLayout.pen, chunkOpen: false);
      await drag(tester, PointerDeviceKind.stylus);
      expect(log, ['başla', 'bitti']);
      expect(scroll.offset, 0);
    });

    testWidgets('kalem düzeninde parmak listeyi kaydırır', (tester) async {
      await pump(tester, InkLayout.pen);
      await drag(tester, PointerDeviceKind.touch);
      expect(log, isEmpty);
      expect(scroll.offset, greaterThan(0));
    });

    testWidgets('parmak düzeninde tek parmak yazar, liste kaymaz', (
      tester,
    ) async {
      await pump(tester, InkLayout.finger);
      await drag(tester, PointerDeviceKind.touch);
      expect(log, ['başla', 'bitti']);
      expect(scroll.offset, 0);
    });

    testWidgets('parmak düzeninde kısa dokunuş düğmeye geçer', (tester) async {
      await pump(tester, InkLayout.finger);
      await tester.tapAt(const Offset(200, 50));
      await tester.pumpAndSettle();
      expect(taps, 1);
      expect(log, isEmpty);
    });

    testWidgets('yazı yokken kalem dokunuşu düğmeye geçer', (tester) async {
      await pump(tester, InkLayout.pen, chunkOpen: false);
      await tester.tapAt(const Offset(200, 50), kind: PointerDeviceKind.stylus);
      await tester.pumpAndSettle();
      expect(taps, 1);
      expect(log, isEmpty);
    });

    testWidgets('kalem düzeninde parmak dokunuşu düğmeye geçer', (
      tester,
    ) async {
      await pump(tester, InkLayout.pen);
      await tester.tapAt(const Offset(200, 50));
      await tester.pumpAndSettle();
      expect(taps, 1);
    });

    testWidgets('ikinci parmak yazıyı iptal eder ve listeyi kaydırır', (
      tester,
    ) async {
      await pump(tester, InkLayout.finger);
      final first = await tester.startGesture(const Offset(100, 300));
      await first.moveBy(const Offset(0, -10));
      await tester.pump();
      expect(log, ['başla']);

      final second = await tester.startGesture(const Offset(300, 400));
      for (var i = 0; i < 6; i++) {
        await second.moveBy(const Offset(0, -20));
        await tester.pump();
      }
      expect(log, ['başla', 'iptal']);
      expect(scroll.offset, greaterThan(0));

      await second.up();
      await first.up();
      await tester.pumpAndSettle();
      expect(log, ['başla', 'iptal'], reason: 'iptal edilen vuruş bitmez');
    });
  });
}
