/// Kalem modunda bir dokunuşun yazıya mı, ekrana mı gideceği (kalem planı
/// §4a, Karar Kd).
///
/// Marka sorulmaz, **giriş türüne** bakılır. Android aktif kalemleri (S Pen,
/// USI, Lenovo, Xiaomi, Huawei…) `TOOL_TYPE_STYLUS` diye bildirir, Flutter da
/// [PointerDeviceKind.stylus] verir. Pasif kalem parmak gibi görünür.
library;

import 'dart:ui' show Offset, PointerDeviceKind;

/// Cihazın yazma düzeni.
enum InkLayout {
  /// Aktif kalem görüldü: kalem yazar, parmak gezer.
  pen('Kalem yazar, parmak gezer'),

  /// Kalem yok: tek parmak yazar, iki parmak kaydırır, kısa dokunuş geçer.
  finger('Parmak yazar, iki parmak kaydırır');

  const InkLayout(this.label);

  final String label;

  /// Cihazda kalem görüldüyse kalem düzeni, görülmediyse parmak düzeni.
  static InkLayout of({required bool stylusSeen}) =>
      stylusSeen ? InkLayout.pen : InkLayout.finger;
}

/// Parmağın yazıya dönmesi için kat etmesi gereken yol (mantıksal piksel).
///
/// Kaydırmanın eşiğinden (`kTouchSlop` = 18) bilerek küçük: parmak düzeninde
/// yazı, kaydırma tanıyıcısından önce davranmalı. Bu kadarını bile kıpırdamadan
/// kalkan parmak bir dokunuştur ve ekrana geçer.
const double kInkWriteSlop = 4;

/// Kalem modunda yazı katmanının [kind] türündeki işaretçiyi **aday** olarak
/// alıp almadığı. Aday olmayan işaretçi katmana hiç uğramaz.
///
/// Fare (14 Aralık, kullanıcı: "bilgisayarda hiçbir yere yazmıyor") parmak
/// gibi davranır: kalemsiz bir bilgisayarda sürükleyerek yazar, kıpırdamadan
/// tıklamak düğmeye geçer, tekerlek kaydırır. Kalem görülmüş bir makinede
/// fare gezinir, kalem yazar.
bool inkClaims(InkLayout layout, PointerDeviceKind kind) => switch (kind) {
  PointerDeviceKind.stylus || PointerDeviceKind.invertedStylus => true,
  PointerDeviceKind.touch || PointerDeviceKind.mouse =>
    layout == InkLayout.finger,
  _ => false,
};

/// Aday işaretçi hemen mi yazar, yoksa önce kıpırdaması mı beklenir.
///
/// Yazı sürerken ([chunkOpen]: açık bir öbek var) kalem ekrana değdiği anda
/// yazar; "i"nin noktası, "ş"nin çengeli kaybolmasın. Öbek yokken kalem de
/// parmak gibi önce [kInkWriteSlop] kadar yol almalı: kıpırdamadan kalkan
/// kalem bir dokunuştur ve altındaki düğmeye geçer. Kalemle düğmeye basmak
/// da kalem modunun parçası. Parmak her zaman eşiği bekler; yoksa düğmeye
/// basmak ya da bloğu uzun basıp taşımak imkânsız olurdu.
bool inkWritesAtOnce(PointerDeviceKind kind, {bool chunkOpen = true}) =>
    chunkOpen &&
    (kind == PointerDeviceKind.stylus ||
        kind == PointerDeviceKind.invertedStylus);

/// Giriş türü kalem mi (marka fark etmez).
bool isPenKind(PointerDeviceKind kind) =>
    kind == PointerDeviceKind.stylus ||
    kind == PointerDeviceKind.invertedStylus;

/// Parmak [origin]'den [current]'e gelince yazı başladı mı.
bool inkStartsWriting(Offset origin, Offset current) =>
    (current - origin).distance > kInkWriteSlop;

/// Ekranda gösterilen giriş türü adı (K0 ölçüm paneli için).
String inkKindLabel(PointerDeviceKind kind) => switch (kind) {
  PointerDeviceKind.stylus => 'kalem',
  PointerDeviceKind.invertedStylus => 'kalemin silgisi',
  PointerDeviceKind.touch => 'parmak',
  PointerDeviceKind.mouse => 'fare',
  PointerDeviceKind.trackpad => 'dokunmatik yüzey',
  PointerDeviceKind.unknown => 'bilinmiyor',
};
