/// W3: webde iş verisi tarayıcıya yazılmaz, hesapla giriş zorunludur.
/// Tarayıcıda yalnız süreli oturum jetonu durur (beni-hatirla-plani.md).
///
/// Testler VM'de koştuğu için `kIsWeb` hep `false`; web davranışı
/// [webModeProvider] ile ve açık `web:` bayraklarıyla deneniyor.
library;

import 'package:dizge/bootstrap.dart';
import 'package:dizge/core/auth_service.dart';
import 'package:dizge/core/leave_guard.dart';
import 'package:dizge/core/web_mode.dart';
import 'package:dizge/data/local_store.dart';
import 'package:dizge/data/persistence_providers.dart';
import 'package:dizge/data/remembered_session.dart';
import 'package:dizge/data/sync/mutation.dart';
import 'package:dizge/data/sync/outbox.dart';
import 'package:dizge/data/tab_storage.dart';
import 'package:dizge/screens/account_screen.dart';
import 'package:dizge/screens/app_shell.dart';
import 'package:dizge/screens/auth_gate.dart';
import 'package:dizge/screens/welcome_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  void useWideScreen(WidgetTester tester) =>
      useScreenSize(tester, const Size(1200, 900));

  group('depo', () {
    test('webde şifreli kutu değil bellek deposu açılır', () async {
      final (store, degraded) = await openStore(web: true);
      expect(store, isA<InMemoryStore>());
      // Bilerek seçilmiş bir durum, arıza değil.
      expect(degraded, isFalse);
    });
  });

  group('oturum', () {
    test('webde oturum süreli depoda, PKCE sekmede tutulur', () {
      final options = webAuthOptions();
      expect(options.localStorage, isA<RememberedSessionStorage>());
      expect(options.pkceAsyncStorage, isA<TabPkceStorage>());
    });

    test('sekme deposu yazılanı geri verir, silineni unutur', () async {
      const storage = TabPkceStorage();
      await storage.setItem(key: 'k', value: 'v');
      expect(await storage.getItem(key: 'k'), 'v');
      await storage.removeItem(key: 'k');
      expect(await storage.getItem(key: 'k'), isNull);
    });
  });

  group('misafir', () {
    Future<List<Override>> guestFlagOnDisk(FakeAuthService auth) async {
      final disk = InMemoryStore();
      await disk.init();
      await disk.writeString(kGuestModeKey, 'yes');
      return [
        authServiceProvider.overrideWithValue(auth),
        localStoreProvider.overrideWithValue(disk),
        webModeProvider.overrideWithValue(true),
      ];
    }

    testWidgets('webde misafir bayrağı kapıyı açmaz', (tester) async {
      useWideScreen(tester);
      final auth = FakeAuthService();
      addTearDown(auth.dispose);

      await pumpApp(
        tester,
        const AuthGate(),
        overrides: await guestFlagOnDisk(auth),
      );

      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(find.byType(AppShell), findsNothing);
    });

    testWidgets('webde misafir düğmesi yok, metin tarayıcıya göre', (
      tester,
    ) async {
      useWideScreen(tester);
      final auth = FakeAuthService();
      addTearDown(auth.dispose);

      await pumpApp(
        tester,
        const AuthGate(),
        overrides: [
          authServiceProvider.overrideWithValue(auth),
          webModeProvider.overrideWithValue(true),
        ],
      );

      expect(find.text('Misafir olarak devam et'), findsNothing);
      expect(find.textContaining('bu cihazda şifreli'), findsNothing);
      expect(find.textContaining('bu tarayıcıda iz kalmaz'), findsOneWidget);
      // Webde sayfa açılışı sunucuya bağlı; "çevrimdışı da açılır" yanlış.
      expect(find.textContaining('çevrimdışı da açılır'), findsNothing);
    });

    testWidgets('masaüstünde misafir düğmesi yerinde', (tester) async {
      useWideScreen(tester);
      final auth = FakeAuthService();
      addTearDown(auth.dispose);

      await pumpApp(
        tester,
        const AuthGate(),
        overrides: [authServiceProvider.overrideWithValue(auth)],
      );

      expect(find.text('Misafir olarak devam et'), findsOneWidget);
    });
  });

  testWidgets('webde "Cihazdaki verileri sil" gösterilmez', (tester) async {
    // Uzun ekran: hesap listesi tembel kuruluyor, alttaki satırlar ekran
    // dışında kalırsa "yok" denetimi boşa geçer.
    useScreenSize(tester, const Size(1200, 4000));
    final auth = FakeAuthService(
      user: const AuthUser(id: 'k1', email: 'ali@example.com'),
    );
    addTearDown(auth.dispose);

    await pumpApp(
      tester,
      const AccountScreen(),
      overrides: [
        authServiceProvider.overrideWithValue(auth),
        webModeProvider.overrideWithValue(true),
      ],
    );

    // Denetimin gerçekten bir şey gördüğünün kanıtı.
    expect(find.text('Görünüm'), findsOneWidget);
    expect(find.text('Hesap'), findsOneWidget);
    expect(find.text('Cihazdaki verileri sil'), findsNothing);
    // Webde hatırlatma kurulamıyor; işe yaramayan ayar gösterilmez.
    expect(find.text('Bildirimler'), findsNothing);
  });

  group('sekmeden ayrılma', () {
    test('gönderilmemiş değişiklik varken uyarır, yokken uyarmaz', () async {
      final store = InMemoryStore();
      await store.init();
      final outbox = Outbox(store);

      late bool Function() shouldWarn;
      installLeaveGuard(outbox, register: (check) => shouldWarn = check);

      expect(shouldWarn(), isFalse);

      final m = Mutation(
        kind: EntityKind.note,
        entityId: 'not-1',
        op: MutationOp.upsert,
        payload: const {},
      );
      outbox.enqueue(m);
      expect(shouldWarn(), isTrue);

      outbox.ack([m.id]);
      expect(shouldWarn(), isFalse);
    });
  });
}
