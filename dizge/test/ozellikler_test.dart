import 'dart:convert';

import 'package:dizge/core/features.dart';
import 'package:dizge/core/navigation_controller.dart';
import 'package:dizge/data/local_store.dart';
import 'package:dizge/models/task.dart';
import 'package:dizge/screens/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// Ö1 — Özellikler: kapatılan bölüm menüden kalkar, verisi durur, seçim
/// giriş yapanda cihazlar arası taşınır.
class _FakeSettings implements SettingsGateway {
  Map<String, dynamic> remote = {};
  bool offline = false;
  int saves = 0;

  @override
  Future<Map<String, dynamic>> fetchSettings() async {
    if (offline) throw Exception('ağ yok');
    return remote;
  }

  @override
  Future<void> saveSettings(Map<String, dynamic> patch) async {
    if (offline) throw Exception('ağ yok');
    saves++;
    remote = {...remote, ...patch};
  }
}

void main() {
  group('FeaturesController', () {
    late InMemoryStore disk;
    late _FakeSettings server;

    setUp(() async {
      disk = InMemoryStore();
      await disk.init();
      server = _FakeSettings();
    });

    test('varsayılan: her şey açık', () {
      final c = FeaturesController(disk, server);
      for (final f in Feature.values) {
        expect(c.state.isOn(f), isTrue);
      }
      expect(c.state.shows(AppSection.week), isTrue);
    });

    test('kapatmak hem diske hem sunucuya yazar', () async {
      final c = FeaturesController(disk, server);
      await c.setOn(Feature.habits, false);

      expect(c.state.shows(AppSection.habits), isFalse);
      expect(server.remote['featuresOff'], ['habits']);
      // Yeniden açılışta aynı tercih okunur.
      expect(
        FeaturesController(disk, server).state.isOn(Feature.habits),
        isFalse,
      );
    });

    test(
      'çevrimdışı değişiklik bekler, sunucudaki eski kopya onu ezmez',
      () async {
        server.remote = {'featuresOff': <String>[], 'onboardingDone': true};
        server.offline = true;
        final c = FeaturesController(disk, server);
        await c.setOn(Feature.notes, false);
        expect(server.saves, 0);

        // Uygulama kapanıp açıldı, ağ geldi.
        server.offline = false;
        final reopened = FeaturesController(disk, server);
        await reopened.refresh();

        expect(reopened.state.isOn(Feature.notes), isFalse);
        expect(server.remote['featuresOff'], ['notes']);
      },
    );

    test('başka cihazın seçimi tazelemede gelir', () async {
      final c = FeaturesController(disk, server);
      server.remote = {
        'featuresOff': ['goals', 'reports'],
        'onboardingDone': true,
      };
      await c.refresh();

      expect(c.state.off, {Feature.goals, Feature.reports});
      expect(c.state.onboardingDone, isTrue);
    });

    test(
      'sunucuda hiç yoksa yerel seçim taşınır (misafirden hesaba)',
      () async {
        await disk.writeString(
          kFeaturesKey,
          jsonEncode({
            'featuresOff': ['habits'],
            'onboardingDone': true,
          }),
        );
        final c = FeaturesController(disk, server);
        await c.refresh();

        expect(server.remote['featuresOff'], ['habits']);
      },
    );

    test('tanınmayan bölüm adı atlanır', () {
      final p = FeaturePrefs.fromJson({
        'featuresOff': ['habits', 'yokBöyleBirŞey'],
      });
      expect(p.off, {Feature.habits});
    });

    test('yalnız yerel kapı hata vermez', () async {
      final c = FeaturesController(disk, const LocalOnlySettingsGateway());
      await c.setOn(Feature.routines, false);
      await c.refresh();
      expect(c.state.isOn(Feature.routines), isFalse);
    });
  });

  group('kenar çubuğu', () {
    setUp(TaskRepository.all.clear);
    const wide = Size(1400, 1000);

    testWidgets('kapatılan bölüm çubuktan kalkar, açınca döner', (
      tester,
    ) async {
      useScreenSize(tester, wide);
      final container = await pumpApp(tester, const AppShell());
      expect(find.text('Alışkanlıklar'), findsOneWidget);

      await container
          .read(featuresProvider.notifier)
          .setOn(Feature.habits, false);
      await tester.pumpAndSettle();
      expect(find.text('Alışkanlıklar'), findsNothing);
      // Omurga yerinde.
      expect(find.text('Haftalık'), findsOneWidget);

      await container
          .read(featuresProvider.notifier)
          .setOn(Feature.habits, true);
      await tester.pumpAndSettle();
      expect(find.text('Alışkanlıklar'), findsOneWidget);
    });

    testWidgets('açık bölüm kapatılınca haftaya dönülür', (tester) async {
      useScreenSize(tester, wide);
      final container = await pumpApp(tester, const AppShell());
      container.read(navigationProvider.notifier).go(AppSection.notes);
      await tester.pumpAndSettle();

      await container
          .read(featuresProvider.notifier)
          .setOn(Feature.notes, false);
      await tester.pumpAndSettle();

      expect(container.read(navigationProvider).section, AppSection.week);
    });
  });
}
