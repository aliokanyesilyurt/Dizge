import 'package:dizge/core/handwriting_recognizer.dart';
import 'package:dizge/core/ink_lines.dart';
import 'package:dizge/core/ink_logic.dart';
import 'package:dizge/widgets/ink_layer.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeRecognizer implements HandwritingRecognizer {
  int calls = 0;

  @override
  RecognizerState get state => RecognizerState.ready;

  @override
  Future<void> warmUp() async {}

  @override
  Future<List<String>> recognizeLines(List<InkLine> lines) async {
    calls++;
    return List.filled(lines.length, 'Diş hekimi');
  }
}

/// Kalem planı K2: hedef sözleşmesi, en derin hedef, önizleme ve ✓ onayı,
/// işaretlerin tanımaya gitmemesi, tuvallerin kalemi kendisinin alması.
void main() {
  late List<String> log;
  late _FakeRecognizer recognizer;
  late int taps;

  InkTextHandler handler(String name) =>
      (drop) => InkProposal(
        where: name,
        commit: (text) {
          log.add('$name:$text');
          return null;
        },
      );

  Future<void> pump(WidgetTester tester, {bool on = true}) async {
    log = [];
    taps = 0;
    recognizer = _FakeRecognizer();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          inkModeProvider.overrideWithValue(on),
          handwritingRecognizerProvider.overrideWithValue(recognizer),
          inkStylusSeenProvider.overrideWith((ref) => InkStylusMemory(null)),
        ],
        child: MaterialApp(
          builder: (context, child) => InkLayer(child: child!),
          home: Scaffold(
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 200,
                  child: InkTarget(
                    onText: handler('A'),
                    child: ColoredBox(
                      color: Colors.white,
                      child: Align(
                        alignment: Alignment.topRight,
                        child: SizedBox(
                          width: 150,
                          height: 150,
                          // Yazıyı istemeyen hedef: sıra A'ya kalır.
                          child: InkTarget(
                            onText: (_) => null,
                            child: const ColoredBox(color: Colors.yellow),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  height: 200,
                  child: InkTarget(
                    onText: handler('B'),
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: SizedBox(
                        width: 150,
                        height: 100,
                        child: InkTarget(
                          onText: handler('C'),
                          child: const ColoredBox(color: Colors.grey),
                        ),
                      ),
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    height: 60,
                    width: 300,
                    child: InkTarget(
                      onGesture: (g) {
                        log.add('işaret:${g.name}');
                        return true;
                      },
                      child: GestureDetector(
                        onTap: () => taps++,
                        child: const ColoredBox(color: Colors.blue),
                      ),
                    ),
                  ),
                ),
                const SizedBox(
                  height: 100,
                  child: InkFree(child: ColoredBox(color: Colors.red)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> write(
    WidgetTester tester,
    Offset at, {
    Offset step = const Offset(6, 2),
    int moves = 10,
  }) async {
    final g = await tester.startGesture(at, kind: PointerDeviceKind.stylus);
    for (var i = 0; i < moves; i++) {
      await g.moveBy(step);
      await tester.pump();
    }
    await g.up();
    await tester.pump();
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump(kInkIdle + const Duration(milliseconds: 50));
    await tester.pump();
    await tester.pumpAndSettle();
  }

  testWidgets('yazı okunur, önizleme çıkar, ✓ ile kaydolur', (tester) async {
    await pump(tester);
    await write(tester, const Offset(40, 60));
    await settle(tester);

    expect(find.text('Diş hekimi'), findsOneWidget);
    expect(find.text('A'), findsOneWidget);
    expect(log, isEmpty, reason: 'tanıma sessizce kaydetmez');

    await tester.tap(find.byTooltip('Kaydet'));
    await tester.pumpAndSettle();
    expect(log, ['A:Diş hekimi']);
    expect(find.text('Diş hekimi'), findsNothing);
  });

  testWidgets('✕ iptal eder, hiçbir şey kaydolmaz', (tester) async {
    await pump(tester);
    await write(tester, const Offset(40, 60));
    await settle(tester);
    await tester.tap(find.byTooltip('Vazgeç'));
    await tester.pumpAndSettle();
    expect(log, isEmpty);
    expect(find.text('Diş hekimi'), findsNothing);
  });

  testWidgets('iç içe hedeflerde en derindeki seçilir', (tester) async {
    await pump(tester);
    await write(tester, const Offset(20, 230));
    await settle(tester);
    expect(find.text('C'), findsOneWidget);

    await write(tester, const Offset(300, 330));
    await settle(tester);
    expect(find.text('B'), findsOneWidget);
  });

  testWidgets('yazıyı istemeyen hedef sırayı üsttekine bırakır', (
    tester,
  ) async {
    await pump(tester);
    await write(tester, const Offset(700, 40));
    await settle(tester);
    expect(find.text('A'), findsOneWidget);
  });

  testWidgets('önizlemenin üstünü karalamak iptal eder', (tester) async {
    await pump(tester);
    await write(tester, const Offset(40, 60));
    await settle(tester);
    final card = tester.getRect(find.byType(InkPreviewCard));
    final g = await tester.startGesture(
      card.centerLeft + const Offset(20, 0),
      kind: PointerDeviceKind.stylus,
    );
    for (var i = 0; i < 6; i++) {
      await g.moveBy(const Offset(120, 3));
      await tester.pump();
      await g.moveBy(const Offset(-120, 3));
      await tester.pump();
    }
    await g.up();
    await tester.pumpAndSettle();
    expect(find.byType(InkPreviewCard), findsNothing);
    expect(log, isEmpty);
  });

  testWidgets('düzeltilen metin kaydolur', (tester) async {
    await pump(tester);
    await write(tester, const Offset(40, 60));
    await settle(tester);
    await tester.tap(find.text('Diş hekimi'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Dişçi');
    await tester.tap(find.byTooltip('Kaydet'));
    await tester.pumpAndSettle();
    expect(log, ['A:Dişçi']);
  });

  testWidgets('bloğun üstünü çizmek işarettir, tanımaya gitmez', (
    tester,
  ) async {
    await pump(tester);
    await write(tester, const Offset(10, 430), step: const Offset(28, 0));
    await settle(tester);
    expect(log, ['işaret:strike']);
    expect(recognizer.calls, 0);
  });

  testWidgets('yazı yokken kalem dokunuşu düğmeye geçer', (tester) async {
    await pump(tester);
    await tester.tapAt(const Offset(100, 430), kind: PointerDeviceKind.stylus);
    await tester.pumpAndSettle();
    expect(taps, 1);
  });

  testWidgets('kendi tuvali olan yerde katman yazmaz', (tester) async {
    await pump(tester);
    await write(tester, const Offset(40, 500));
    await settle(tester);
    expect(recognizer.calls, 0);
    expect(find.byType(InkPreviewCard), findsNothing);
  });

  testWidgets('mod kapalıyken kalem yazmaz', (tester) async {
    await pump(tester, on: false);
    await write(tester, const Offset(40, 60));
    await settle(tester);
    expect(recognizer.calls, 0);
    expect(find.byType(InkPreviewCard), findsNothing);
  });
}
