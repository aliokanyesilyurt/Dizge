/// Hazır milli ve dini bayramlar (G3).
///
/// Kayıt olarak saklanmıyor, hesaplanıyor: herkeste aynı, senkronlanacak bir
/// şey yok. Kullanıcı yalnız görünüp görünmeyeceğini seçiyor.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/local_store.dart';
import '../data/persistence_providers.dart';
import 'account_settings.dart';

/// Takvimde bir günün başlığına yazılan bayram ya da anma günü.
class Holiday {
  const Holiday(
    this.title, {
    required this.key,
    this.religious = false,
    this.national = false,
  });

  final String title;

  /// Tek tek gizlemek için kimlik: bayramın adı (gün eki olmadan). Arife ile
  /// bayram günleri aynı anahtarı taşır, birlikte açılıp kapanır.
  final String key;

  /// Dini bayram mı (tarihi her yıl kayıyor).
  final bool religious;

  /// Milli bayram mı ([kNationalHolidays]). Haftalık ızgarada diğer resmî
  /// tatillerden ayrı renge boyanır.
  final bool national;
}

/// Milli bayramlar; geri kalan sabit günler ve dini bayramlar resmî tatil.
const Set<String> kNationalHolidays = {
  'Ulusal Egemenlik ve Çocuk Bayramı',
  "Atatürk'ü Anma, Gençlik ve Spor Bayramı",
  'Zafer Bayramı',
  'Cumhuriyet Bayramı',
};

/// Sabit tarihli resmî günler: (ay, gün) → ad.
const Map<(int, int), String> kFixedHolidays = {
  (1, 1): 'Yılbaşı',
  (4, 23): 'Ulusal Egemenlik ve Çocuk Bayramı',
  (5, 1): 'Emek ve Dayanışma Günü',
  (5, 19): 'Atatürk\'ü Anma, Gençlik ve Spor Bayramı',
  (7, 15): 'Demokrasi ve Millî Birlik Günü',
  (8, 30): 'Zafer Bayramı',
  (10, 29): 'Cumhuriyet Bayramı',
};

/// Ramazan Bayramı **arifeleri**. Bayram arifeden sonraki üç gün.
///
/// Kaynak: Diyanet, vakithesaplama.diyanet.gov.tr "Dini Günler" listeleri
/// (7 Ekim 2026'da okundu). 2033'te iki Ramazan Bayramı var: hicrî yıl
/// miladîden 11 gün kısa. Tablo 2035'te bitiyor; sonrası eklenmeli.
final List<DateTime> kRamazanArife = [
  DateTime(2026, 3, 19),
  DateTime(2027, 3, 8),
  DateTime(2028, 2, 25),
  DateTime(2029, 2, 13),
  DateTime(2030, 2, 3),
  DateTime(2031, 1, 23),
  DateTime(2032, 1, 13),
  DateTime(2033, 1, 1),
  DateTime(2033, 12, 22),
  DateTime(2034, 12, 11),
  DateTime(2035, 11, 30),
];

/// Kurban Bayramı arifeleri. Bayram arifeden sonraki dört gün. Kaynak aynı.
final List<DateTime> kKurbanArife = [
  DateTime(2026, 5, 26),
  DateTime(2027, 5, 15),
  DateTime(2028, 5, 4),
  DateTime(2029, 4, 23),
  DateTime(2030, 4, 12),
  DateTime(2031, 4, 1),
  DateTime(2032, 3, 21),
  DateTime(2033, 3, 10),
  DateTime(2034, 2, 28),
  DateTime(2035, 2, 17),
];

/// Verilen günün bayramları. Çoğu gün boş liste.
///
/// Arife bayramın parçası olarak yazılır: "Ramazan Bayramı · Arife" (K4).
List<Holiday> holidaysOn(DateTime day) {
  final d = DateTime(day.year, day.month, day.day);
  final out = <Holiday>[];
  final fixed = kFixedHolidays[(d.month, d.day)];
  if (fixed != null) {
    out.add(
      Holiday(fixed, key: fixed, national: kNationalHolidays.contains(fixed)),
    );
  }

  void religious(String name, List<DateTime> arifes, int days) {
    for (final arife in arifes) {
      // Gün farkını takvim günüyle say: saat değişimi olan günde
      // `difference` 23 saat dönebilir.
      final diff = DateTime.utc(
        d.year,
        d.month,
        d.day,
      ).difference(DateTime.utc(arife.year, arife.month, arife.day)).inDays;
      if (diff < 0 || diff > days) continue;
      out.add(
        Holiday(
          diff == 0 ? '$name · Arife' : '$name · $diff. gün',
          key: name,
          religious: true,
        ),
      );
    }
  }

  religious('Ramazan Bayramı', kRamazanArife, 3);
  religious('Kurban Bayramı', kKurbanArife, 4);
  return out;
}

/// Ayarlar sayfasında tek tek listelenen bayramlar ([Holiday.key]).
const List<String> kHolidayKeys = [
  'Yılbaşı',
  'Ulusal Egemenlik ve Çocuk Bayramı',
  'Emek ve Dayanışma Günü',
  "Atatürk'ü Anma, Gençlik ve Spor Bayramı",
  'Demokrasi ve Millî Birlik Günü',
  'Zafer Bayramı',
  'Cumhuriyet Bayramı',
  'Ramazan Bayramı',
  'Kurban Bayramı',
];

/// Bayram tercihinin anahtarı.
const String kHolidaysKey = 'settings.holidays';

/// Bayram tercihi: hepsi açık/kapalı + tek tek gizlenenler.
class HolidayPrefs {
  const HolidayPrefs({this.enabled = true, this.hidden = const {}});

  /// Varsayılan **açık** (K3).
  final bool enabled;

  /// Gizlenen bayramların [Holiday.key]'leri.
  final Set<String> hidden;

  bool shows(Holiday h) => enabled && !hidden.contains(h.key);

  /// Eski kayıt düz 'on'/'off' idi; ikisi de okunuyor.
  static HolidayPrefs decode(String? raw) {
    if (raw == null || raw == 'on') return const HolidayPrefs();
    if (raw == 'off') return const HolidayPrefs(enabled: false);
    final parts = raw.split('|');
    return HolidayPrefs(
      enabled: parts.first != 'off',
      hidden: {
        for (final k in parts.skip(1))
          if (k.isNotEmpty) k,
      },
    );
  }

  String encode() => [enabled ? 'on' : 'off', ...hidden].join('|');
}

class HolidaysController extends StateNotifier<HolidayPrefs> {
  HolidaysController(this._store, {this.onChanged}) : super(_read(_store));

  final LocalStore _store;

  /// Yerel yazmadan sonra çağrılır; ayarı hesaba taşır (A1).
  final VoidCallback? onChanged;

  /// Değer başka yerden (hesaptan) diske yazıldı: yeniden oku.
  void reload() => state = _read(_store);

  static HolidayPrefs _read(LocalStore store) {
    try {
      return HolidayPrefs.decode(store.readString(kHolidaysKey));
    } catch (_) {
      return const HolidayPrefs();
    }
  }

  Future<void> set(bool on) =>
      _write(HolidayPrefs(enabled: on, hidden: state.hidden));

  /// Tek bir bayramı gösterir ya da gizler.
  Future<void> toggle(String key, bool show) {
    final hidden = {...state.hidden};
    show ? hidden.remove(key) : hidden.add(key);
    return _write(HolidayPrefs(enabled: state.enabled, hidden: hidden));
  }

  Future<void> _write(HolidayPrefs next) async {
    state = next;
    await _store.writeString(kHolidaysKey, next.encode());
    onChanged?.call();
  }
}

final holidaysProvider =
    StateNotifierProvider<HolidaysController, HolidayPrefs>(
      (ref) => HolidaysController(
        ref.watch(localStoreProvider),
        onChanged: pushSetting(ref, SyncedSetting.holidays),
      ),
    );
