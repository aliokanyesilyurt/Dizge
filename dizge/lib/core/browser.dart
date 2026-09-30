/// Tarayıcıya dokunan birkaç işlem (W3).
///
/// Webde gerçek `sessionStorage` ve `beforeunload`; başka her yerde (testler
/// dahil) bellekte bir sözlük ve hiçbir şey yapmayan bir kayıt.
library;

export 'browser_stub.dart' if (dart.library.js_interop) 'browser_web.dart';
