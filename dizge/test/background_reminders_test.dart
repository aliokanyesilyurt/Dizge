import 'dart:convert';

import 'package:dizge/core/auth_service.dart';
import 'package:dizge/core/background_reminders.dart';
import 'package:dizge/core/reminders.dart';
import 'package:dizge/data/app_store.dart';
import 'package:dizge/data/local_store.dart';
import 'package:dizge/data/persistence_providers.dart';
import 'package:dizge/models/task.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Plan B — uygulama kapalıyken telefonun hatırlatmaları sunucudan tazelemesi.
void main() {
  setUp(TaskRepository.all.clear);

  // Pazartesi 09:00.
  final now = DateTime(2026, 9, 14, 9);
  final today = Task.dayKey(now);
  const me = 'kullanici-1';

  Map<String, dynamic> task(String title, double hour, {String? owner}) =>
      Task(
          title: title,
          color: Colors.blue,
          date: today,
          startHour: hour,
        ).toJson()
        ..['groupId'] = owner == null ? null : 'grup-1'
        ..['ownerId'] = owner ?? me;

  Map<String, dynamic> server(
    List<Map<String, dynamic>> tasks, {
    ReminderSettings settings = const ReminderSettings(leadMinutes: 0),
    String user = me,
  }) => {
    'user_id': user,
    'tasks': tasks,
    // Hesapta JSON metni olarak duruyor (A1).
    'settings': {'reminders': jsonEncode(settings.toJson())},
  };

  const creds = DeviceCredentials(
    id: '00000000-0000-4000-8000-000000000000',
    secret: 'gizli-gizli-gizli-gizli-gizli-gizli',
    userId: me,
  );

  group('planFromServerData', () {
    test('sunucudaki işlerden ve hesaptaki ayardan plan', () {
      final plan = planFromServerData(
        server([task('Toplantı', 14), task('Spor', 18)]),
        now: now,
      );
      expect(plan.map((r) => r.title), ['Toplantı', 'Spor']);
      expect(plan.first.at, today.add(const Duration(hours: 14)));
    });

    test('hesapta hatırlatma kapalıysa plan boş', () {
      final plan = planFromServerData(
        server([
          task('Toplantı', 14),
        ], settings: const ReminderSettings(enabled: false)),
        now: now,
      );
      expect(plan, isEmpty);
    });

    test('ayar yoksa varsayılan (10 dk önce)', () {
      final plan = planFromServerData({
        'user_id': me,
        'tasks': [task('Toplantı', 14)],
        'settings': <String, dynamic>{},
      }, now: now);
      expect(plan.single.at, today.add(const Duration(hours: 13, minutes: 50)));
    });

    test('başkasının grup işi hatırlatılmaz, okunamayan kayıt atlanır', () {
      final data = server([
        task('Benim', 14),
        task('Arkadaşın', 15, owner: 'kullanici-2'),
      ]);
      data['tasks'] = [...data['tasks'] as List, 'bozuk', 42];
      final plan = planFromServerData(data, now: now);
      expect(plan.map((r) => r.title), ['Benim']);
    });
  });

  group('refreshRemindersInBackground', () {
    late MemoryDeviceVault vault;
    late NoopReminderGateway gateway;

    setUp(() {
      vault = MemoryDeviceVault()..credentials = creds;
      gateway = NoopReminderGateway();
    });

    Future<bool> run(
      Future<Map<String, dynamic>> Function(DeviceCredentials) fetch,
    ) => refreshRemindersInBackground(
      vault: vault,
      fetch: fetch,
      gateway: gateway,
      clock: () => now,
    );

    test('bilgisayarda taşınan iş telefonda yeni saatinde kurulur', () async {
      // Telefonun eski planı: 14:00.
      await gateway.replaceAll(
        planFromServerData(server([task('Toplantı', 14)]), now: now),
      );
      // Bilgisayarda 16:00'ya alındı; sunucu artık onu söylüyor.
      final ok = await run((_) async => server([task('Toplantı', 16)]));

      expect(ok, isTrue);
      expect(gateway.scheduled.single.at, today.add(const Duration(hours: 16)));
    });

    test('bilgisayarda silinen iş telefonda da düşer', () async {
      await gateway.replaceAll(
        planFromServerData(server([task('Toplantı', 14)]), now: now),
      );
      await run((_) async => server([]));
      expect(gateway.scheduled, isEmpty);
    });

    test('cihaz kayıtlı değilse hiçbir şeye dokunmaz', () async {
      vault.credentials = null;
      var asked = false;
      final ok = await run((_) async {
        asked = true;
        return server([]);
      });
      expect(ok, isTrue);
      expect(asked, isFalse);
      expect(gateway.replaceCalls, 0);
    });

    test('telefonda gönderilmemiş değişiklik varken planı ezmez', () async {
      vault.pending = true;
      await run((_) async => server([]));
      expect(gateway.replaceCalls, 0);
    });

    test('ağ hatasında eski plan kalır, yeniden denenir', () async {
      final ok = await run((_) async => throw Exception('ağ yok'));
      expect(ok, isFalse);
      expect(gateway.replaceCalls, 0);
    });

    test('sunucu cihazı tanımazsa kayıt silinir', () async {
      final ok = await run((_) async => throw const DeviceUnknownException());
      expect(ok, isTrue);
      expect(vault.credentials, isNull);
      expect(gateway.replaceCalls, 0);
    });

    test('cevap başka hesabınsa plana dokunmaz', () async {
      await run((_) async => server([task('Toplantı', 14)], user: 'baska'));
      expect(gateway.replaceCalls, 0);
    });
  });

  group('BackgroundReminderRegistrar', () {
    late MemoryDeviceVault vault;
    late _FakeRegistry registry;
    late _FakeScheduler scheduler;
    late BackgroundReminderRegistrar registrar;

    setUp(() {
      vault = MemoryDeviceVault();
      registry = _FakeRegistry();
      scheduler = _FakeScheduler();
      registrar = BackgroundReminderRegistrar(
        vault: vault,
        registry: registry,
        scheduler: scheduler,
      );
    });

    const user = AuthUser(id: me, email: 'a@b.c');

    test('girişte cihazı kaydeder ve işi kurar', () async {
      await registrar.onUser(user);
      expect(registry.registered, hasLength(1));
      expect(vault.credentials?.userId, me);
      expect(vault.credentials?.id, registry.registered.single.id);
      expect(scheduler.scheduled, 1);
    });

    test('aynı kullanıcı yeniden açınca ikinci kez kaydolmaz', () async {
      await registrar.onUser(user);
      await registrar.onUser(user);
      expect(registry.registered, hasLength(1));
      expect(scheduler.scheduled, 2);
    });

    test('sunucu kaydı başarısızsa (göç yok) iş kurulmaz', () async {
      registry.fail = true;
      await registrar.onUser(user);
      expect(vault.credentials, isNull);
      expect(scheduler.scheduled, 0);
    });

    test('çıkışta iş sökülür, sır silinir', () async {
      await registrar.onUser(user);
      await registrar.onUser(null);
      expect(scheduler.cancelled, 1);
      expect(vault.credentials, isNull);
    });

    test('hesap değişince yeni kimlik', () async {
      await registrar.onUser(user);
      final first = vault.credentials!.id;
      await registrar.onUser(const AuthUser(id: 'kullanici-2', email: 'x@y.z'));
      expect(vault.credentials!.userId, 'kullanici-2');
      expect(vault.credentials!.id, isNot(first));
    });
  });

  group('DeviceCredentials', () {
    test('kimlik uuid v4, sır en az 32 karakter', () {
      final c = DeviceCredentials.generate(me);
      expect(
        c.id,
        matches(
          RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
          ),
        ),
      );
      expect(c.secret.length, greaterThanOrEqualTo(32));
      expect(DeviceCredentials.generate(me).secret, isNot(c.secret));
    });

    test('depoya yazılıp geri okunur; bozuk kayıt null', () {
      final back = DeviceCredentials.tryParse(creds.encode());
      expect(back?.id, creds.id);
      expect(back?.secret, creds.secret);
      expect(back?.userId, me);
      expect(DeviceCredentials.tryParse('{bozuk'), isNull);
      expect(DeviceCredentials.tryParse('{"id": 3}'), isNull);
      expect(DeviceCredentials.tryParse(null), isNull);
    });
  });

  group('B4 — saatlik tur', () {
    test('uygulama arka plandayken planı yeniden yazmaz', () {
      fakeAsync((async) {
        final gateway = NoopReminderGateway();
        final c = ProviderContainer(
          overrides: [
            localStoreProvider.overrideWithValue(InMemoryStore()),
            reminderGatewayProvider.overrideWithValue(gateway),
          ],
        );
        var foreground = true;
        final scheduler = ReminderScheduler(
          _RefProbe.of(c),
          clock: () => now,
          isForeground: () => foreground,
        )..start();
        async.elapse(const Duration(seconds: 3));
        final baseline = gateway.replaceCalls;

        foreground = false;
        scheduler.hourlyTick();
        async.elapse(const Duration(seconds: 3));
        expect(gateway.replaceCalls, baseline, reason: 'arka planda tur yok');

        foreground = true;
        scheduler.hourlyTick();
        async.elapse(const Duration(seconds: 3));
        expect(gateway.replaceCalls, baseline + 1);

        // Depo değişikliği (ör. senkronla gelen) arka planda da planı kurar:
        // o veri taze.
        foreground = false;
        c
            .read(appStoreProvider)
            .addTask(
              Task(
                title: 'Yeni',
                color: Colors.blue,
                date: today,
                startHour: 15,
              ),
            );
        async.elapse(const Duration(seconds: 3));
        expect(gateway.replaceCalls, baseline + 2);

        scheduler.dispose();
        c.dispose();
      });
    });
  });
}

class _FakeRegistry implements DeviceRegistry {
  final registered = <DeviceCredentials>[];
  bool fail = false;

  @override
  Future<void> register(DeviceCredentials c) async {
    if (fail) throw Exception('42883: cihaz_kaydet yok');
    registered.add(c);
  }
}

class _FakeScheduler implements BackgroundRefreshScheduler {
  int scheduled = 0;
  int cancelled = 0;

  @override
  Future<void> schedule() async => scheduled++;

  @override
  Future<void> cancel() async => cancelled++;
}

class _RefProbe {
  static final _provider = Provider<Ref>((ref) => ref);
  static Ref of(ProviderContainer c) => c.read(_provider);
}
