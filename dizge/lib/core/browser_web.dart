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
