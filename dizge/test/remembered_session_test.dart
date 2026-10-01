/// Webde oturum tarayıcıda süreli saklanır (beni-hatirla-plani.md H1).
library;

import 'dart:convert';

import 'package:dizge/core/browser.dart';
import 'package:dizge/data/remembered_session.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DateTime now;
  late RememberedSessionStorage storage;

  setUp(() {
    localRemove(RememberedSessionStorage.sessionKey);
    localRemove(RememberedSessionStorage.rememberKey);
    now = DateTime(2026, 10, 1, 9);
    storage = RememberedSessionStorage(clock: () => now);
  });

  test('ilk açılışta oturum da kutu da yok', () async {
    expect(await storage.hasAccessToken(), isFalse);
    expect(await storage.accessToken(), isNull);
    expect(RememberedSessionStorage.remember, isFalse);
  });

  test('işaretsiz: 11 saat sonra oturum var, 13 saat sonra yok', () async {
    await storage.persistSession('jeton');

    now = now.add(const Duration(hours: 11));
    expect(await storage.hasAccessToken(), isTrue);
    expect(await storage.accessToken(), 'jeton');

    // Okumak süreyi uzatmaz; uzatan yazma ve sayfadan ayrılma.
    now = now.add(const Duration(hours: 2));
    expect(await storage.hasAccessToken(), isFalse);
    expect(await storage.accessToken(), isNull);
    expect(localGet(RememberedSessionStorage.sessionKey), isNull);
  });

  test(
    'işaretli: 71 saat sonra var, 73 saat sonra yok ve kutu boşalır',
    () async {
      RememberedSessionStorage.remember = true;
      await storage.persistSession('jeton');

      now = now.add(const Duration(hours: 71));
      expect(await storage.accessToken(), 'jeton');

      now = now.add(const Duration(hours: 2));
      expect(await storage.accessToken(), isNull);
      expect(RememberedSessionStorage.remember, isFalse);
    },
  );

  test('jeton yenilenince süre baştan sayılır', () async {
    await storage.persistSession('eski');
    now = now.add(const Duration(hours: 10));
    await storage.persistSession('yeni');
    now = now.add(const Duration(hours: 10));
    expect(await storage.accessToken(), 'yeni');
  });

  test('sayfadan ayrılınca süre baştan sayılır', () async {
    await storage.persistSession('jeton');
    now = now.add(const Duration(hours: 10));
    storage.touch();
    now = now.add(const Duration(hours: 10));
    expect(await storage.accessToken(), 'jeton');
  });

  test('oturum yokken sayfadan ayrılmak bir şey yazmaz', () {
    storage.touch();
    expect(localGet(RememberedSessionStorage.sessionKey), isNull);
  });

  test('çıkış oturumu siler, kutu seçimine dokunmaz', () async {
    RememberedSessionStorage.remember = true;
    await storage.persistSession('jeton');
    await storage.removePersistedSession();
    expect(await storage.accessToken(), isNull);
    expect(RememberedSessionStorage.remember, isTrue);
  });

  test('bozuk kayıt çökertmez, silinir', () async {
    localSet(RememberedSessionStorage.sessionKey, '{bozuk');
    expect(await storage.accessToken(), isNull);
    localSet(
      RememberedSessionStorage.sessionKey,
      jsonEncode({'session': 5, 'seenAt': 'dün'}),
    );
    expect(await storage.hasAccessToken(), isFalse);
    expect(localGet(RememberedSessionStorage.sessionKey), isNull);
  });

  test(
    'ileri tarihli kayıt (saat geri alınmış) yine geçerli sayılır',
    () async {
      await storage.persistSession('jeton');
      now = now.subtract(const Duration(hours: 1));
      expect(await storage.accessToken(), 'jeton');
    },
  );
}
