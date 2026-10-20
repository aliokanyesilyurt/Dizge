/// Haftalık ızgaranın sürükleme ve yeniden boyutlandırma durumu.
///
/// Ekranda hiçbir şey çizmez; `WeekTimeGrid` state'inin elinde tuttuğu iki
/// küçük veri kabıdır. Kendi dosyasında duruyorlar ki ızgaranın yerleşim
/// kodunu okurken araya girmesinler.
library;

import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../../models/task.dart';

/// Sürükleme sırasında taşınan bloğun geçici durumu.
class DragState {
  DragState({
    required this.task,
    required this.sourceDayIndex,
    required this.grabDy,
    required this.dayIndex,
    required this.startHour,
  });

  final Task task;
  final int sourceDayIndex;

  /// Parmağın blok içindeki dikey konumu — blok parmağın altından kaymasın.
  final double grabDy;

  int dayIndex;
  double startHour;

  /// Parmağın en son bulunduğu küresel nokta. Bırakma anında "ızgaranın
  /// içinde mi, havuzun üstünde mi" sorusunu cevaplayan tek bilgi;
  /// `LongPressEndDetails` bunu güvenilir biçimde vermiyor.
  Offset lastGlobal = Offset.zero;

  /// Havuzun üstünde mi (görsel geri bildirim ve bırakma kararı için).
  bool overPool = false;
}

/// Alt kenardan süre değiştirme durumu.
class ResizeState {
  ResizeState({required this.task, required this.duration})
    : startDuration = duration;

  final Task task;

  /// Çekmenin başladığı andaki süre. Yuvarlama bunun üstüne eklenen
  /// **toplam** harekete uygulanıyor, tek tek olaylara değil.
  final double startDuration;

  /// Çekme başından beri biriken ham dikey hareket (piksel).
  ///
  /// Neden birikiyor: fare her olayda 1–5 px ilerliyor. Her adım ayrı ayrı
  /// 15 dakikaya yuvarlandığında 3 px (≈3 dk) sıfıra iniyor ve yavaş çekilen
  /// tutamak süreyi hiç değiştirmiyordu.
  double accumulatedDy = 0;

  double duration;
}

/// Sayfalar arasında taşınan sürükleme (kenar planı K1).
///
/// Izgara bir sayfanın içinde yaşıyor ve sayfa çevrilince atılıyor; tutulan
/// sürükleme onunla kopardı. Sürüklemenin özü bu yüzden ekranda durur: hangi
/// iş, nereden tutuldu, parmak nerede, nereye düşecek. Kenarda beklenip sayfa
/// çevrildiğinde [carried] olur; o andan sonra hayaleti parmağın altındaki
/// sayfanın ızgarası çizer, bırakmayı ekran yapar. Sayfa çevrilmeyen
/// sürüklemede ızgara eskisi gibi kendi işini kendisi bitirir.
class DragCarry extends ChangeNotifier {
  Task? task;

  /// Tutulduğu gün ve saat — yerinde bırakılırsa hiçbir şey olmasın diye.
  DateTime? sourceDay;
  double sourceHour = 0;

  /// [DragState.grabDy] ile aynı: blok parmağın altından kaymasın.
  double grabDy = 0;

  /// Parmağın son küresel konumu.
  Offset global = Offset.zero;

  /// Sayfa en az bir kez çevrildi mi.
  bool carried = false;

  /// Parmak havuzun üstünde mi.
  bool overPool = false;

  /// Parmağın altındaki ızgaranın hesapladığı hedef.
  DateTime? day;
  double? hour;

  bool get active => task != null;

  void begin({
    required Task task,
    required DateTime sourceDay,
    required double sourceHour,
    required double grabDy,
    required Offset global,
  }) {
    this.task = task;
    this.sourceDay = sourceDay;
    this.sourceHour = sourceHour;
    this.grabDy = grabDy;
    this.global = global;
    carried = false;
    overPool = false;
    day = null;
    hour = null;
  }

  /// Parmak kıpırdadı. Sayfa çevrilmediyse kimseyi uyandırmaz: o sürüklemeyi
  /// ızgara kendi jestinden zaten izliyor.
  void move(Offset position) {
    global = position;
    if (carried) notifyListeners();
  }

  /// Sayfa çevrildi: sürükleme artık ekranın.
  void carry() {
    carried = true;
    notifyListeners();
  }

  /// Sayfa kayarken parmak durduğu hâlde altındaki gün değişiyor.
  void touch() {
    if (carried) notifyListeners();
  }

  void end() {
    if (!active) return;
    task = null;
    sourceDay = null;
    carried = false;
    overPool = false;
    day = null;
    hour = null;
    notifyListeners();
  }
}
