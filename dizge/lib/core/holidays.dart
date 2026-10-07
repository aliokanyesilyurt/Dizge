/// Hazır milli ve dini bayramlar (G3).
///
/// Kayıt olarak saklanmıyor, hesaplanıyor: herkeste aynı, senkronlanacak bir
/// şey yok. Kullanıcı yalnız görünüp görünmeyeceğini seçiyor.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/local_store.dart';
import '../data/persistence_providers.dart';

/// Takvimde bir günün başlığına yazılan bayram ya da anma günü.
class Holiday {
  const Holiday(this.title, {this.religious = false});

  final String title;

  /// Dini bayram mı (tarihi her yıl kayıyor).
  final bool religious;
}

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
  if (fixed != null) out.add(Holiday(fixed));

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
          religious: true,
        ),
      );
    }
  }

  religious('Ramazan Bayramı', kRamazanArife, 3);
  religious('Kurban Bayramı', kKurbanArife, 4);
  return out;
}

/// Bayramların takvimde görünüp görünmeyeceği tercihinin anahtarı.
const String kHolidaysKey = 'settings.holidays';

/// Bayramlar açık mı? Varsayılan **açık** (K3).
class HolidaysController extends StateNotifier<bool> {
  HolidaysController(this._store) : super(_read(_store));

  final LocalStore _store;

  static bool _read(LocalStore store) {
    try {
      return store.readString(kHolidaysKey) != 'off';
    } catch (_) {
      return true;
    }
  }

  Future<void> set(bool on) async {
    if (on == state) return;
    state = on;
    await _store.writeString(kHolidaysKey, on ? 'on' : 'off');
  }
}

final holidaysEnabledProvider = StateNotifierProvider<HolidaysController, bool>(
  (ref) => HolidaysController(ref.watch(localStoreProvider)),
);
