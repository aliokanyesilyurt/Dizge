import 'package:dizge/core/auth_service.dart';
import 'package:dizge/core/features.dart';
import 'package:dizge/data/app_store.dart';
import 'package:dizge/data/local_store.dart';
import 'package:dizge/data/persistence_providers.dart';
import 'package:dizge/models/task.dart';
import 'package:dizge/screens/app_shell.dart';
import 'package:dizge/screens/auth_gate.dart';
import 'package:dizge/screens/onboarding_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// Ö2 — Başlangıç: yalnız yeni kullanıcıya, bir kez.
class _RemoteSettings implements SettingsGateway {
  _RemoteSettings(this.remote);

  Map<String, dynamic> remote;

  @override
  Future<Map<String, dynamic>> fetchSettings() async => remote;

  @override
  Future<void> saveSettings(Map<String, dynamic> patch) async =>
      remote = {...remote, ...patch};
}

void main() {
  setUp(TaskRepository.all.clear);

  Future<(InMemoryStore, List<Override>)> device({
    bool guest = false,
    SettingsGateway? settings,
  }) async {
    final disk = InMemoryStore();
    await disk.init();
    if (guest) await disk.writeString(kGuestModeKey, 'yes');
    final auth = FakeAuthService(
      user: guest ? null : const AuthUser(id: 'k1', email: 'ali@example.com'),
    );
    addTearDown(auth.dispose);
    return (
      disk,
      [
        authServiceProvider.overrideWithValue(auth),
        localStoreProvider.overrideWithValue(disk),
        if (settings != null)
          settingsGatewayProvider.overrideWithValue(settings),
      ],
    );
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  testWidgets('yeni hesapta akış açılır, bitince takvime geçilir', (
    tester,
  ) async {
    useScreenSize(tester, const Size(1200, 1000));
    final (_, overrides) = await device();
    final container = await pumpApp(
      tester,
      const AuthGate(),
      overrides: overrides,
      onboarded: false,
    );

    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(find.text('1/5'), findsOneWidget);

    await tapText(tester, 'İleri'); // Görünüm
    // Özellikler: Notlar'ı kapat.
    final notes = find.ancestor(
      of: find.text('Notlar'),
      matching: find.byType(Row),
    );
    await tester.tap(
      find.descendant(of: notes.first, matching: find.byType(Switch)),
    );
    await tester.pumpAndSettle();
    await tapText(tester, 'İleri');
    await tapText(tester, 'Atla'); // Grup
    await tapText(tester, 'Atla'); // Davetler
    expect(find.text('Notlar'), findsOneWidget); // özette kapalı bölüm

    await tapText(tester, 'Takvime geç');

    expect(find.byType(AppShell), findsOneWidget);
    final prefs = container.read(featuresProvider);
    expect(prefs.onboardingDone, isTrue);
    expect(prefs.isOn(Feature.notes), isFalse);
  });

  testWidgets('kaydı olan eski kullanıcıya açılmaz, görüldü sayılır', (
    tester,
  ) async {
    useScreenSize(tester, const Size(1200, 1000));
    final (_, overrides) = await device();
    final container = await pumpApp(
      tester,
      const AuthGate(),
      overrides: overrides,
      onboarded: false,
      seed: (AppStore store) => store.addTask(
        Task(title: 'Eski iş', color: Colors.blue, date: DateTime(2026, 10, 1)),
      ),
    );

    expect(find.byType(OnboardingScreen), findsNothing);
    expect(find.byType(AppShell), findsOneWidget);
    expect(container.read(featuresProvider).onboardingDone, isTrue);
  });

  testWidgets('başka cihazda bitirilmişse yeni cihazda sorulmaz', (
    tester,
  ) async {
    useScreenSize(tester, const Size(1200, 1000));
    final (_, overrides) = await device(
      settings: _RemoteSettings({
        'featuresOff': ['goals'],
        'onboardingDone': true,
      }),
    );
    final container = await pumpApp(
      tester,
      const AuthGate(),
      overrides: overrides,
      onboarded: false,
    );

    expect(find.byType(OnboardingScreen), findsNothing);
    expect(container.read(featuresProvider).isOn(Feature.goals), isFalse);
  });

  testWidgets('misafirde grup adımı kilitli', (tester) async {
    useScreenSize(tester, const Size(1200, 1000));
    final (_, overrides) = await device(guest: true);
    await pumpApp(
      tester,
      const AuthGate(),
      overrides: overrides,
      onboarded: false,
    );

    await tapText(tester, 'Atla');
    await tapText(tester, 'Atla');

    expect(find.text('Giriş yapınca açılır'), findsOneWidget);
    expect(find.text('Davet koduyla katıl'), findsNothing);
  });

  testWidgets('giriş yapanda grup adımı katıl ve kur sunar', (tester) async {
    useScreenSize(tester, const Size(1200, 1000));
    final (_, overrides) = await device();
    await pumpApp(
      tester,
      const AuthGate(),
      overrides: overrides,
      onboarded: false,
    );

    await tapText(tester, 'Atla');
    await tapText(tester, 'Atla');

    expect(find.text('Davet koduyla katıl'), findsOneWidget);
    expect(find.text('Grup kur'), findsOneWidget);
    expect(find.text('Giriş yapınca açılır'), findsNothing);
  });
}
