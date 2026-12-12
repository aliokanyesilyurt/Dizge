/// Ekranların ortak kalem hedefleri (kalem planı §6, K3).
///
/// Bir güne saatsiz iş, saatli iş, havuza iş: aynı yanıt birden çok ekranda
/// geçiyor (haftalık gün başlığı, aylık hücre, yıllık gün, liste ekranları).
/// Her biri kendi kopyasını yazsaydı önizleme etiketi ekrandan ekrana
/// başka okunurdu.
library;

import 'package:flutter/widgets.dart';

import '../core/ink_logic.dart';
import '../core/time_grid.dart';
import '../data/app_store.dart';
import '../models/task.dart';
import 'ink_layer.dart';

const _days = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];
const _months = [
  'Oca',
  'Şub',
  'Mar',
  'Nis',
  'May',
  'Haz',
  'Tem',
  'Ağu',
  'Eyl',
  'Eki',
  'Kas',
  'Ara',
];

/// "Sal 15 Ara": önizlemede yazının gideceği gün.
String inkDayLabel(DateTime day) =>
    '${_days[day.weekday - 1]} ${day.day} ${_months[day.month - 1]}';

/// Kalemle açılan işin kategorisi: hızlı eklemeyle aynı seçim (kendi
/// kategorisi varsa ilk o).
TaskCategory _category() => AppData.categories.firstWhere(
  (x) => !x.isPreset,
  orElse: () => AppData.categories.first,
);

VoidCallback _undoAdd(AppStore store, Task task) =>
    () => store.removeTask(task);

/// Bir güne saatli ya da saatsiz iş ekler; geri almayı döndürür.
VoidCallback inkAddTask(
  AppStore store,
  String title, {
  required DateTime day,
  double? startHour,
  double duration = 1,
}) {
  final cat = _category();
  final task = Task(
    title: title,
    color: cat.color,
    categoryName: cat.name,
    date: Task.dayKey(day),
    startHour: startHour,
    durationHours: duration,
  );
  store.addTask(task);
  return _undoAdd(store, task);
}

/// O güne saatsiz iş (gün başlığı, saatsiz şerit, aylık/yıllık gün).
InkTextHandler inkUntimedDay(AppStore store, DateTime day) =>
    (drop) => InkProposal(
      where: '${inkDayLabel(day)} · saatsiz',
      commit: (text) => inkAddTask(store, text, day: day),
    );

/// Havuza iş.
InkTextHandler inkPool(AppStore store) =>
    (drop) => InkProposal(
      where: 'Havuz',
      commit: (text) => _undoAdd(store, store.addToPool(text)),
    );

/// Saatli iş ekleyip geri almayı döndüren işlem.
typedef InkTimedAdd =
    VoidCallback Function(
      String title,
      DateTime day,
      double startHour,
      double duration,
    );

/// [store]'a saatli iş ekleyen [InkTimedAdd].
InkTimedAdd inkTimedAdd(AppStore store) =>
    (title, day, start, duration) => inkAddTask(
      store,
      title,
      day: day,
      startHour: start,
      duration: duration,
    );

/// Saat ızgarası: [dayAt] yatay konumdan günü verir, saat ve süre yazının
/// dikey alanından gelir (§6).
InkTextHandler inkTimedGrid(
  InkTimedAdd add, {
  required GridMetrics metrics,
  required DateTime Function(Offset local) dayAt,
}) => (drop) {
  final day = dayAt(drop.localStart);
  final slot = inkTimedSlot(
    top: drop.localBounds.top,
    bottom: drop.localBounds.bottom,
    metrics: metrics,
    finger: drop.finger,
  );
  return InkProposal(
    where:
        '${inkDayLabel(day)} · ${Task.formatTime(slot.start)}–'
        '${Task.formatTime(slot.start + slot.duration)}',
    commit: (text) => add(text, day, slot.start, slot.duration),
  );
};
