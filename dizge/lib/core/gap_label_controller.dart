import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/local_store.dart';
import '../data/persistence_providers.dart';
import 'account_settings.dart';

/// "Arayı yaz" tercihinin anahtarı (İşi böl planı).
const String kGapLabelKey = 'settings.gapLabel';

/// Bölünmüş işin boşluğunda "Ara · 1 sa" yazısı çıksın mı?
///
/// **Varsayılan kapalı** (16 Ekim kararı): ilk kurulumda boşluk yalnız kesik
/// çizgiyle görünür. Her ara bir mola değil — dersin öğle arasına "Mola"
/// yazmak yanlış bir şey söylerdi; yazısız çizgi hiçbir şey iddia etmiyor.
///
/// [GridDensityController] deseni: tercih ilk karede gerekli, veriyle birlikte
/// yüklenseydi ızgara önce yazısız çizilip sonra zıplardı.
class GapLabelController extends StateNotifier<bool> {
  GapLabelController(this._store, {this.onChanged}) : super(_read(_store));

  final LocalStore _store;

  /// Yerel yazmadan sonra çağrılır; ayarı hesaba taşır (A1).
  final VoidCallback? onChanged;

  /// Değer başka yerden (hesaptan) diske yazıldı: yeniden oku.
  void reload() => state = _read(_store);

  static bool _read(LocalStore store) {
    try {
      return store.readString(kGapLabelKey) == 'on';
    } catch (_) {
      return false;
    }
  }

  Future<void> set(bool on) async {
    if (on == state) return;
    state = on;
    await _store.writeString(kGapLabelKey, on ? 'on' : 'off');
    onChanged?.call();
  }
}

final gapLabelProvider = StateNotifierProvider<GapLabelController, bool>(
  (ref) => GapLabelController(
    ref.watch(localStoreProvider),
    onChanged: pushSetting(ref, SyncedSetting.gapLabel),
  ),
);
