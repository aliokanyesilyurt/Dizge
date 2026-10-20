/// Mutasyondan sonra çıkan "Geri al" bildirimi.
library;

import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import '../core/screen_shape.dart';
import '../theme.dart';
import 'pressable.dart';

/// Bildirimlerin yuvası: uygulamanın en üstünde, ekranın şekline göre yer alır.
///
/// Sonner'ın kendi payı (her yandan 16 px) ne sistem gezinme çubuğunu ne alt
/// menüyü biliyordu: telefonda bildirim menünün üstüne biniyor, altı çubuğun
/// arkasında kalıyordu. Dar ekranda ortaya, menünün ve çubuğun üstüne; klavye
/// açıksa klavyenin üstüne oturur. Geniş ekranda sağ altta kalır.
class ToastHost extends StatelessWidget {
  const ToastHost({super.key, required this.child});

  final Widget child;

  /// Sonner bu genişliğin altında bildirimi kenardan kenara açıyor (shadcn
  /// `md`); sağa yaslamanın anlamı kalmıyor.
  static const double _narrowMaxWidth = 768;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final narrow = media.size.width < _narrowMaxWidth;
    final nav = showsBottomNav(context) ? bottomNavHeight : 0.0;
    final bottom = media.viewInsets.bottom > 0
        ? media.viewInsets.bottom
        : media.viewPadding.bottom + nav;

    return ShadSonner(
      alignment: narrow ? Alignment.bottomCenter : Alignment.bottomRight,
      padding: EdgeInsets.fromLTRB(
        S.lg,
        S.lg,
        narrow ? S.lg : S.xl,
        bottom + S.md,
      ),
      child: child,
    );
  }
}

/// Yapılan işi duyurur ve beş saniye boyunca geri alma kapısı açık tutar.
///
/// Haftalık ızgaranın kendi metodu olarak doğdu; iptal kapısı dört ekrana
/// yayılınca (plan K3) aynı bildirimi dört yerde yeniden yazmak yerine buraya
/// çıktı. Bildirim metni her yerde aynı ritimde okunsun diye tek yer:
/// önce ne olduğu, sonra tek bir "Geri al".
void offerUndo(
  BuildContext context,
  String label,
  VoidCallback undo, {
  Duration duration = const Duration(seconds: 5),
}) {
  final sonner = ShadSonner.maybeOf(context);
  // Toaster yoksa (ör. ekranı tek başına kuran bir test) sessizce geç:
  // geri alma bir kolaylık, mutasyonun kendisi zaten gerçekleşti.
  if (sonner == null) return;

  final id = UniqueKey();
  sonner.show(
    ShadToast(
      id: id,
      title: Text(label),
      duration: duration,
      action: Pressable(
        child: ShadButton.ghost(
          child: const Text('Geri al'),
          onPressed: () {
            undo();
            // Bildirim kendini kapatmıyor; geri alındıktan sonra ekranda
            // kalması "hâlâ geri alınabilir" izlenimi verirdi.
            sonner.hide(id);
          },
        ),
      ),
    ),
  );
}
