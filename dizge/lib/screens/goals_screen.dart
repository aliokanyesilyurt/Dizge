import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/goal_progress.dart';
import '../data/app_store.dart';
import '../models/node.dart';
import '../models/task.dart';
import '../theme.dart';
import '../widgets/goal_sheet.dart';
import '../widgets/pressable.dart';
import '../widgets/quick_add_sheet.dart';
import 'section_header.dart';
import 'task_list_scaffold.dart' show EmptyState;

/// Hedefler (H1): sıralı adımları olan büyük görevler.
///
/// Adım bir onay kutusu değil. Adım **programa yazılınca** doluluk artar,
/// takvimde tamamlanınca biter. İlerleme hiçbir yerde ayrıca tutulmuyor;
/// her çizimde işlerden okunuyor ([progressOf]).
class GoalsScreen extends ConsumerStatefulWidget {
  const GoalsScreen({super.key});

  @override
  ConsumerState<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends ConsumerState<GoalsScreen> {
  /// Biten hedefler gizli, silinmiyor; bu anahtar onları geri getirir.
  bool _showFinished = false;

  final Set<String> _expanded = {};

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final store = ref.watch(appStoreProvider);
    final goals = ref.watch(goalsProvider);
    final entries = [for (final g in goals) (g, progressOf(g, store.tasks))];
    final active = [
      for (final e in entries)
        if (!e.$2.finished) e,
    ];
    final finished = [
      for (final e in entries)
        if (e.$2.finished) e,
    ];
    final shown = [...active, if (_showFinished) ...finished];

    return Scaffold(
      backgroundColor: c.bg,
      floatingActionButton: Pressable(
        child: FloatingActionButton(
          tooltip: 'Yeni hedef',
          onPressed: () => showGoalSheet(context),
          child: const Icon(Ic.plus, size: I.lg),
        ),
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(
              title: 'Hedefler',
              subtitle: goals.isEmpty
                  ? 'Adımları programa yazdıkça dolar'
                  : '${active.length} sürüyor'
                        '${finished.isEmpty ? '' : ' · ${finished.length} bitti'}',
            ),
            Expanded(
              child: goals.isEmpty
                  ? EmptyState(
                      icon: Ic.target,
                      title: 'Henüz hedef yok.',
                      text:
                          'Büyük bir işi sıralı adımlara böl. Her adımı '
                          'programa yazdıkça hedef dolar.',
                      actionLabel: 'Hedef kur',
                      onAction: () => showGoalSheet(context),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(
                        S.gutter,
                        S.xs,
                        S.gutter,
                        S.fabGap,
                      ),
                      children: [
                        for (final (goal, progress) in shown)
                          Padding(
                            padding: const EdgeInsets.only(bottom: S.md),
                            child: GoalCard(
                              key: ValueKey(goal.id),
                              goal: goal,
                              progress: progress,
                              expanded: _expanded.contains(goal.id),
                              onToggle: () => setState(
                                () => _expanded.contains(goal.id)
                                    ? _expanded.remove(goal.id)
                                    : _expanded.add(goal.id),
                              ),
                            ),
                          ),
                        if (finished.isNotEmpty)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: () => setState(
                                () => _showFinished = !_showFinished,
                              ),
                              icon: Icon(
                                _showFinished ? Ic.caretUp : Ic.caretDown,
                                size: I.sm,
                              ),
                              label: Text(
                                _showFinished
                                    ? 'Biten hedefleri gizle'
                                    : 'Biten hedefleri göster '
                                          '(${finished.length})',
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Adımı programa yazmak: hızlı ekleme, başlığı ve rengi hazır (H2).
Future<void> scheduleStep(BuildContext context, Note goal, GoalStep step) =>
    showQuickAdd(context, date: DateTime.now(), goal: goal, step: step);

class GoalCard extends ConsumerWidget {
  const GoalCard({
    super.key,
    required this.goal,
    required this.progress,
    required this.expanded,
    required this.onToggle,
  });

  final Note goal;
  final GoalProgress progress;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final color = goal.goal?.color ?? c.accent;
    final next = progress.next;

    return Material(
      color: c.surface,
      borderRadius: BorderRadius.circular(R.lg),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onToggle,
        child: Padding(
          padding: const EdgeInsets.all(S.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: S.md,
                    height: S.md,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: S.sm),
                  Expanded(
                    child: Text(
                      goal.title.isEmpty ? 'Adsız hedef' : goal.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: c.ink,
                        fontSize: T.title,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    '${progress.done} / ${progress.total}',
                    style: TextStyle(
                      color: c.inkDim,
                      fontSize: T.body,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: S.md),
              GoalProgressBar(
                color: color,
                done: progress.doneFraction,
                planned: progress.plannedFraction,
              ),
              const SizedBox(height: S.md),
              if (progress.total == 0)
                Text(
                  'Adım yok. Düzenleyip adımları ekle.',
                  style: TextStyle(color: c.inkFaint, fontSize: T.caption),
                )
              else if (progress.finished)
                Row(
                  children: [
                    Icon(Ic.check, size: I.sm, color: c.accent),
                    const SizedBox(width: S.xs),
                    Text(
                      'Tamamlandı',
                      style: TextStyle(color: c.accent, fontSize: T.body),
                    ),
                  ],
                )
              else if (next == null)
                Text(
                  'Bütün adımlar programda.',
                  style: TextStyle(color: c.inkDim, fontSize: T.body),
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: 'Sıradaki: ',
                              style: TextStyle(color: c.inkFaint),
                            ),
                            TextSpan(
                              text: next.title,
                              style: TextStyle(color: c.ink),
                            ),
                          ],
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: T.body),
                      ),
                    ),
                    const SizedBox(width: S.sm),
                    FilledButton.tonal(
                      onPressed: () => scheduleStep(context, goal, next),
                      child: const Text('Programa ekle'),
                    ),
                  ],
                ),
              if (expanded) ...[
                const SizedBox(height: S.md),
                Divider(height: 1, color: c.lineSoft),
                const SizedBox(height: S.sm),
                for (final (i, s) in progress.steps.indexed)
                  _StepRow(index: i + 1, goal: goal, status: s, color: color),
                const SizedBox(height: S.sm),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton.icon(
                      onPressed: () => _confirmDelete(context, ref),
                      icon: const Icon(Ic.trash, size: I.sm),
                      label: const Text('Sil'),
                    ),
                    const SizedBox(width: S.xs),
                    TextButton.icon(
                      onPressed: () => showGoalSheet(context, goal: goal),
                      icon: const Icon(Ic.pencilSimple, size: I.sm),
                      label: const Text('Düzenle'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hedef silinsin mi?'),
        content: const Text(
          'Adımların takvimdeki işleri yerinde kalır; yalnız hedef kartı '
          'silinir.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
    if (ok == true) ref.read(appStoreProvider).removeGoal(goal);
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.index,
    required this.goal,
    required this.status,
    required this.color,
  });

  final int index;
  final Note goal;
  final StepStatus status;
  final Color color;

  static const _months = [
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

  static String _hm(double h) {
    final m = (h * 60).round();
    return '${(m ~/ 60).toString().padLeft(2, '0')}:'
        '${(m % 60).toString().padLeft(2, '0')}';
  }

  /// "bekliyor" · "Çar 14:00" · "✓ 12 Eki".
  String _label() {
    final t = status.task;
    switch (status.state) {
      case GoalStepState.waiting:
        return 'bekliyor';
      case GoalStepState.planned:
        final d = t!.date;
        final day = Repeat.weekdayShort[d.weekday - 1];
        final h = t.startHour;
        return h == null
            ? '$day ${d.day} ${_months[d.month - 1]}'
            : '$day ${_hm(h)}';
      case GoalStepState.done:
        final d = t!.completedOn.reduce((a, b) => a.isAfter(b) ? a : b);
        return '✓ ${d.day} ${_months[d.month - 1]}';
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final state = status.state;
    final done = state == GoalStepState.done;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: S.xs),
      child: Row(
        children: [
          SizedBox(
            width: I.lg,
            child: Text(
              '$index',
              style: TextStyle(
                color: c.inkFaint,
                fontSize: T.caption,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          Expanded(
            child: Text(
              status.step.title,
              style: TextStyle(
                color: done ? c.inkDim : c.ink,
                fontSize: T.body,
                decoration: done ? TextDecoration.lineThrough : null,
              ),
            ),
          ),
          const SizedBox(width: S.sm),
          Text(
            _label(),
            style: TextStyle(
              color: switch (state) {
                GoalStepState.waiting => c.inkFaint,
                GoalStepState.planned => color,
                GoalStepState.done => c.accent,
              },
              fontSize: T.caption,
            ),
          ),
          if (state == GoalStepState.waiting)
            IconButton(
              tooltip: 'Bu adımı programa ekle',
              visualDensity: VisualDensity.compact,
              onPressed: () => scheduleStep(context, goal, status.step),
              icon: Icon(Ic.calendar, size: I.sm, color: c.inkDim),
            ),
        ],
      ),
    );
  }
}
