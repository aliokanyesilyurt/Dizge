import 'dart:js_interop';

import 'package:web/web.dart' as web;

String? sessionGet(String key) => web.window.sessionStorage.getItem(key);

void sessionSet(String key, String value) =>
    web.window.sessionStorage.setItem(key, value);

void sessionRemove(String key) => web.window.sessionStorage.removeItem(key);

/// Sekme kapanırken ya da sayfa yenilenirken [shouldWarn] `true` dönerse
/// tarayıcı kendi "Sayfadan ayrılmak istiyor musun?" sorusunu gösterir.
/// Metni tarayıcı belirliyor, sayfa değiştiremiyor.
void onBeforeUnload(bool Function() shouldWarn) {
  web.window.addEventListener(
    'beforeunload',
    ((web.Event e) {
      if (!shouldWarn()) return;
      e.preventDefault();
      // Eski tarayıcılar yalnız bu alana bakıyor.
      (e as web.BeforeUnloadEvent).returnValue = '';
    }).toJS,
  );
}

String? localGet(String key) => web.window.localStorage.getItem(key);

void localSet(String key, String value) =>
    web.window.localStorage.setItem(key, value);

void localRemove(String key) => web.window.localStorage.removeItem(key);

/// Sayfa kapanırken, yenilenirken ya da başka adrese geçerken çağrılır.
/// `beforeunload`'dan farkı: telefonda sekme arka plana atılınca da geliyor.
void onPageHide(void Function() callback) {
  web.window.addEventListener('pagehide', ((web.Event _) => callback()).toJS);
  // Telefon tarayıcıları sekmeyi kapatırken `pagehide`'ı çoğu zaman hiç
  // göndermiyor; arka plana düşüş ise güvenilir geliyor.
  web.document.addEventListener(
    'visibilitychange',
    ((web.Event _) {
      if (web.document.visibilityState == 'hidden') callback();
    }).toJS,
  );
}

/// Sayfayı yeniden yükler: yeni sürüm yayındayken eskisini bırakmak için.
void reloadPage() => web.window.location.reload();
