import 'dart:async';

import 'package:dizge/core/auth_service.dart';
import 'package:dizge/core/connectivity.dart';
import 'package:dizge/core/features.dart';
import 'package:dizge/core/theme_mode_controller.dart';
import 'package:dizge/data/local_store.dart';
import 'package:dizge/data/persistence_providers.dart';
import 'package:dizge/data/sync/sync_engine.dart';
import 'package:dizge/models/task.dart';
import 'package:dizge/screens/app_shell.dart';
import 'package:dizge/screens/auth_gate.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// A4 — Hesapla açılışta takvim güncellenmiş açılır; açılış karesi beklerken
/// ayarlar hesaptan gelir. Ağ yavaşsa da açılış kilitlenmez.
class _SlowSettings implements SettingsGateway {
  final gate = Completer<void>();
  Map<String, dynamic> remote = {'themeMode': 'dark'};

  @override
  Future<Map<String, dynamic>> fetchSettings() async {
    await gate.future;
    return remote;
  }

  @override
  Future<void> saveSettings(Map<String, dynamic> patch) async =>
      remote = {...remote, ...patch};
}

class _Online extends ConnectivityService {
  @override
  Future<NetworkStatus> current() async => NetworkStatus.online;
}

void main() {
  setUp(TaskRepository.all.clear);

  Future<(_SlowSettings, List<Override>)> device({
    bool synced = true,
    bool guest = false,
  }) async {
    final disk = InMemoryStore();
    await disk.init();
    // İmleç: bu cihaz hesapla daha önce eşitlendi.
    if (synced) {
      await disk.writeString(kSyncCursorKey, '2026-10-25T10:00:00Z');
    }
    if (guest) await disk.writeString(kGuestModeKey, 'yes');
    final auth = FakeAuthService(
      user: guest ? null : const AuthUser(id: 'k1', email: 'ali@example.com'),
    );
    addTearDown(auth.dispose);
    final settings = _SlowSettings();
    return (
      settings,
      [
        authServiceProvider.overrideWithValue(auth),
        localStoreProvider.overrideWithValue(disk),
        settingsGatewayProvider.overrideWithValue(settings),
        connectivityServiceProvider.overrideWithValue(_Online()),
      ],
    );
  }

  testWidgets('hesapla açılışta güncelleme bitmeden takvim açılmaz', (
    tester,
  ) async {
    useScreenSize(tester, const Size(1200, 1000));
    final (settings, overrides) = await device();
    final container = await pumpApp(
      tester,
      const AuthGate(),
      overrides: overrides,
    );

    expect(find.byType(Splash), findsOneWidget);
    expect(find.byType(AppShell), findsNothing);

    settings.gate.complete();
    await tester.pumpAndSettle();

    expect(find.byType(AppShell), findsOneWidget);
    // Ayar takvim çizilmeden hesaptan geldi.
    expect(container.read(themeModeProvider), ThemeMode.dark);
  });

  testWidgets('ağ yavaşsa üç saniyede yerel veriyle açılır', (tester) async {
    useScreenSize(tester, const Size(1200, 1000));
    final (_, overrides) = await device();
    await pumpApp(tester, const AuthGate(), overrides: overrides);
    expect(find.byType(AppShell), findsNothing);

    await tester.pump(HomeGate.settingsWait);
    await tester.pumpAndSettle();

    expect(find.byType(AppShell), findsOneWidget);
  });

  testWidgets('bu cihazdaki ilk girişte beklenmez (ilk senkron karşılar)', (
    tester,
  ) async {
    useScreenSize(tester, const Size(1200, 1000));
    final (_, overrides) = await device(synced: false);
    await pumpApp(tester, const AuthGate(), overrides: overrides);

    expect(find.byType(AppShell), findsOneWidget);
  });

  testWidgets('misafir beklemeden açılır', (tester) async {
    useScreenSize(tester, const Size(1200, 1000));
    final (_, overrides) = await device(guest: true);
    await pumpApp(tester, const AuthGate(), overrides: overrides);

    expect(find.byType(AppShell), findsOneWidget);
  });
}
