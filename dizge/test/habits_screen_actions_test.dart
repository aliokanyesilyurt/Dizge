import 'package:dizge/data/app_store.dart';
import 'package:dizge/models/habit.dart';
import 'package:dizge/models/task.dart';
import 'package:dizge/screens/habits_screen.dart';
import 'package:dizge/theme/icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  setUp(TaskRepository.all.clear);

  Future<(ProviderContainer, AppStore)> pumpHabitsScreen(
    WidgetTester tester, {
    required List<Habit> habits,
  }) async {
    useScreenSize(tester, const Size(900, 1400));
    final container = ProviderContainer();
    final store = container.read(appStoreProvider);
    for (final h in habits) {
      store.addHabit(h);
    }
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(home: const HabitsScreen()),
      ),
    );
    await tester.pumpAndSettle();
    return (container, store);
  }

  group('Alışkanlıklar ekranı kart eylemleri', () {
    testWidgets(
      'kart altında "Havuza 1 ekle" ve "Takvime ekle" butonları bulunur',
      (tester) async {
        final habit = Habit(
          title: 'Kitap Oku',
          color: const Color(0xFF38BDF8),
          targetPerWeek: 4,
        );
        await pumpHabitsScreen(tester, habits: [habit]);

        expect(find.text('Havuza 1 ekle'), findsOneWidget);
        expect(find.text('Takvime ekle'), findsOneWidget);
        // gap > 1 olduğu için "Tümünü ekle (4)" de bulunur
        expect(find.text('Tümünü ekle (4)'), findsOneWidget);
      },
    );

    testWidgets('"Havuza 1 ekle" butonuna basınca havuza sadece 1 iş eklenir', (
      tester,
    ) async {
      final habit = Habit(
        title: 'Kitap Oku',
        color: const Color(0xFF38BDF8),
        targetPerWeek: 4,
      );
      final (_, store) = await pumpHabitsScreen(tester, habits: [habit]);

      expect(store.habitPoolGap(habit), 4);
      expect(TaskRepository.all.where((t) => t.inPool), isEmpty);

      await tester.tap(find.text('Havuza 1 ekle'));
      await tester.pumpAndSettle();

      final poolTasks = TaskRepository.all.where((t) => t.inPool).toList();
      expect(poolTasks, hasLength(1));
      expect(poolTasks.first.title, 'Kitap Oku');
      expect(store.habitPoolGap(habit), 3);
    });

    testWidgets(
      '3 nokta menüsü Düzenle, Havuza 1 adet ekle, Takvime ekle, Sil seçeneklerini içerir',
      (tester) async {
        final habit = Habit(
          title: 'Meditasyon',
          color: const Color(0xFF10B981),
          targetPerWeek: 3,
        );
        await pumpHabitsScreen(tester, habits: [habit]);

        // 3 nokta butonuna tıkla
        await tester.tap(find.byIcon(Ic.dotsThree));
        await tester.pumpAndSettle();

        expect(find.text('Düzenle'), findsOneWidget);
        expect(find.text('Havuza 1 adet ekle'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(PopupMenuItem<String>),
            matching: find.text('Takvime ekle'),
          ),
          findsOneWidget,
        );
        expect(find.text('Sil'), findsOneWidget);
      },
    );

    testWidgets(
      '3 nokta menüsünden Düzenle seçilince düzenleme diyaloğu açılır ve günceller',
      (tester) async {
        final habit = Habit(
          title: 'Meditasyon',
          color: const Color(0xFF10B981),
          targetPerWeek: 3,
        );
        await pumpHabitsScreen(tester, habits: [habit]);

        await tester.tap(find.byIcon(Ic.dotsThree));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Düzenle'));
        await tester.pumpAndSettle();

        expect(find.text('Alışkanlığı düzenle'), findsOneWidget);
        expect(find.text('Kaydet'), findsOneWidget);

        // Başlığı değiştir
        final input = find.byType(TextField);
        await tester.enterText(input, 'Derin Meditasyon');
        await tester.pumpAndSettle();

        await tester.tap(find.text('Kaydet'));
        await tester.pumpAndSettle();

        expect(habit.title, 'Derin Meditasyon');
        expect(find.text('Derin Meditasyon'), findsOneWidget);
      },
    );

    testWidgets('Takvime ekle butonuna basınca gün seçme diyaloğu açılır', (
      tester,
    ) async {
      final habit = Habit(
        title: 'Koşu',
        color: const Color(0xFFF97316),
        targetPerWeek: 2,
      );
      await pumpHabitsScreen(tester, habits: [habit]);

      await tester.tap(find.text('Takvime ekle'));
      await tester.pumpAndSettle();

      expect(find.text('"Koşu" hangi güne eklensin?'), findsOneWidget);
      expect(find.textContaining('Bugün ('), findsOneWidget);
      expect(find.textContaining('Yarın'), findsOneWidget);

      // Bugün seçeneğine bas
      await tester.tap(find.textContaining('Bugün ('));
      await tester.pumpAndSettle();

      // Takvime 1 iş eklenmiş olmalı
      final placedTasks = TaskRepository.all
          .where((t) => !t.inPool && t.title == 'Koşu')
          .toList();
      expect(placedTasks, hasLength(1));
    });
  });
}
