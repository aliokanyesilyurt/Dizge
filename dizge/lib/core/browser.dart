/// Tarayıcıya dokunan birkaç işlem (W3).
///
/// Webde gerçek `sessionStorage`, `localStorage`, `beforeunload` ve
/// `pagehide`; başka her yerde (testler dahil) bellekte sözlükler ve hiçbir
/// şey yapmayan kayıtlar.
library;

export 'browser_stub.dart' if (dart.library.js_interop) 'browser_web.dart';
