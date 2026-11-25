import 'package:flutter/widgets.dart';

/// Bu yüksekliğin altındaki ekran "alçak" sayılır.
///
/// Pratikte yatay tutulan telefon: ~850 × 390. Yerleşim kararları eskiden
/// yalnız genişliğe bakıyordu ve yatay telefon "geniş değil" tarafına düşüp
/// üst çubuk + alt menü + havuz şeridi alıyordu; saat ızgarasına bir saatlik
/// yer kalıyordu (mobil düzen planı K1).
const double shortScreenMaxHeight = 500;

/// Ekran alçak mı? Genişlikten bağımsız: dikeyde yer yoksa dikey yer yiyen
/// her parça (üst çubuk, alt menü, alt şerit) kenara taşınmalı.
bool isShortScreen(BuildContext context) =>
    MediaQuery.sizeOf(context).height < shortScreenMaxHeight;

/// Bu genişlikten itibaren kabuk kalıcı kenar çubuğu kurar; altında alt menü.
const double wideScreenMinWidth = 900;

/// Alt menünün (Material 3 `NavigationBar`) varsayılan yüksekliği.
const double bottomNavHeight = 80;

/// Kabuk alt menü gösteriyor mu? Kabuğun kuralı: ne geniş ne alçak.
///
/// Kabuğun dışında da okunuyor: bildirim yuvası uygulamanın en üstünde durur
/// ve alt menünün üstüne oturmak için onun orada olup olmadığını bilmeli.
bool showsBottomNav(BuildContext context) =>
    !isShortScreen(context) &&
    MediaQuery.sizeOf(context).width < wideScreenMinWidth;

/// Alttan açılan sayfanın en altta boş bırakması gereken pay: klavye açıksa
/// klavye, kapalıysa sistem gezinme çubuğu.
///
/// Android 15'ten beri uygulama ekranın en altına dek çizilir; yalnız
/// klavyeyi hesaba katan sayfanın son satırı (Ekle, Kaydet…) üç düğmeli
/// gezinme çubuğunun altında kalıyordu. Klavye açıkken `padding.bottom`
/// sıfıra iner, ikisini toplamak çubuğu iki kez saymaz.
double sheetBottomInset(BuildContext context) =>
    MediaQuery.viewInsetsOf(context).bottom +
    MediaQuery.paddingOf(context).bottom;
