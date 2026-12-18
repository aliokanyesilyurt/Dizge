/// Çoklu seçim (çoklu seçim planı §5): masaüstü dosya gezgini gibi Ctrl + tık
/// ve kutu çizerek birden çok işi seçmek.
///
/// Seçim yalnız ekranda yaşar: kaydedilmez, senkrona girmez. Her ekran
/// (haftalık, aylık, günlük) kendi [TaskSelection]'ını tutar ve sayfa
/// değişince boşaltır — başka bir haftada kalmış görünmeyen bir seçimin
/// silinmesi sürpriz olurdu.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show HardwareKeyboard;

import '../models/task.dart';

/// Seçimin bir öğesi: iş + gün.
///
/// Gün anahtarın parçası çünkü bir rutin haftanın birkaç gününde aynı
/// [Task] nesnesiyle duruyor; pazartesisi ile çarşambası ayrı ayrı
/// seçilebilmeli ("o günleri atla" ancak böyle anlamlı).
@immutable
class SelectionKey {
  SelectionKey(this.taskId, DateTime day) : day = Task.dayKey(day);

  final String taskId;
  final DateTime day;

  @override
  bool operator ==(Object other) =>
      other is SelectionKey && other.taskId == taskId && other.day == day;

  @override
  int get hashCode => Object.hash(taskId, day);

  @override
  String toString() => 'SelectionKey($taskId @ ${day.toIso8601String()})';
}

/// Seçili bir iş ve seçildiği gün.
typedef SelectedTask = ({Task task, DateTime day});

/// Bir ekranın seçimi.
///
/// Yalnız gerçekten değişince haber verir: kutu çizilirken fare her
/// kıpırdadığında aynı kümeyi yeniden yazmak ekranı boşuna yeniden kurardı.
class TaskSelection extends ChangeNotifier {
  final Map<SelectionKey, Task> _items = {};

  int get length => _items.length;
  bool get isEmpty => _items.isEmpty;
  bool get isNotEmpty => _items.isNotEmpty;

  /// Seçilenler, seçildikleri sırayla.
  List<SelectedTask> get entries => [
    for (final e in _items.entries) (task: e.value, day: e.key.day),
  ];

  /// Seçimdeki işlerin kimlikleri (aynı rutin birkaç gün seçiliyse bir kez).
  Set<String> get taskIds => {for (final k in _items.keys) k.taskId};

  Set<SelectionKey> get keys => Set.of(_items.keys);

  bool contains(Task task, DateTime day) =>
      _items.containsKey(SelectionKey(task.id, day));

  /// İş bu ekranda herhangi bir günüyle seçili mi (günlük saat diski için).
  bool containsTask(Task task) => _items.keys.any((k) => k.taskId == task.id);

  /// Ctrl + tık: seçili değilse ekler, seçiliyse çıkarır.
  void toggle(Task task, DateTime day) {
    final key = SelectionKey(task.id, day);
    if (_items.remove(key) == null) _items[key] = task;
    notifyListeners();
  }

  /// Seçimi tam olarak [items] yapar.
  void replaceWith(Iterable<SelectedTask> items) {
    final next = <SelectionKey, Task>{
      for (final i in items) SelectionKey(i.task.id, i.day): i.task,
    };
    if (setEquals(next.keys.toSet(), _items.keys.toSet())) return;
    _items
      ..clear()
      ..addAll(next);
    notifyListeners();
  }

  void clear() {
    if (_items.isEmpty) return;
    _items.clear();
    notifyListeners();
  }

  /// Artık takvimde olmayan işleri düşürür (başka cihazdan silinen, geri
  /// alınan vb.). [isAlive] iş o gün hâlâ görünüyor mu sorusunu cevaplar.
  void prune(bool Function(Task task, DateTime day) isAlive) {
    final before = _items.length;
    _items.removeWhere((k, t) => !isAlive(t, k.day));
    if (_items.length != before) notifyListeners();
  }
}

/// Ctrl (Mac'te ⌘) basılı mı: tık seçime ekler/çıkarır, kutu seçime ekler.
bool get selectionModifierHeld {
  final keys = HardwareKeyboard.instance;
  return keys.isControlPressed || keys.isMetaPressed;
}
