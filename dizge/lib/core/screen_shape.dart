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
