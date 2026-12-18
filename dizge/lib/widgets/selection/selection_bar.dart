/// Seçilenlerle yapılanlar ve onları sunan alt çubuk (çoklu seçim planı §4).
///
/// Eylemler tek işteki karşılıklarıyla aynı yoldan geçer — tamamla
/// [AppStore.setTaskDone], iptal [AppStore.cancelOn], sil
/// [AppStore.removeTask] — ve her biri **tek** bir "Geri al" bildirimi verir:
/// on iş için on bildirim, hangisinin neyi geri aldığını okunmaz kılardı.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../core/task_selection.dart';
import '../../data/app_store.dart';
import '../../models/task.dart';
import '../../theme.dart';
import '../cancel_action.dart' show cancelIcon;
import '../pressable.dart';
import '../undo_toast.dart';
import 'selection_scope.dart';

// --- Eylemler -----------------------------------------------------------------

/// Seçilenler, mağazadaki güncel nesnelerle. Bu arada silinmiş olan düşer.
List<SelectedTask> liveSelection(AppStore store, TaskSelection selection) => [
  for (final e in selection.entries)
    if (store.taskById(e.task.id) case final task?) (task: task, day: e.day),
];

/// Hepsi o günlerinde tamamlanmış mı — çubuk o zaman "Tiki kaldır" der.
bool selectionAllDone(List<SelectedTask> items) =>
    items.isNotEmpty && items.every((e) => e.task.isDoneOn(e.day));

/// Hepsi o günlerinde iptal mi (havuzda ya da atlanmış).
bool selectionAllCancelled(AppStore store, List<SelectedTask> items) =>
    items.isNotEmpty && items.every((e) => store.isCancelledOn(e.task, e.day));

/// Hepsini tamamlar; hepsi zaten bitmişse tiklerini kaldırır.
void completeSelection(
  BuildContext context,
  AppStore store,
  TaskSelection selection,
) {
  final items = liveSelection(store, selection);
  selection.clear();
  if (items.isEmpty) return;

  final target = !selectionAllDone(items);
  final before = [for (final e in items) (e, e.task.isDoneOn(e.day))];
  for (final e in items) {
    if (e.task.isDoneOn(e.day) != target) {
      store.setTaskDone(e.task, e.day, target);
    }
  }
  offerUndo(
    context,
    target
        ? '${items.length} iş tamamlandı'
        : '${items.length} işin tiki kaldırıldı',
    () {
      for (final (e, done) in before) {
        if (e.task.isDoneOn(e.day) != done) {
          store.setTaskDone(e.task, e.day, done);
        }
      }
    },
  );
}

/// Hepsini o gün için iptal eder: tek günlük iş havuza, rutin o gün atlanır —
/// bloktaki "Bugün iptal"in aynısı. Hepsi zaten iptalse iptali geri alır.
///
/// [toggle] kapalıysa yalnız iptal eder (seçilenler havuza sürüklendi).
void cancelSelection(
  BuildContext context,
  AppStore store,
  TaskSelection selection, {
  bool toggle = true,
}) {
  final items = liveSelection(store, selection);
  selection.clear();
  if (items.isEmpty) return;

  if (toggle && selectionAllCancelled(store, items)) {
    for (final e in items) {
      store.undoCancelOn(e.task, e.day, source: 'selection');
    }
    offerUndo(context, 'İptal geri alındı', () {
      for (final e in items) {
        store.cancelOn(e.task, e.day, source: 'selection');
      }
    });
    return;
  }

  final done = <SelectedTask>[];
  for (final e in items) {
    if (store.isCancelledOn(e.task, e.day)) continue;
    store.cancelOn(e.task, e.day, source: 'selection');
    done.add(e);
  }
  if (done.isEmpty) return;
  offerUndo(context, '${done.length} iş iptal edildi', () {
    for (final e in done) {
      store.undoCancelOn(e.task, e.day, source: 'selection');
    }
  });
}

/// Hepsini siler. Seçimde rutin varsa bir kez sorar: yalnız seçili günler mi,
/// bütün tekrarlar mı. Vazgeçilirse hiçbir şey silinmez, seçim yerinde kalır.
Future<void> deleteSelection(
  BuildContext context,
  AppStore store,
  TaskSelection selection,
) async {
  final items = liveSelection(store, selection);
  if (items.isEmpty) return selection.clear();

  final routines = items.where((e) => e.task.isRoutine).toList();
  String? mode;
  if (routines.isNotEmpty) {
    final count = {for (final e in routines) e.task.id}.length;
    mode = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rutinleri sil'),
        content: Text(
          count == 1
              ? 'Seçimde bir rutin var. Nasıl silinsin?'
              : 'Seçimde $count rutin var. Nasıl silinsin?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Vazgeç'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'days'),
            child: const Text('Sadece seçili günler'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'all'),
            child: Text(
              'Tüm tekrarlar',
              style: TextStyle(color: ctx.colors.danger),
            ),
          ),
        ],
      ),
    );
    if (mode == null || !context.mounted) return;
  }

  final removed = <Task>[];
  final excluded = <SelectedTask>[];
  final seen = <String>{};
  for (final e in items) {
    if (e.task.isRoutine && mode == 'days') {
      store.excludeRoutineOn(e.task, e.day, true);
      excluded.add(e);
    } else if (seen.add(e.task.id)) {
      store.removeTask(e.task);
      removed.add(e.task);
    }
  }
  selection.clear();
  offerUndo(context, '${items.length} iş silindi', () {
    for (final t in removed) {
      store.restoreTask(t);
    }
    for (final e in excluded) {
      store.excludeRoutineOn(e.task, e.day, false);
    }
  });
}

/// Seçilenleri birlikte kaydırır (S4): hepsi [dayDelta] gün, [hourDelta]
/// saat. Seçim yeni yerlerine taşınır ki arka arkaya kaydırılabilsin.
void shiftSelection(
  BuildContext context,
  AppStore store,
  TaskSelection selection, {
  required int dayDelta,
  required double hourDelta,
  bool includeRoutines = true,
}) {
  final items = liveSelection(store, selection);
  if (items.isEmpty) return selection.clear();

  final before = <String, (DateTime, double?, Repeat)>{
    for (final e in items)
      e.task.id: (e.task.date, e.task.startHour, e.task.repeat),
  };
  final changed = store.shiftTasks(
    items,
    dayDelta: dayDelta,
    hourDelta: hourDelta,
    includeRoutines: includeRoutines,
  );
  if (changed.isEmpty) return;

  // Günü kayan işin seçimi de kayar; saati kayan (ya da hiç kımıldamayan)
  // işin günü aynı.
  bool dayMoved(Task t) =>
      changed.contains(t) &&
      dayDelta != 0 &&
      (!t.isRoutine || t.repeat.type == RepeatType.weekly);
  selection.replaceWith([
    for (final e in items)
      (
        task: e.task,
        day: dayMoved(e.task) ? e.day.add(Duration(days: dayDelta)) : e.day,
      ),
  ]);

  offerUndo(
    context,
    changed.length == 1 ? 'İş taşındı' : '${changed.length} iş taşındı',
    () {
      selection.clear();
      for (final t in changed) {
        final (date, start, repeat) = before[t.id]!;
        t
          ..date = date
          ..startHour = start
          ..repeat = repeat;
        store.updateTask(t);
      }
    },
  );
}

// --- Çubuk --------------------------------------------------------------------

/// Seçim varken ekranın altında yüzen çubuk: kaç iş seçildi ve onlarla ne
/// yapılabilir. Seçim boşken aşağı kayıp kaybolur ve dokunuş almaz.
class SelectionBar extends StatelessWidget {
  const SelectionBar({super.key, required this.store});

  final AppStore store;

  @override
  Widget build(BuildContext context) {
    final selection = SelectionScope.maybeOf(context);
    final visible = selection != null && selection.isNotEmpty;
    final c = context.colors;

    Widget bar() {
      final items = liveSelection(store, selection!);
      final allDone = selectionAllDone(items);
      final allCancelled = selectionAllCancelled(store, items);
      return Container(
        key: const ValueKey('selection-bar'),
        padding: const EdgeInsets.fromLTRB(S.lg, S.xs, S.xs, S.xs),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: R.radiusMd,
          border: Border.all(color: c.lineSoft),
          boxShadow: c.shadowMd,
        ),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: S.xs,
          children: [
            Padding(
              padding: const EdgeInsets.only(right: S.sm),
              child: Text(
                '${selection.length} iş seçildi',
                style: TextStyle(
                  color: c.ink,
                  fontSize: T.body,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            _action(
              icon: allDone ? Ic.arrowUUpLeft : Ic.checkCircle,
              label: allDone ? 'Tiki kaldır' : 'Tamamla',
              onPressed: () => completeSelection(context, store, selection),
            ),
            _action(
              icon: cancelIcon(allCancelled),
              label: allCancelled ? 'İptali geri al' : 'İptal et',
              onPressed: () => cancelSelection(context, store, selection),
            ),
            _action(
              icon: Ic.trash,
              label: 'Sil',
              color: c.danger,
              onPressed: () => deleteSelection(context, store, selection),
            ),
            Tooltip(
              message: 'Seçimi bırak (Esc)',
              child: Pressable(
                child: ShadButton.ghost(
                  size: ShadButtonSize.sm,
                  onPressed: selection.clear,
                  child: const Icon(
                    Ic.x,
                    size: I.sm,
                    semanticLabel: 'Seçimi bırak',
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedSlide(
        duration: Motion.base,
        curve: Motion.curve,
        offset: visible ? Offset.zero : const Offset(0, 1.6),
        child: AnimatedOpacity(
          duration: Motion.base,
          curve: Motion.curve,
          opacity: visible ? 1 : 0,
          child: visible ? bar() : const SizedBox.shrink(),
        ),
      ),
    );
  }

  Widget _action({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
    Color? color,
  }) => Pressable(
    child: ShadButton.ghost(
      size: ShadButtonSize.sm,
      onPressed: onPressed,
      leading: Icon(icon, size: I.sm, color: color),
      child: Text(label, style: color == null ? null : TextStyle(color: color)),
    ),
  );
}

// --- Kısayollar ---------------------------------------------------------------

class _ClearSelectionIntent extends Intent {
  const _ClearSelectionIntent();
}

class _DeleteSelectionIntent extends Intent {
  const _DeleteSelectionIntent();
}

class _SelectAllIntent extends Intent {
  const _SelectAllIntent();
}

/// Esc seçimi bırakır, Delete seçilenleri siler, Ctrl+A görünümdeki bütün
/// işleri seçer.
///
/// Odak bir metin alanındaysa (havuzun ekleme kutusu gibi) hiçbiri devreye
/// girmez: tuş alanın kendisinin — Delete harf silmeli, Ctrl+A yazıyı seçmeli.
class SelectionShortcuts extends StatelessWidget {
  const SelectionShortcuts({
    super.key,
    required this.selection,
    required this.store,
    required this.selectAll,
    required this.child,
  });

  final TaskSelection selection;
  final AppStore store;

  /// Görünümdeki bütün işler (Ctrl+A).
  final List<SelectedTask> Function() selectAll;
  final Widget child;

  static bool get _typing {
    final focus = FocusManager.instance.primaryFocus?.context;
    return focus != null &&
        (focus.widget is EditableText ||
            focus.findAncestorWidgetOfExactType<EditableText>() != null);
  }

  @override
  Widget build(BuildContext context) {
    return Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.escape): _ClearSelectionIntent(),
        SingleActivator(LogicalKeyboardKey.delete): _DeleteSelectionIntent(),
        SingleActivator(LogicalKeyboardKey.keyA, control: true):
            _SelectAllIntent(),
        SingleActivator(LogicalKeyboardKey.keyA, meta: true):
            _SelectAllIntent(),
      },
      child: Actions(
        actions: {
          _ClearSelectionIntent: _WhenAction<_ClearSelectionIntent>(
            enabled: () => selection.isNotEmpty && !_typing,
            run: selection.clear,
          ),
          _DeleteSelectionIntent: _WhenAction<_DeleteSelectionIntent>(
            enabled: () => selection.isNotEmpty && !_typing,
            run: () => deleteSelection(context, store, selection),
          ),
          _SelectAllIntent: _WhenAction<_SelectAllIntent>(
            enabled: () => !_typing,
            run: () => selection.replaceWith(selectAll()),
          ),
        },
        child: child,
      ),
    );
  }
}

/// Yalnız [enabled] doğruyken tuşu alan eylem; değilse tuş yukarı geçer.
class _WhenAction<K extends Intent> extends Action<K> {
  _WhenAction({required this.enabled, required this.run});

  final bool Function() enabled;
  final VoidCallback run;

  @override
  bool isEnabled(K intent) => enabled();

  @override
  Object? invoke(K intent) {
    run();
    return null;
  }
}
