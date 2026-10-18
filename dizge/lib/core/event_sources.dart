import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/sync/remote_gateway.dart';
import '../data/sync/supabase_api.dart';
import '../screens/auth_gate.dart';

/// Bir takvim linki (etkinlik bağlantısı, B3): Google Takvim'in gizli iCal
/// adresi, Luma aboneliği…
///
/// [maskedUrl] sunucunun maskelediği hâl (alan adı + son dört karakter): tam
/// link bir sır ve istemciye geri hiç dönmüyor (göç 11 §2).
@immutable
class EventSource {
  const EventSource({
    required this.id,
    required this.label,
    required this.maskedUrl,
    required this.colorHex,
    this.lastSyncAt,
    this.lastError,
    this.lastCount,
  });

  final String id;
  final String label;
  final String maskedUrl;
  final String colorHex;
  final DateTime? lastSyncAt;
  final String? lastError;
  final int? lastCount;

  factory EventSource.fromJson(Map<String, dynamic> j) => EventSource(
    id: j['id'] as String,
    label: (j['label'] as String?) ?? '',
    maskedUrl: (j['url'] as String?) ?? '',
    colorHex: (j['colorHex'] as String?) ?? 'FF38BDF8',
    lastSyncAt: DateTime.tryParse(
      (j['lastSyncAt'] as String?) ?? '',
    )?.toLocal(),
    lastError: j['lastError'] as String?,
    lastCount: (j['lastCount'] as num?)?.toInt(),
  );
}

/// Etkinlik kaynaklarının sunucu kapısı. [RemoteGateway]'den ayrı
/// ([TeamGateway] gibi): test sahteleri habersiz kalabilsin.
///
/// Hepsi **çevrimiçi ister**; kuyruk yok. Link eklemek ve çekmek zaten ağ
/// gerektiren işler.
abstract class EventSourceGateway {
  Future<List<EventSource>> fetchEventSources();

  /// Yeni linki ekler; kimliğini döner. Aynı link gizlenmişse geri açılır.
  Future<String> addEventSource({
    required String label,
    required String url,
    required String colorHex,
    required String timeZone,
  });

  Future<void> updateEventSource(String id, {String? label, String? colorHex});

  /// Gizle, silme: içe alınmış işler takvimde kalır.
  Future<void> hideEventSource(String id);

  /// Sunucuya "şimdi çek" der; [id] verilirse yalnız o link.
  Future<void> pullEventSources({String? id});
}

/// Misafir ya da sunucusuz kurulum: bağlantı yok, kurulamaz.
class NoopEventSourceGateway implements EventSourceGateway {
  const NoopEventSourceGateway();

  static const _offline = RemoteException(
    'Mail davetleri için giriş yapman gerekiyor.',
    fatal: true,
  );

  @override
  Future<List<EventSource>> fetchEventSources() async => const [];

  @override
  Future<String> addEventSource({
    required String label,
    required String url,
    required String colorHex,
    required String timeZone,
  }) => Future.error(_offline);

  @override
  Future<void> updateEventSource(
    String id, {
    String? label,
    String? colorHex,
  }) => Future.error(_offline);

  @override
  Future<void> hideEventSource(String id) => Future.error(_offline);

  @override
  Future<void> pullEventSources({String? id}) => Future.error(_offline);
}

final eventSourceGatewayProvider = Provider<EventSourceGateway>((ref) {
  if (ref.watch(guestModeProvider)) return const NoopEventSourceGateway();
  final gateway = ref.watch(remoteGatewayProvider);
  return gateway is EventSourceGateway
      ? gateway as EventSourceGateway
      : const NoopEventSourceGateway();
});

/// Kullanıcının görünür linkleri. Değişiklikten sonra [EventSourceActions]
/// tazeler.
final eventSourcesProvider = FutureProvider<List<EventSource>>(
  (ref) => ref.watch(eventSourceGatewayProvider).fetchEventSources(),
);

/// Link eklemek, gizlemek ve çekmek. Her işlemden sonra liste sunucudan
/// yeniden okunur: seyrek işlemler, iyimser kopya tutmaya değmez.
class EventSourceActions {
  const EventSourceActions(this._ref);

  final Ref _ref;

  EventSourceGateway get _gateway => _ref.read(eventSourceGatewayProvider);

  /// Ekler ve hemen çeker: kullanıcı linki yapıştırınca etkinliklerin
  /// 15 dakika sonra değil şimdi gelmesini bekler. Çekim düşerse ekleme yine
  /// geçerli; hata satırda görünür.
  Future<void> add({
    required String label,
    required String url,
    required String colorHex,
  }) async {
    final id = await _gateway.addEventSource(
      label: label.trim(),
      url: url.trim(),
      colorHex: colorHex,
      timeZone: deviceTimeZone(),
    );
    try {
      await _gateway.pullEventSources(id: id);
    } catch (_) {
      // Satırdaki `lastError` anlatır.
    }
    _ref.invalidate(eventSourcesProvider);
  }

  Future<void> pull(String id) async {
    try {
      await _gateway.pullEventSources(id: id);
    } finally {
      _ref.invalidate(eventSourcesProvider);
    }
  }

  Future<void> recolor(String id, String colorHex) async {
    await _gateway.updateEventSource(id, colorHex: colorHex);
    _ref.invalidate(eventSourcesProvider);
  }

  Future<void> hide(String id) async {
    await _gateway.hideEventSource(id);
    _ref.invalidate(eventSourcesProvider);
  }
}

final eventSourceActionsProvider = Provider<EventSourceActions>(
  EventSourceActions.new,
);

/// Cihazın saat dilimi, IANA adıyla — sunucu UTC saati buna çevirir.
///
/// Flutter IANA adını vermiyor (`timeZoneName` "+03" gibi kısaltma). Türkiye
/// için doğru ad biliniyor; ötekinde tam saatlik sabit dilim (`Etc/GMT-2` =
/// UTC+2, işaret ters). Yaz saati uygulayan bir ülkede bu yarım yıl bir saat
/// kayar — kullanıcı kitlesi bugün Türkiye; gerekirse `flutter_timezone`.
String deviceTimeZone([DateTime? at]) {
  final offset = (at ?? DateTime.now()).timeZoneOffset;
  if (offset == const Duration(hours: 3)) return 'Europe/Istanbul';
  if (offset == Duration.zero) return 'UTC';
  if (offset.inMinutes % 60 != 0) return 'UTC';
  final h = offset.inHours;
  return 'Etc/GMT${h > 0 ? '-' : '+'}${h.abs()}';
}
