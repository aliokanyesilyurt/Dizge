import 'package:flutter/material.dart';

import '../../theme.dart';

/// Gruptaki herkesin boş olduğu bir aralığın bandı (E2).
///
/// Bandın işi göze çarpmak ama blokların önüne geçmemek: bloklardan önce,
/// zeminin hemen üstüne çizilir ve yavaşça "nefes alır" (2 sn). Sistem
/// animasyonları kapattıysa durağan kalır — yanıp sönen bir yüzey bazı
/// kullanıcılar için yalnız rahatsız edici değil, zararlı da.
class FreeBand extends StatefulWidget {
  const FreeBand({super.key});

  @override
  State<FreeBand> createState() => _FreeBandState();
}

class _FreeBandState extends State<FreeBand>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 2),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.stop();
      _pulse.value = 0.5;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, _) {
        final t = Curves.easeInOut.transform(_pulse.value);
        return DecoratedBox(
          decoration: BoxDecoration(
            color: c.accent.withValues(alpha: 0.10 + 0.08 * t),
            borderRadius: R.radiusXs,
            border: Border.all(
              color: c.accent.withValues(alpha: 0.35 + 0.3 * t),
            ),
            boxShadow: [
              BoxShadow(
                color: c.accent.withValues(alpha: 0.18 * t),
                blurRadius: 8 + 6 * t,
              ),
            ],
          ),
        );
      },
    );
  }
}
