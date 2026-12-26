import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/app_store.dart';
import '../models/task.dart';
import 'assistant.dart';
import 'auth_service.dart';

/// Onay bekleyen asistan taslağı.
@immutable
class AssistantState {
  const AssistantState({
    this.drafts = const [],
    this.question,
    this.skipped = const [],
  });

  final List<AssistantDraft> drafts;
  final String? question;
  final List<String> skipped;

  bool get isEmpty => drafts.isEmpty;
  Iterable<AssistantDraft> get selected => drafts.where((d) => d.selected);
}

/// Taslak yalnız bellekte: onaylanmamış öneri ne diske ne sunucuya yazılır.
class AssistantController extends StateNotifier<AssistantState> {
  AssistantController(this._store) : super(const AssistantState());

  final AppStore _store;

  /// Yapıştırılan cevabı taslağa çevirir; eski taslağın **yerine** geçer
  /// (sohbet düzeltmede listenin tamamını veriyor). Okunamazsa
  /// [FormatException] atar ve eski taslak yerinde kalır.
  void load(String text, {DateTime? now}) {
    final at = now ?? DateTime.now();
    final reply = parseAssistantReply(
      text,
      now: at,
      categories: AppData.categories,
    );
    if (reply.drafts.isEmpty) {
      throw FormatException(
        reply.question != null
            ? 'Sohbet soruyor: ${reply.question} Cevabı sohbete yaz, yeni '
                  'JSON\'u buraya yapıştır.'
            : reply.skipped.isNotEmpty
            ? 'Hiçbir kayıt okunamadı. ${reply.skipped.first}.'
            : 'Cevapta hiç iş yok.',
      );
    }
    final issues = assistantIssues(
      reply.drafts,
      now: at,
      tasks: _store.tasks,
      habits: _store.habits,
    );
    state = AssistantState(
      drafts: [
        for (final d in reply.drafts)
          d.withSelected(!(issues[d.id]?.duplicate ?? false)),
      ],
      question: reply.question,
      skipped: reply.skipped,
    );
  }

  void select(String id, bool value) => state = AssistantState(
    drafts: [
      for (final d in state.drafts) d.id == id ? d.withSelected(value) : d,
    ],
    question: state.question,
    skipped: state.skipped,
  );

  void clear() => state = const AssistantState();

  /// Seçili taslakları kaydeder ve taslağı kapatır. Dönen işlev hepsini geri
  /// alır: eklenenler kalkar, taslak yeniden açılır.
  VoidCallback accept() {
    final before = state;
    final accepted = before.selected.toList();
    for (final d in accepted) {
      d.tasks.forEach(_store.addTask);
      if (d.habit case final habit?) _store.addHabit(habit);
    }
    clear();
    return () {
      for (final d in accepted) {
        for (final t in d.tasks) {
          final live = _store.taskById(t.id);
          if (live != null) _store.removeTask(live);
          // Yeniden onaylanırsa o an bakılan gruba yazılsın, eskisine değil.
          t.groupId = null;
        }
        if (d.habit case final habit?) {
          _store.removeHabit(habit);
          habit.groupId = null;
        }
      }
      // Bu arada yeni bir taslak yapıştırıldıysa onun üstüne yazma.
      if (mounted && state.isEmpty) state = before;
    };
  }
}

final assistantProvider =
    StateNotifierProvider<AssistantController, AssistantState>((ref) {
      // Hesap değişince taslak düşer: birinin önerisi ötekinin takvimine
      // yazılmasın.
      ref.watch(authUserProvider.select((u) => u.valueOrNull?.id));
      return AssistantController(ref.read(appStoreProvider));
    });

/// Taslağın uyarıları; takvim ya da seçim değişince yeniden hesaplanır.
final assistantIssuesProvider = Provider<Map<String, DraftIssue>>((ref) {
  final drafts = ref.watch(assistantProvider).drafts;
  if (drafts.isEmpty) return const {};
  final store = ref.watch(appStoreProvider);
  return assistantIssues(
    drafts,
    now: DateTime.now(),
    tasks: store.tasks,
    habits: store.habits,
  );
});
