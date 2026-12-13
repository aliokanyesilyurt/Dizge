/// [background_reminders.dart]'ın Android parçaları: güvenli depo, sunucu
/// kaydı, WorkManager ve arka plan isolate'inin giriş noktası.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import 'package:workmanager/workmanager.dart';

import '../core/app_config.dart';
import '../core/background_reminders.dart';
import 'local_notifications_gateway.dart';

/// WorkManager'daki işin adı. Değişirse eski ad kayıtlı kalır ve iki iş
/// birden koşar — sabit kalmalı.
const String kReminderRefreshTask = 'dizge-hatirlatma-tazele';

const String _credentialsKey = 'dizge_cihaz_v1';
const String _pendingKey = 'dizge_bekleyen_gonderim';

class SecureDeviceVault implements DeviceVault {
  SecureDeviceVault({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  /// Son yazılan bayrak: kuyruk her değiştiğinde aynı değeri yeniden yazmasın.
  bool? _lastPending;

  @override
  Future<DeviceCredentials?> read() async =>
      DeviceCredentials.tryParse(await _storage.read(key: _credentialsKey));

  @override
  Future<void> write(DeviceCredentials c) =>
      _storage.write(key: _credentialsKey, value: c.encode());

  @override
  Future<void> clear() => _storage.delete(key: _credentialsKey);

  @override
  Future<bool> hasPendingChanges() async =>
      await _storage.read(key: _pendingKey) == '1';

  @override
  Future<void> setPendingChanges(bool pending) async {
    if (_lastPending == pending) return;
    _lastPending = pending;
    await _storage.write(key: _pendingKey, value: pending ? '1' : '0');
  }
}

class SupabaseDeviceRegistry implements DeviceRegistry {
  @override
  Future<void> register(DeviceCredentials c) async {
    await sb.Supabase.instance.client.rpc(
      'cihaz_kaydet',
      params: {'p_id': c.id, 'p_secret': c.secret, 'p_platform': 'android'},
    );
  }
}

class WorkmanagerRefreshScheduler implements BackgroundRefreshScheduler {
  @override
  Future<void> schedule() => Workmanager().registerPeriodicTask(
    kReminderRefreshTask,
    kReminderRefreshTask,
    frequency: kBackgroundRefreshEvery,
    constraints: Constraints(networkType: NetworkType.connected),
    // `update`: aralık değişirse kayıtlı iş de değişsin (`keep` eskisini
    // tutardı); bekleyen işin sırası korunur.
    existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
  );

  @override
  Future<void> cancel() =>
      Workmanager().cancelByUniqueName(kReminderRefreshTask);
}

/// Sunucudan arka plan turunun verisi — **oturumsuz** bir istemciyle.
///
/// `Supabase.instance` değil: o, uygulamanın kayıtlı oturumunu açar ve jetonu
/// yenileyebilir (bkz. [background_reminders.dart] başı). Buradaki istemcinin
/// oturumu yok, kimliği cihaz sırrı.
Future<Map<String, dynamic>> fetchReminderData(DeviceCredentials c) async {
  final client = sb.SupabaseClient(
    AppConfig.supabaseUrl,
    AppConfig.supabaseKey,
    authOptions: const sb.AuthClientOptions(autoRefreshToken: false),
  );
  try {
    final data = await client
        .rpc('hatirlatma_verisi', params: {'p_id': c.id, 'p_secret': c.secret})
        .timeout(const Duration(seconds: 20));
    return (data as Map).cast<String, dynamic>();
  } on sb.PostgrestException catch (e) {
    if (e.code == '28000') throw const DeviceUnknownException();
    rethrow;
  } finally {
    await client.dispose();
  }
}

/// Arka plan isolate'inin giriş noktası (WorkManager çağırır).
@pragma('vm:entry-point')
void reminderRefreshDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    if (task != kReminderRefreshTask) return true;
    try {
      return await refreshRemindersInBackground(
        vault: SecureDeviceVault(),
        fetch: fetchReminderData,
        gateway: LocalNotificationsGateway(),
      );
    } catch (e) {
      debugPrint('Arka plan hatırlatma turu: $e');
      return false;
    }
  });
}

/// Uygulama açılışında bir kez: WorkManager'a giriş noktasını tanıtır.
Future<void> initBackgroundRefresh() =>
    Workmanager().initialize(reminderRefreshDispatcher);
