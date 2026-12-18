import 'package:flutter/widgets.dart';

import 'selection/marquee.dart';

/// Ekranın her yerinden yatay fırlatmayla bir sonraki/önceki sayfaya geçiş.
///
/// Takvim ekranlarında `PageView` yalnız ızgarayı kaplıyor; başlık, gün adları
/// ve telefondaki gün listesi onun dışında. Bu sarmalayıcı o boşlukları da
/// kaydırılabilir yapar. İçteki yatay jestler (sayfanın kendisi, yatay listeler)
/// arenada daha derinde oldukları için önce kazanır; burası yalnız onların
/// almadığı jesti görür (renk-bolum-hedef planı M4).
class PageSwipe extends StatelessWidget {
  const PageSwipe({super.key, required this.onSwipe, required this.child});

  /// `+1` sonraki (sola fırlatma), `-1` önceki (sağa fırlatma).
  final ValueChanged<int> onSwipe;
  final Widget child;

  /// Bundan yavaş bir kaydırma sayfa değiştirmez: okurken yanlışlıkla kayan
  /// parmak sayfayı değiştirmesin.
  static const minVelocity = 600.0;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onHorizontalDragEnd: (d) {
      // Hızlı çizilen yatay bir seçim kutusu sayfayı çevirmesin.
      if (MarqueeSelect.busy) return;
      final v = d.primaryVelocity ?? 0;
      if (v.abs() < minVelocity) return;
      onSwipe(v < 0 ? 1 : -1);
    },
    child: child,
  );
}
