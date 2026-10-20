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

  late final Object id;
  id = showToast(
    sonner,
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
  );
}

/// Bildirimi gösterir; yana kaydırılınca kapanır. Kimliğini döndürür.
///
/// Uygulamadaki her Sonner bildirimi buradan geçer ki hepsi aynı elle
/// kapansın — biri kayıp biri kaymasa kullanıcı hangisinin kaydığını
/// hatırlamak zorunda kalırdı.
Object showToast(
  ShadSonnerState sonner, {
  required Widget title,
  Widget? action,
  Duration? duration,
}) {
  final id = UniqueKey();
  sonner.show(
    _SwipeToast(
      id: id,
      title: title,
      action: action,
      duration: duration,
      onSwiped: () => sonner.hide(id),
    ),
  );
  return id;
}

/// Kaydırılabilir bildirim.
///
/// Sonner `ShadToast` bekliyor ve onu olduğu gibi çiziyor; araya bir sarmal
/// koymanın yolu bildirimin kendisi olmak. Sonner kimliği, süreyi ve hizayı
/// bu nesneden okur; çizimi içteki sıradan `ShadToast` yapar.
class _SwipeToast extends ShadToast {
  const _SwipeToast({
    required super.id,
    required super.title,
    super.action,
    super.duration,
    required this.onSwiped,
  });

  final VoidCallback onSwiped;

  @override
  State<_SwipeToast> createState() => _SwipeToastState();
}

class _SwipeToastState extends State<_SwipeToast> {
  @override
  Widget build(BuildContext context) => SwipeAway(
    onSwiped: widget.onSwiped,
    child: ShadToast(title: widget.title, action: widget.action),
  );
}

/// Yana kaydırınca kapanan sarmal.
///
/// `Dismissible` değil: o, kapandıktan sonra ağaçta kalmaya dayanamıyor;
/// Sonner ise bildirimi kendi çıkış animasyonu bitene kadar tutuyor.
/// Genişliğin [_threshold]'ünü geçen ya da fırlatılan bildirim gider,
/// geçmeyen yerine yaylanır. Fareyle de sürüklenir.
class SwipeAway extends StatefulWidget {
  const SwipeAway({super.key, required this.onSwiped, required this.child});

  final VoidCallback onSwiped;
  final Widget child;

  @override
  State<SwipeAway> createState() => _SwipeAwayState();
}

class _SwipeAwayState extends State<SwipeAway>
    with SingleTickerProviderStateMixin {
  static const _threshold = 0.35;
  static const _flingVelocity = 700.0;

  late final _dx = AnimationController.unbounded(vsync: this);
  bool _gone = false;

  @override
  void dispose() {
    _dx.dispose();
    super.dispose();
  }

  void _end(DragEndDetails details, double width) {
    final velocity = details.primaryVelocity ?? 0;
    final far = _dx.value.abs() > width * _threshold;
    final flung = velocity.abs() > _flingVelocity;
    if (!far && !flung) {
      _dx.animateTo(0, duration: Motion.fast, curve: Motion.curve);
      return;
    }
    final direction = flung ? velocity.sign : _dx.value.sign;
    _gone = true;
    _dx.animateTo(
      direction * width,
      duration: Motion.fast,
      curve: Motion.curve,
    );
    widget.onSwiped();
  }

  /// Bildirimin kendi genişliği, sürükleme başlarken ölçülür.
  /// `LayoutBuilder` olamaz: Sonner yığını boyutlarken içsel genişlik
  /// soruyor, `LayoutBuilder` buna cevap vermiyor.
  double _width = double.infinity;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onHorizontalDragStart: (_) {
        _width = context.size?.width ?? MediaQuery.sizeOf(context).width;
      },
      onHorizontalDragUpdate: (d) {
        if (!_gone) _dx.value += d.delta.dx;
      },
      onHorizontalDragEnd: (d) {
        if (!_gone) _end(d, _width);
      },
      child: AnimatedBuilder(
        animation: _dx,
        builder: (context, child) => Transform.translate(
          offset: Offset(_dx.value, 0),
          child: Opacity(
            opacity: (1 - _dx.value.abs() / _width).clamp(0.0, 1.0),
            child: child,
          ),
        ),
        child: widget.child,
      ),
    );
  }
}
