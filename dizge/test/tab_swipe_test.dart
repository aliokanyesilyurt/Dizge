import 'package:dizge/core/navigation_controller.dart';
import 'package:dizge/models/task.dart';
import 'package:dizge/screens/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// Telefonda kaydırarak gezinme (renk-bolum-hedef planı M2, M3).
void main() {
  setUp(TaskRepository.all.clear);

  Future<ProviderContainer> pumpPhone(
    WidgetTester tester,
    AppSection start,
  ) async {
    useScreenSize(tester, const Size(390, 844));
    final container = await pumpApp(tester, const AppShell());
    container.read(navigationProvider.notifier).go(start);
    await tester.pumpAndSettle();
    return container;
  }

  AppSection section(ProviderContainer c) => c.read(navigationProvider).section;

  testWidgets('M2: soldan kenar kaydırması menüyü açar', (tester) async {
    await pumpPhone(tester, AppSection.month);

    await tester.dragFrom(const Offset(4, 420), const Offset(260, 0));
    await tester.pumpAndSettle();

    final scaffold = tester.firstState<ScaffoldState>(find.byType(Scaffold));
    expect(scaffold.isDrawerOpen, isTrue);
  });

  testWidgets('M3: İşler sekmesinde sola fırlatma Havuz\'u açar', (
    tester,
  ) async {
    final c = await pumpPhone(tester, AppSection.todos);

    await tester.flingFrom(const Offset(250, 420), const Offset(-200, 0), 1500);
    await tester.pumpAndSettle();
    expect(section(c), AppSection.pool);

    await tester.flingFrom(const Offset(150, 420), const Offset(200, 0), 1500);
    await tester.pumpAndSettle();
    expect(section(c), AppSection.todos);
  });

  testWidgets('M3: yavaş kaydırma sekmeyi değiştirmez', (tester) async {
    final c = await pumpPhone(tester, AppSection.todos);

    await tester.dragFrom(const Offset(250, 420), const Offset(-60, 0));
    await tester.pumpAndSettle();
    expect(section(c), AppSection.todos);
  });

  testWidgets('M3: takvimde sayfa kaydırması sekme değiştirmez, sağ kenar '
      'değiştirir', (tester) async {
    final c = await pumpPhone(tester, AppSection.month);

    await tester.flingFrom(const Offset(250, 300), const Offset(-200, 0), 1500);
    await tester.pumpAndSettle();
    expect(section(c), AppSection.month);

    await tester.flingFrom(const Offset(380, 300), const Offset(-200, 0), 1500);
    await tester.pumpAndSettle();
    expect(section(c), AppSection.agenda);
  });

  testWidgets('M3: Havuz son sekme, sola fırlatma bir yere gitmez', (
    tester,
  ) async {
    final c = await pumpPhone(tester, AppSection.pool);

    await tester.flingFrom(const Offset(250, 420), const Offset(-200, 0), 1500);
    await tester.pumpAndSettle();
    expect(section(c), AppSection.pool);
  });

  double page(WidgetTester tester) =>
      tester.widget<PageView>(find.byType(PageView).first).controller!.page!;

  testWidgets('M4: telefonda ayın altındaki listeden de ay değişir', (
    tester,
  ) async {
    await pumpPhone(tester, AppSection.month);
    final before = page(tester);

    // Izgaranın altı: seçili günün listesi, `PageView`'in dışında.
    await tester.flingFrom(const Offset(200, 650), const Offset(-200, 0), 1500);
    await tester.pumpAndSettle();
    expect(page(tester), before + 1);

    await tester.flingFrom(const Offset(200, 650), const Offset(200, 0), 1500);
    await tester.pumpAndSettle();
    expect(page(tester), before);
  });

  testWidgets('M4: telefonda ızgaranın kendisinde sırayla ay değişir', (
    tester,
  ) async {
    await pumpPhone(tester, AppSection.month);
    final before = page(tester);

    for (var i = 1; i <= 2; i++) {
      await tester.flingFrom(
        const Offset(200, 300),
        const Offset(-200, 0),
        1500,
      );
      await tester.pumpAndSettle();
      expect(page(tester), before + i);
    }
  });

  testWidgets('M4: telefonda hafta başlığından da hafta değişir', (
    tester,
  ) async {
    await pumpPhone(tester, AppSection.week);
    final before = page(tester);
    final top = tester.getRect(find.byType(PageView).first).top;

    await tester.flingFrom(Offset(200, top - 20), const Offset(-200, 0), 1500);
    await tester.pumpAndSettle();
    expect(page(tester), before + 1);
  });
}
