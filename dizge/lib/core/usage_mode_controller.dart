import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/local_store.dart';
import '../data/persistence_providers.dart';
import 'account_settings.dart';

/// Kullanım modu tercihinin saklandığı anahtar. Tema tercihi gibi, kullanıcı
/// verisiyle aynı şifreli kutuda durur.
const String kUsageModeKey = 'settings.usageMode';

/// Görev yazmanın hangi yoldan gideceği.
///
/// Bu bir "tema" değil, bir **giriş yöntemi** tercihi: uygulamanın hangi
/// parçalarının görüneceğini değil, yeni bir iş eklerken önce neyin açılacağını
/// belirler. Ekranların hiçbiri kaybolmaz.
enum UsageMode {
  /// Bugünkü davranış: klavye. Ajanda sekmesi görünmez.
  klasik('Klasik', 'Klavyeyle yaz, bugünkü gibi'),

  /// Kalem modu (kalem planı Karar Kb): uygulamanın tamamı yazılabilir.
  /// Takvime, havuza, listeye yazılan okunur ve yazıldığı yere yerleşir.
  /// Ad saklanan değerde `ajanda` olarak kalır: eski seçim kaybolmasın.
  ajanda('Kalem', 'Ekrana yaz, yerine yerleşsin'),

  /// İkisi de erişilebilir; kullanıcı her seferinde seçer.
  karma('Karma', 'İkisi de elinin altında');

  const UsageMode(this.label, this.description);

  final String label;
  final String description;

  /// Ajanda yüzeyi bu modda erişilebilir mi.
  bool get showsAgenda => this != UsageMode.klasik;

  /// Yeni iş eklerken **önce** ajanda mı açılır.
  ///
  /// Artık hiçbir modda: Kalem modunda hızlı ekleme sheet'i açılır ve
  /// başlığına kalemle yazılır (Karar Kb, "+" boş bir yazma alanı açar).
  /// Ajanda yaprağı kenar çubuğundan açılan yedek yaprak olarak kalır.
  bool get opensAgendaFirst => false;
}

/// Kullanım modu tercihini tutar ve **anında** diske yazar.
///
/// Neden ayrı bir controller — [ThemeModeController] ile aynı gerekçe: bu
/// tercih uygulamanın ilk karesinde gerekli (kenar çubuğunda ajanda sekmesinin
/// olup olmadığını belirliyor). Store'un anlık görüntüsüne koysaydık tercih
/// yalnızca veriyle birlikte yüklenir, değişiklik de debounce penceresi
/// dolana kadar diske inmezdi.
class UsageModeController extends StateNotifier<UsageMode> {
  UsageModeController(this._store, {this.onChanged}) : super(_read(_store));

  final LocalStore _store;

  /// Yerel yazmadan sonra çağrılır; ayarı hesaba taşır (A1).
  final VoidCallback? onChanged;

  /// Değer başka yerden (hesaptan) diske yazıldı: yeniden oku.
  void reload() => state = _read(_store);

  static UsageMode _read(LocalStore store) {
    // Depo henüz açılmamışsa (ya da bozuksa) varsayılana düş.
    try {
      return decode(store.readString(kUsageModeKey));
    } catch (_) {
      return UsageMode.karma;
    }
  }

  /// Varsayılanın **karma** olması bilinçli: mevcut kullanıcının alışkanlığı
  /// bozulmaz (klavye hâlâ orada), yeni yol da keşfedilebilir kalır. Tanınmayan
  /// bir değer de buraya düşer — ileride bir mod kaldırılırsa kimse kilitli
  /// kalmaz.
  static UsageMode decode(String? raw) =>
      UsageMode.values.where((m) => m.name == raw).firstOrNull ??
      UsageMode.karma;

  static String encode(UsageMode mode) => mode.name;

  Future<void> set(UsageMode mode) async {
    if (mode == state) return;
    state = mode;
    await _store.writeString(kUsageModeKey, encode(mode));
    onChanged?.call();
  }
}

final usageModeProvider = StateNotifierProvider<UsageModeController, UsageMode>(
  (ref) => UsageModeController(
    ref.watch(localStoreProvider),
    onChanged: pushSetting(ref, SyncedSetting.usageMode),
  ),
);
