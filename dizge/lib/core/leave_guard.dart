import '../data/sync/outbox.dart';
import 'browser.dart';

/// Webde gönderilmemiş değişiklik varken sekmeden ayrılmayı uyarır (W3).
///
/// Webde bekleyen kuyruk da bellekte; sekme kapanırsa gönderilmemiş olan
/// gider. Normalde değişiklik saniyeler içinde gidiyor, uyarı yalnız
/// bağlantı yokken ya da sunucu yanıt vermezken çıkar.
///
/// [register] testler için; varsayılanı tarayıcının `beforeunload` olayı.
void installLeaveGuard(
  Outbox outbox, {
  void Function(bool Function() shouldWarn) register = onBeforeUnload,
}) {
  register(() => !outbox.isEmpty);
}
