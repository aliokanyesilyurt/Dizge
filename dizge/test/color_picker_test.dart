import 'package:dizge/models/node.dart';
import 'package:dizge/models/task.dart' show kTaskColors;
import 'package:dizge/theme.dart';
import 'package:dizge/widgets/color_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// Ortak renk seçici ve özel renk (renk-bolum-hedef planı R1, R2).
void main() {
  Future<(ProviderContainer, List<Color>)> pumpDots(
    WidgetTester tester, {
    bool allowCustom = true,
  }) async {
    final picks = <Color>[];
    final container = await pumpApp(
      tester,
      Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => ColorDots(
            colors: kTaskColors,
            names: kTaskColorNames,
            selected: picks.isEmpty ? kTaskColors.first : picks.last,
            allowCustom: allowCustom,
            onPick: (c) => setState(() => picks.add(c)),
          ),
        ),
      ),
    );
    return (container, picks);
  }

  test('her hazır rengin bir adı var', () {
    expect(kTaskColorNames.length, kTaskColors.length);
    expect(kAvatarColorNames.length, kAvatarColors.length);
  });

  test('özel renk kayıttan aynen geri okunur', () {
    const custom = Color(0xFFAB12CD);
    expect(colorFromHex(colorToHex(custom)), custom);
  });

  testWidgets('16 hazır renk ve özel renk düğmesi görünür', (tester) async {
    final (_, picks) = await pumpDots(tester);

    expect(find.byTooltip('Özel renk'), findsOneWidget);
    await tester.tap(find.byTooltip('limon'));
    await tester.pumpAndSettle();
    expect(picks.single, kTaskColors[8]);
  });

  testWidgets('özel renk kapalıyken "+" yok', (tester) async {
    await pumpDots(tester, allowCustom: false);
    expect(find.byTooltip('Özel renk'), findsNothing);
  });

  testWidgets('hex yazılıp seçilen özel renk seçilir ve hatırlanır', (
    tester,
  ) async {
    final (container, picks) = await pumpDots(tester);

    await tester.tap(find.byTooltip('Özel renk'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('custom-color-hex')),
      'AB12CD',
    );
    await tester.pump();
    await tester.tap(find.text('Seç'));
    await tester.pumpAndSettle();

    expect(picks.single, const Color(0xFFAB12CD));
    expect(container.read(customColorsProvider), [const Color(0xFFAB12CD)]);
    // Seçicide artık özel renk olarak duruyor.
    expect(find.byTooltip('özel renk #AB12CD'), findsOneWidget);
  });

  testWidgets('vazgeçilen özel renk hiçbir şey seçmez', (tester) async {
    final (container, picks) = await pumpDots(tester);

    await tester.tap(find.byTooltip('Özel renk'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('custom-color-hue')));
    await tester.pump();
    await tester.tap(find.text('Vazgeç'));
    await tester.pumpAndSettle();

    expect(picks, isEmpty);
    expect(container.read(customColorsProvider), isEmpty);
  });

  test('son kullanılanlar en fazla altı, tekrar başa taşınır', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final ctl = container.read(customColorsProvider.notifier);
    for (var i = 0; i < 8; i++) {
      await ctl.remember(Color(0xFF000000 | i));
    }
    await ctl.remember(const Color(0xFF000003));

    final list = container.read(customColorsProvider);
    expect(list.length, CustomColorsController.max);
    expect(list.first, const Color(0xFF000003));
    expect(list.where((c) => c == const Color(0xFF000003)).length, 1);
  });
}
