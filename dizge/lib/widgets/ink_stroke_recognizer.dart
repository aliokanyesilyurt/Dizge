import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';

import '../core/ink_input.dart';

/// Kalem modunda bir vuruşu jest yarışından **alan** tanıyıcı (plan §4a).
///
/// Katman ekranın üstünde durur ama ekranı öldürmez: aday olmayan işaretçi
/// (kalem düzeninde parmak) bu tanıyıcıya hiç girmez ve kaydırma, dokunma,
/// uzun basma eskisi gibi çalışır.
///
/// - **Kalem** ekrana değdiği anda kazanır: altındaki kaydırma ve dokunuş
///   hiç başlamaz.
/// - **Parmak** (kalemsiz cihaz) önce [kInkWriteSlop] kadar kıpırdamalı.
///   Kıpırdamadan kalkarsa tanıyıcı çekilir ve dokunuş aşağıya geçer; uzun
///   basış da kıpırdamadan dolduğu için bloğu taşımak çalışır.
/// - Vuruş sürerken **ikinci parmak** değerse yazı iptal olur ve ikinci
///   parmak kaydırmaya kalır.
///
/// Noktalar küresel koordinatta verilir; katman kendi kutusuna çevirir.
class InkStrokeRecognizer extends OneSequenceGestureRecognizer {
  InkStrokeRecognizer({super.debugOwner});

  /// O anki düzen. Fonksiyon, çünkü kalem ilk kez görülünce düzen vuruşlar
  /// arasında değişir ve tanıyıcı yeniden kurulmaz.
  InkLayout Function() layout = () => InkLayout.finger;

  /// Açık bir öbek var mı: varsa kalem değdiği anda yazar (bkz.
  /// [inkWritesAtOnce]).
  bool Function() chunkOpen = () => true;

  /// Bu noktada yazı alınır mı. Kendi çizim tuvali olan yerler (ajanda
  /// yaprağı, eskiz) kalemi kendileri alır.
  bool Function(Offset global) allowAt = (_) => true;

  /// Vuruş kesinleşti; o ana kadar biriken noktalar ve giriş türü.
  void Function(List<Offset> points, PointerDeviceKind kind)? onStrokeStart;
  ValueChanged<Offset>? onStrokePoint;
  VoidCallback? onStrokeEnd;

  /// Vuruş yarıda kaldı (ikinci parmak, sistem iptali): yazıya katılmaz.
  VoidCallback? onStrokeCancel;

  int? _pointer;
  PointerDeviceKind? _kind;
  Offset _origin = Offset.zero;
  final List<Offset> _buffer = [];
  bool _accepted = false;
  bool _drawing = false;

  @override
  bool isPointerAllowed(PointerDownEvent event) =>
      inkClaims(layout(), event.kind) &&
      // Farenin yalnız sol tuşu yazar; sağ tık menüsü ekranın.
      (event.kind != PointerDeviceKind.mouse ||
          event.buttons == kPrimaryMouseButton) &&
      allowAt(event.position) &&
      super.isPointerAllowed(event);

  @override
  void addAllowedPointer(PointerDownEvent event) {
    if (_pointer != null) {
      // Vuruş sürerken ikinci işaretçi: parmak düzeninde iki parmak kaydırma
      // demek. Yazı bırakılır; yeni işaretçi bu tanıyıcıya katılmaz.
      if (event.kind == PointerDeviceKind.touch) _abandon();
      return;
    }
    super.addAllowedPointer(event);
    _pointer = event.pointer;
    _kind = event.kind;
    _origin = event.position;
    _buffer
      ..clear()
      ..add(event.position);
    if (inkWritesAtOnce(event.kind, chunkOpen: chunkOpen())) {
      resolve(GestureDisposition.accepted);
    }
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event.pointer != _pointer) return;

    if (event is PointerMoveEvent) {
      if (_drawing) {
        onStrokePoint?.call(event.position);
        return;
      }
      _buffer.add(event.position);
      if (!_accepted && inkStartsWriting(_origin, event.position)) {
        resolve(GestureDisposition.accepted);
      }
    } else if (event is PointerUpEvent) {
      if (_drawing) {
        onStrokeEnd?.call();
      } else if (!_accepted) {
        // Kıpırdamadan kalkan parmak: dokunuş, ekranın.
        resolve(GestureDisposition.rejected);
      }
      _finish(event.pointer);
    } else if (event is PointerCancelEvent) {
      if (_drawing) onStrokeCancel?.call();
      if (!_accepted) resolve(GestureDisposition.rejected);
      _finish(event.pointer);
    }
  }

  @override
  void acceptGesture(int pointer) {
    if (pointer != _pointer) return;
    _accepted = true;
    _drawing = true;
    onStrokeStart?.call(List.of(_buffer), _kind ?? PointerDeviceKind.touch);
  }

  @override
  void rejectGesture(int pointer) {
    if (pointer != _pointer) return;
    if (_drawing) onStrokeCancel?.call();
    _finish(pointer);
  }

  void _abandon() {
    final pointer = _pointer;
    if (pointer == null) return;
    if (_drawing) onStrokeCancel?.call();
    if (!_accepted) resolve(GestureDisposition.rejected);
    _finish(pointer);
  }

  /// Birden çok yoldan gelebilir (ret, kalkış); ikinci çağrı bir şey yapmaz.
  void _finish(int pointer) {
    if (_pointer != pointer) return;
    stopTrackingPointer(pointer);
    _pointer = null;
    _kind = null;
    _accepted = false;
    _drawing = false;
    _buffer.clear();
  }

  /// Son vuruşun giriş türü; ölçüm paneli için.
  PointerDeviceKind? get activeKind => _kind;

  @override
  void didStopTrackingLastPointer(int pointer) {}

  @override
  String get debugDescription => 'kalem modu vuruşu';
}
