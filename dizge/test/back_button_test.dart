import 'package:dizge/core/navigation_controller.dart';
import 'package:dizge/models/task.dart';
import 'package:dizge/screens/app_shell.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// Alttaki geri tuşu: bir basış önceki sekmeye döner, ikincisi çıkışı sorar.
void main() {
  setUp(TaskRepository.all.clear);

  test('geri tek adım: önceki sekmeye döner, sonra dönülecek yer kalmaz', () {
    final nav = NavigationController();
    expect(nav.back(), isFalse);

    nav.go(AppSection.todos);
    nav.go(AppSection.pool);
    expect(nav.back(), isTrue);
    expect(nav.state.section, AppSection.todos);
    expect(nav.back(), isFalse, reason: 'ikinci geri çıkışı sormalı');
  });

  test('aynı yere gitmek geçmişi kirletmez', () {
    final nav = NavigationController()..go(AppSection.week);
    expect(nav.canGoBack, isFalse);
  });

  testWidgets('geri tuşu önce sekmeye döner, sonra çıkışı sorar', (
    tester,
  ) async {
    var exited = false;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemNavigator.pop') exited = true;
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    useScreenSize(tester, const Size(400, 800));
    final container = await pumpApp(tester, const AppShell());
    container.read(navigationProvider.notifier).go(AppSection.todos);
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(container.read(navigationProvider).section, AppSection.week);
    expect(find.text('Uygulamadan çıkılsın mı?'), findsNothing);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Uygulamadan çıkılsın mı?'), findsOneWidget);

    await tester.tap(find.text('Hayır'));
    await tester.pumpAndSettle();
    expect(find.text('Uygulamadan çıkılsın mı?'), findsNothing);
    expect(exited, isFalse);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Evet'));
    await tester.pumpAndSettle();
    expect(exited, isTrue);
  });
}
