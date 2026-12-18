/// Ekranın seçimini alt ağaca dağıtan kapsam (çoklu seçim planı §5).
library;

import 'package:flutter/widgets.dart';

import '../../core/task_selection.dart';

/// Bir ekranın [TaskSelection]'ı. Bloklar, satırlar ve ızgaralar seçimi
/// buradan okur; seçim değişince yalnız ona bakanlar yeniden kurulur.
///
/// Kapsam yoksa (ör. bir parçayı tek başına kuran test) seçim de yok:
/// Ctrl + tık eski tık gibi davranır, kutu çizilmez.
class SelectionScope extends InheritedNotifier<TaskSelection> {
  const SelectionScope({
    super.key,
    required TaskSelection selection,
    this.marquee = true,
    required super.child,
  }) : super(notifier: selection);

  /// Kutu çizerek seçim açık mı. Kalem modunda kapalı: orada farenin sol
  /// tuşu yazıyor.
  final bool marquee;

  /// Seçim ve kapsamın kendisi; değişince [context] yeniden kurulur.
  static SelectionScope? maybeScopeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SelectionScope>();

  /// Seçim; değişince [context] yeniden kurulur.
  static TaskSelection? maybeOf(BuildContext context) =>
      maybeScopeOf(context)?.notifier;

  /// Seçim, bağımlılık kurmadan (olay işleyicileri için).
  static TaskSelection? read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<SelectionScope>()?.notifier;

  @override
  bool updateShouldNotify(SelectionScope oldWidget) =>
      oldWidget.marquee != marquee || super.updateShouldNotify(oldWidget);
}
