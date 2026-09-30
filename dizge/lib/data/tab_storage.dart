import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/browser.dart';

/// Google girişinin PKCE doğrulayıcısı için sekmeye ait depo (W3).
///
/// Webde oturum bellekte tutuluyor (K4), ama Google girişi aynı sekmede
/// sayfadan çıkıp geri geliyor. Doğrulayıcı bellekte kalsaydı bu gidip
/// gelişte kaybolur, dönüşteki kod oturuma hiç çevrilemezdi. `sessionStorage`
/// yalnız bu sekmeye ait ve sekme kapanınca siliniyor; Supabase de kodu
/// oturuma çevirir çevirmez anahtarı kaldırıyor.
class TabPkceStorage extends GotrueAsyncStorage {
  const TabPkceStorage();

  @override
  Future<String?> getItem({required String key}) async => sessionGet(key);

  @override
  Future<void> setItem({required String key, required String value}) async =>
      sessionSet(key, value);

  @override
  Future<void> removeItem({required String key}) async => sessionRemove(key);
}
