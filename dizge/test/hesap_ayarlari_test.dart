import 'package:dizge/core/account_settings.dart';
import 'package:dizge/core/features.dart';
import 'package:dizge/core/gap_label_controller.dart';
import 'package:dizge/core/notes_seen_controller.dart';
import 'package:dizge/core/theme_mode_controller.dart';
import 'package:dizge/data/local_store.dart';
import 'package:dizge/data/persistence_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// A1 — Ayarlar hesabın: hangi cihazdan girilirse aynı tema, aynı sıklık.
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
  late InMemoryStore disk;
  late _FakeSettings server;

  setUp(() async {
    disk = InMemoryStore();
    await disk.init();
    server = _FakeSettings();
  });

  /// Bir "cihaz": kendi deposu, ortak sunucu.
  ProviderContainer device([LocalStore? store]) {
    final c = ProviderContainer(
      overrides: [
        localStoreProvider.overrideWithValue(store ?? disk),
        settingsGatewayProvider.overrideWithValue(server),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  test('tema değişince hesaba gider', () async {
    final c = device();
    await c.read(themeModeProvider.notifier).set(ThemeMode.dark);
    await settle();

    expect(server.remote['themeMode'], 'dark');
  });

  test('başka cihazda açılınca hesabın teması gelir', () async {
    server.remote = {'themeMode': 'dark', 'gapLabel': 'on'};
    // Webdeki gibi boş bir depo.
    final web = InMemoryStore();
    await web.init();
    final c = device(web);
    expect(c.read(themeModeProvider), ThemeMode.system);

    await c.read(accountSettingsProvider).refresh();

    expect(c.read(themeModeProvider), ThemeMode.dark);
    expect(c.read(gapLabelProvider), isTrue);
  });

  test(
    'çevrimdışı değişiklik bekler, hesaptaki eski kopya onu ezmez',
    () async {
      server.remote = {'themeMode': 'light'};
      server.offline = true;
      final c = device();
      await c.read(themeModeProvider.notifier).set(ThemeMode.dark);
      await settle();
      expect(server.saves, 0);

      // Uygulama yeniden açıldı, ağ geldi.
      server.offline = false;
      final reopened = device();
      await reopened.read(accountSettingsProvider).refresh();

      expect(reopened.read(themeModeProvider), ThemeMode.dark);
      expect(server.remote['themeMode'], 'dark');
    },
  );

  test('hesapta hiç yoksa yerel ayar hesaba taşınır', () async {
    await disk.writeString(kThemeModeKey, 'light');
    final c = device();

    await c.read(accountSettingsProvider).refresh();

    expect(server.remote['themeMode'], 'light');
  });

  test('"okundu" geri gitmez', () async {
    await disk.writeString(kNotesSeenKey, '12');
    server.remote = {'notesSeen': '9'};
    final c = device();

    await c.read(accountSettingsProvider).refresh();

    expect(c.read(notesSeenProvider), 12);
    expect(server.remote['notesSeen'], '12');
  });

  test('tanınmayan değer açılışı düşürmez', () async {
    server.remote = {'themeMode': 'mor', 'gridDensity': 42};
    final c = device();

    await c.read(accountSettingsProvider).refresh();

    expect(c.read(themeModeProvider), ThemeMode.system);
  });
}
