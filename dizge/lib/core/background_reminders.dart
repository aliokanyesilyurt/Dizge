/// Hatırlatmaların uygulama kapalıyken tazelenmesi (plan B1/B3).
///
/// Hatırlatmalar telefonun kendi alarmına kuruluyor ([ReminderScheduler]) ve
/// yalnız uygulama açıkken yeniden hesaplanıyordu. Bilgisayarda yapılan
/// değişiklik, telefonda uygulama açılana dek telefona ulaşmıyor; eski saat
/// çalıyordu.
///
/// Burada telefon, uygulama kapalıyken de ara ara ([kBackgroundRefreshEvery])
/// sunucudan işleri alıp planı **aynı** [planReminders] ile yeniden kuruyor.
/// Arka plan turu iki şeye bilerek dokunmuyor:
///   * **Hive** — tur ayrı bir isolate'te; uygulama da açıksa aynı kutuyu iki
///     isolate'in yazması veriyi bozar. Plan sunucudaki veriden hesaplanır.
///   * **Oturum jetonu** — turda jeton yenilenirse uygulamanın elindeki eski
///     jeton "zaten kullanıldı" sayılır ve Supabase oturumu düşürür. Onun
///     yerine cihazın kendi sırrı ([DeviceCredentials], göç 12).
library;

import 'dart:convert';
import 'dart:math';

import '../models/task.dart';
import 'auth_service.dart';
import 'reminders.dart';

/// Arka plan turunun aralığı. Android'in izin verdiği en kısa aralık 15 dk;
/// kullanıcı "çok sık olmasına gerek yok" dedi (13 Aralık). Ekran kapalıyken
/// Android turları birleştirip daha da seyrekleştirebilir.
const Duration kBackgroundRefreshEvery = Duration(minutes: 30);

/// Cihazın sunucudaki kaydı: kimlik, sır ve hangi hesaba ait olduğu.
class DeviceCredentials {
  const DeviceCredentials({
    required this.id,
    required this.secret,
    required this.userId,
  });

  /// Her girişte yeni bir çift: aynı telefonda hesap değişirse eski hesabın
  /// kaydına hiçbir şey bağlı kalmaz.
  factory DeviceCredentials.generate(String userId, {Random? random}) {
    final rng = random ?? Random.secure();
    List<int> bytes(int n) => [for (var i = 0; i < n; i++) rng.nextInt(256)];
    return DeviceCredentials(
      id: _uuidV4(bytes(16)),
      secret: base64Url.encode(bytes(32)).replaceAll('=', ''),
      userId: userId,
    );
  }

  final String id;
  final String secret;
  final String userId;

  Map<String, dynamic> toJson() => {
    'id': id,
    'secret': secret,
    'userId': userId,
  };

  /// Depoya yazılan biçim; [tryParse]'ın tersi.
  String encode() => jsonEncode(toJson());

  /// Bozuk kayıt null: cihaz yeniden kaydolur, arka plan işi çökmez.
  static DeviceCredentials? tryParse(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final j = (jsonDecode(raw) as Map).cast<String, dynamic>();
      final id = j['id'], secret = j['secret'], userId = j['userId'];
      if (id is! String || secret is! String || userId is! String) return null;
      return DeviceCredentials(id: id, secret: secret, userId: userId);
    } catch (_) {
      return null;
    }
  }

  static String _uuidV4(List<int> b) {
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    final hex = [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }
}

/// Cihaz sırrının ve "gönderilmemiş değişiklik var" bayrağının kasası.
///
/// Hive değil, ikisi de iki isolate'ten okunuyor. Android'de güvenli depo.
abstract class DeviceVault {
  Future<DeviceCredentials?> read();
  Future<void> write(DeviceCredentials credentials);
  Future<void> clear();

  /// Telefonda henüz sunucuya gitmemiş değişiklik var mı? Varken arka plan
  /// turu planı ezmez: sunucudaki veri telefonun kendisinden eski.
  Future<bool> hasPendingChanges();
  Future<void> setPendingChanges(bool pending);
}

class MemoryDeviceVault implements DeviceVault {
  DeviceCredentials? credentials;
  bool pending = false;

  @override
  Future<DeviceCredentials?> read() async => credentials;

  @override
  Future<void> write(DeviceCredentials c) async => credentials = c;

  @override
  Future<void> clear() async => credentials = null;

  @override
  Future<bool> hasPendingChanges() async => pending;

  @override
  Future<void> setPendingChanges(bool value) async => pending = value;
}

/// Cihazı hesaba kaydeden sunucu çağrısı (`cihaz_kaydet`, oturumlu).
abstract class DeviceRegistry {
  Future<void> register(DeviceCredentials credentials);
}

/// Platformun periyodik işi (Android'de WorkManager).
abstract class BackgroundRefreshScheduler {
  Future<void> schedule();
  Future<void> cancel();
}

/// Sunucu cihazı tanımadı (kayıt silinmiş): kasa temizlenir, uygulama bir
/// sonraki açılışta yeniden kaydeder.
class DeviceUnknownException implements Exception {
  const DeviceUnknownException();
}

/// `hatirlatma_verisi` cevabından plan — arka plan turunun saf çekirdeği.
///
/// Cevap: `{user_id, tasks: [payload…], settings: {reminders: "<json>"}}`.
/// Okunamayan tek bir iş bütün planı düşürmez, atlanır.
List<Reminder> planFromServerData(
  Map<String, dynamic> data, {
  required DateTime now,
}) {
  final tasks = <Task>[];
  for (final raw in (data['tasks'] as List?) ?? const []) {
    if (raw is! Map) continue;
    try {
      tasks.add(Task.fromJson(raw.cast<String, dynamic>()));
    } catch (_) {}
  }
  return planReminders(
    tasks,
    now: now,
    settings: _settingsFrom(data['settings']),
    myId: data['user_id'] as String?,
  );
}

/// Hesaptaki ayar `reminders` anahtarında, JSON metni olarak (A1).
ReminderSettings _settingsFrom(Object? settings) {
  if (settings is! Map) return const ReminderSettings();
  final raw = settings['reminders'];
  try {
    if (raw is String && raw.isNotEmpty) {
      return ReminderSettings.fromJson(
        (jsonDecode(raw) as Map).cast<String, dynamic>(),
      );
    }
    if (raw is Map) {
      return ReminderSettings.fromJson(raw.cast<String, dynamic>());
    }
  } catch (_) {}
  return const ReminderSettings();
}

/// Bir arka plan turu.
///
/// `true`: iş bitti ya da yapacak bir şey yoktu — WorkManager yeniden
/// denemesin. `false`: ağ hatası; bir sonraki turu beklemeden yeniden dener.
/// Hata olursa alarmlara **dokunulmaz**: eski plan, hiç plan olmamasından
/// iyidir.
Future<bool> refreshRemindersInBackground({
  required DeviceVault vault,
  required Future<Map<String, dynamic>> Function(DeviceCredentials) fetch,
  required ReminderGateway gateway,
  DateTime Function() clock = DateTime.now,
}) async {
  final credentials = await vault.read();
  if (credentials == null) return true;
  if (await vault.hasPendingChanges()) return true;

  final Map<String, dynamic> data;
  try {
    data = await fetch(credentials);
  } on DeviceUnknownException {
    await vault.clear();
    return true;
  } catch (_) {
    return false;
  }
  if (data['user_id'] != credentials.userId) return true;

  final plan = planFromServerData(data, now: clock());
  await gateway.init();
  await gateway.replaceAll(plan);
  return true;
}

/// Uygulamanın tarafı: oturum açıkken cihazı kaydeder ve periyodik işi kurar;
/// çıkışta söker.
///
/// Kayıt başarısızsa (göç 12 henüz çalıştırılmadı, çevrimdışı) sessiz kalır:
/// uygulama eskisi gibi yalnız açıkken hatırlatır, bir sonraki açılışta
/// yeniden dener.
class BackgroundReminderRegistrar {
  BackgroundReminderRegistrar({
    required this.vault,
    required this.registry,
    required this.scheduler,
  });

  final DeviceVault vault;
  final DeviceRegistry registry;
  final BackgroundRefreshScheduler scheduler;

  Future<void> onUser(AuthUser? user) async {
    if (user == null) {
      await scheduler.cancel();
      await vault.clear();
      return;
    }
    final saved = await vault.read();
    if (saved == null || saved.userId != user.id) {
      final fresh = DeviceCredentials.generate(user.id);
      try {
        await registry.register(fresh);
      } catch (_) {
        return;
      }
      await vault.write(fresh);
    }
    await scheduler.schedule();
  }
}
