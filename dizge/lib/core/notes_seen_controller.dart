import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/local_store.dart';
import '../data/persistence_providers.dart';
import 'account_settings.dart';
import 'release_notes.dart';

/// Yenilikler sayfasının en son açıldığı andaki en yeni notun yapı numarası.
const String kNotesSeenKey = 'settings.notesSeen';

/// Yenilikler'de görülmemiş not var mı? Açılır pencere yok (bildirim
/// varsayılan değil); Hesap'taki satırda yalnız bir nokta.
class NotesSeenController extends StateNotifier<int> {
  NotesSeenController(this._store, {this.onChanged}) : super(_read(_store));

  final LocalStore _store;

  /// Yerel yazmadan sonra çağrılır; ayarı hesaba taşır (A1).
  final VoidCallback? onChanged;

  /// Değer başka yerden (hesaptan) diske yazıldı: yeniden oku.
  void reload() => state = _read(_store);

  static int _read(LocalStore store) {
    try {
      return int.tryParse(store.readString(kNotesSeenKey) ?? '') ?? 0;
    } catch (_) {
      return 0;
    }
  }

  bool get hasUnseen => kReleaseNotes.first.build > state;

  Future<void> markSeen() async {
    final newest = kReleaseNotes.first.build;
    if (state >= newest) return;
    state = newest;
    await _store.writeString(kNotesSeenKey, '$newest');
    onChanged?.call();
  }
}

final notesSeenProvider = StateNotifierProvider<NotesSeenController, int>(
  (ref) => NotesSeenController(
    ref.watch(localStoreProvider),
    onChanged: pushSetting(ref, SyncedSetting.notesSeen),
  ),
);
