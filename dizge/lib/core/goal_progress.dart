import '../models/node.dart';
import '../models/task.dart';

/// Bir hedef adımının durumu (H3). Saklanmıyor; her seferinde işlerden okunur.
enum GoalStepState {
  /// Henüz programa yazılmadı (ya da işi havuza düştü / silindi).
  waiting,

  /// İşi takvimde, yapılmayı bekliyor.
  planned,

  /// İşi tamamlandı.
  done,
}

class StepStatus {
  const StepStatus(this.step, this.state, [this.task]);

  final GoalStep step;
  final GoalStepState state;

  /// Adımın takvimdeki işi; bekleyen adımda null.
  final Task? task;
}

/// Hedefin doluluğu: iki katman (karar S2-A). Biten koyu, programdaki
/// çizgili çizilir; ikisinin toplamı "planlanmış" kısmı verir.
class GoalProgress {
  const GoalProgress(this.steps);

  final List<StepStatus> steps;

  int get total => steps.length;
  int get done => steps.where((s) => s.state == GoalStepState.done).length;
  int get planned =>
      steps.where((s) => s.state == GoalStepState.planned).length;

  /// Sıradaki adım: sırada ilk bekleyen. Hepsi yazıldıysa null.
  GoalStep? get next =>
      steps.where((s) => s.state == GoalStepState.waiting).firstOrNull?.step;

  bool get finished => total > 0 && done == total;

  double get doneFraction => total == 0 ? 0 : done / total;
  double get plannedFraction => total == 0 ? 0 : planned / total;
}

/// [goal] notunun adımlarını [tasks] içinden bulup durumlarını çıkarır.
///
/// Bir adımın birden çok işi olabilir (iş kopyalandı, eski cihazdan iki kez
/// yazıldı). Biri bittiyse adım bitmiş sayılır; yoksa takvimdeki herhangi
/// biri onu "programda" yapar. Havuzdaki iş sayılmaz: havuz "henüz bir güne
/// koymadım" demek.
GoalProgress progressOf(Note goal, Iterable<Task> tasks) {
  final byStep = <String, List<Task>>{};
  for (final t in tasks) {
    if (t.goalId != goal.id || t.stepId == null || t.inPool) continue;
    (byStep[t.stepId!] ??= []).add(t);
  }
  return GoalProgress([
    for (final step in goal.goal?.steps ?? const <GoalStep>[])
      _statusOf(step, byStep[step.id] ?? const []),
  ]);
}

StepStatus _statusOf(GoalStep step, List<Task> tasks) {
  if (tasks.isEmpty) return StepStatus(step, GoalStepState.waiting);
  for (final t in tasks) {
    if (t.completedOn.isNotEmpty) {
      return StepStatus(step, GoalStepState.done, t);
    }
  }
  final first = [...tasks]..sort((a, b) => a.date.compareTo(b.date));
  return StepStatus(step, GoalStepState.planned, first.first);
}

/// Adımın takvimdeki işinin başlığı: "Fizik · Newton'un yasaları". Hedef adı
/// başta, çünkü haftalık ızgaradaki dar blokta görünen kısım baştaki kısım.
String stepTaskTitle(Note goal, GoalStep step) =>
    goal.title.isEmpty ? step.title : '${goal.title} · ${step.title}';
