import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Uygulama tarayıcıda mı koşuyor (W3).
///
/// Webde tarayıcıya hiçbir şey yazılmaz ve hesap zorunludur: misafir yok,
/// "cihazdaki verileri sil" yok. `kIsWeb` doğrudan okunmuyor, çünkü testler
/// VM'de koşuyor; web davranışı bu provider ezilerek deneniyor.
final webModeProvider = Provider<bool>((ref) => kIsWeb);
