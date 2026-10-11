import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/browser.dart';

/// Webde oturum jetonunun süreli deposu (beni-hatirla-plani.md).
///
/// Jeton `localStorage`'da, son görülme anıyla birlikte duruyor. Sayfa
/// "Beni hatırla" işaretliyse [rememberFor], değilse [forgetAfter] kadar
/// kapalı kalırsa sonraki açılışta jeton silinir ve giriş ekranı gelir.
/// Sekme açıkken Supabase jetonu saatte bir yeniliyor ([persistSession]),
/// sayfa arka plana düşerken ve açıkken birkaç dakikada bir de [touch]
/// çağrılıyor; süre böylece sayfanın kapalı
/// kaldığı andan sayılıyor. İş verisi webde yine yalnız bellekte (W3).
///
/// Ortak bilgisayarda gizli sekme yeterli: gizli pencere kapanınca tarayıcı
/// `localStorage`'ı kendisi siliyor.
class RememberedSessionStorage extends LocalStorage {
  RememberedSessionStorage({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  static const sessionKey = 'dizge.oturum';
  static const rememberKey = 'dizge.hatirla';
  static const rememberFor = Duration(days: 30);
  static const forgetAfter = Duration(hours: 24);

  final DateTime Function() _clock;

  /// "Beni hatırla" kutusunun son hali. **Varsayılan işaretli**: kişisel
  /// cihazda her gün yeniden giriş istemek, kullanıcının şikâyeti oldu.
  /// Yalnız elle kaldırılınca `'0'` yazılır; "Çıkış" dokunmaz.
  static bool get remember => localGet(rememberKey) != '0';
  static set remember(bool value) =>
      value ? localRemove(rememberKey) : localSet(rememberKey, '0');

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() async => _read() != null;

  @override
  Future<String?> accessToken() async => _read();

  @override
  Future<void> persistSession(String persistSessionString) async =>
      _write(persistSessionString);

  @override
  Future<void> removePersistedSession() async => localRemove(sessionKey);

  /// Sayfadan ayrılırken son görülme anını tazeler.
  void touch() {
    final session = _read();
    if (session != null) _write(session);
  }

  void _write(String session) => localSet(
    sessionKey,
    jsonEncode({'session': session, 'seenAt': _clock().millisecondsSinceEpoch}),
  );

  String? _read() {
    final raw = localGet(sessionKey);
    if (raw == null) return null;

    final String session;
    final DateTime seenAt;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      session = map['session'] as String;
      seenAt = DateTime.fromMillisecondsSinceEpoch(map['seenAt'] as int);
    } catch (_) {
      // Bozuk kayıtla oturum açılamaz; girişe dönmek çökmekten iyi.
      localRemove(sessionKey);
      return null;
    }

    final limit = remember ? rememberFor : forgetAfter;
    if (_clock().difference(seenAt) > limit) {
      localRemove(sessionKey);
      return null;
    }
    return session;
  }
}
