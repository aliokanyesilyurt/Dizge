import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/local_store.dart';
import '../data/persistence_providers.dart';
import 'account_settings.dart';

/// Havuz panelinin açık mı daraltılmış mı olduğunu saklayan anahtar.
const String kPoolPanelKey = 'settings.poolPanelOpen';

/// "Kenarda Bekleyenler" paneli açık mı?
///
/// Yoğunluk ve tema gibi kalıcı bir yerleşim tercihi — enerji filtresinden
/// farklı olarak güne bağlı değil: paneli kapatan biri onu yarın da kapalı
/// ister.
///
/// Varsayılan **kapalı**. Havuzu hiç kullanmayan birinin ekranından 240 piksel
/// götürmek, kullanan birinin bir kez tıklamasından pahalı.
class PoolPanelController extends StateNotifier<bool> {
  PoolPanelController(this._store, {this.onChanged}) : super(_read(_store));

  final LocalStore _store;

  /// Yerel yazmadan sonra çağrılır; ayarı hesaba taşır (A1).
  final VoidCallback? onChanged;

  /// Değer başka yerden (hesaptan) diske yazıldı: yeniden oku.
  void reload() => state = _read(_store);

  static bool _read(LocalStore store) {
    try {
      return store.readString(kPoolPanelKey) == 'open';
    } catch (_) {
      return false;
    }
  }

  Future<void> set(bool open) async {
    if (open == state) return;
    state = open;
    await _store.writeString(kPoolPanelKey, open ? 'open' : 'closed');
    onChanged?.call();
  }

  Future<void> toggle() => set(!state);
}

final poolPanelOpenProvider = StateNotifierProvider<PoolPanelController, bool>(
  (ref) => PoolPanelController(
    ref.watch(localStoreProvider),
    onChanged: pushSetting(ref, SyncedSetting.poolPanel),
  ),
);
