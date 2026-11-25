import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../data/app_store.dart';
import '../models/habit.dart';
import '../models/task.dart' show kTaskColors;
import '../theme.dart';
import '../widgets/color_picker.dart';
import '../widgets/content_column.dart';
import '../widgets/habit_heatmap.dart';
import '../widgets/pressable.dart';
import '../widgets/undo_toast.dart';
import '../widgets/weekday_picker.dart';
import 'section_header.dart';
import 'task_list_scaffold.dart' show EmptyState;

/// Alışkanlık takibi: her alışkanlık için güncel seri (streak), tamamlanma
/// oranı ve GitHub tarzı ısı haritası. Esnek ritim (her gün / haftada N) destekli.
class HabitsScreen extends ConsumerWidget {
  const HabitsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final habits = ref.watch(habitsProvider);
    final store = ref.read(appStoreProvider);
    final activeStreaks = habits.where((h) => h.currentStreak > 0).length;

    return Scaffold(
      backgroundColor: c.bg,
      floatingActionButton: Pressable(
        child: FloatingActionButton(
          onPressed: () => _showAddHabit(context, store),
          child: const Icon(Ic.plus, size: I.lg),
        ),
      ),
      body: SafeArea(
        child: ContentColumn(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeader(
                title: 'Alışkanlıklar',
                subtitle: habits.isEmpty
                    ? 'Zinciri kurmaya başla'
                    : '${habits.length} alışkanlık · $activeStreaks aktif seri',
              ),
              Expanded(
                child: habits.isEmpty
                    ? const EmptyState(
                        icon: Ic.flameFill,
                        title: 'Henüz alışkanlık yok.',
                        text:
                            'Saati olmayan, haftada birkaç kez yeten işler '
                            'burada: spor, gitar, kod… Belli saatte tekrar '
                            'eden bir iş ise yeri Rutinler.',
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(
                          S.gutter,
                          S.xs,
                          S.gutter,
                          S.fabGap,
                        ),
                        itemCount: habits.length,
                        itemBuilder: (_, i) => _HabitCard(habit: habits[i]),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HabitCard extends ConsumerWidget {
  final Habit habit;
  const _HabitCard({required this.habit});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final store = ref.read(appStoreProvider);
    final today = DateTime.now();
    final doneToday = habit.isDoneOn(today);
    final streak = habit.currentStreak;
    final rate = habit.completionRate(30);

    return Container(
      margin: const EdgeInsets.only(bottom: S.md),
      padding: const EdgeInsets.all(S.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: R.radiusMd,
        border: Border.all(color: c.lineSoft),
        boxShadow: c.shadowSm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: habit.color,
                  borderRadius: R.radiusXs,
                ),
              ),
              const SizedBox(width: S.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      habit.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: c.ink,
                        fontSize: T.strong,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.2,
                      ),
                    ),
                    Text(
                      habit.isEveryDay
                          ? 'Her gün'
                          : 'Haftada ${habit.targetPerWeek}',
                      style: TextStyle(
                        color: c.inkFaint,
                        fontSize: T.micro,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              // Bugün işaretle
              _TodayButton(
                done: doneToday,
                color: habit.color,
                onTap: () => store.toggleHabit(habit, today),
              ),
              const SizedBox(width: S.hair),
              PopupMenuButton<String>(
                icon: Icon(Ic.dotsThree, size: I.md, color: c.inkFaint),
                tooltip: 'Seçenekler',
                color: c.surface,
                onSelected: (action) {
                  switch (action) {
                    case 'edit':
                      _showEditHabit(context, store, habit);
                      break;
                    case 'add_one':
                      final added = store.addHabitToPool(habit, count: 1);
                      offerUndo(
                        context,
                        '${habit.title} havuza eklendi',
                        () {
                          for (final t in added) {
                            store.removeTask(t);
                          }
                        },
                      );
                      break;
                    case 'add_calendar':
                      _showAddToDayDialog(context, store, habit);
                      break;
                    case 'add_all':
                      final added = store.addHabitToPool(habit);
                      offerUndo(
                        context,
                        'Havuza ${added.length} iş eklendi',
                        () {
                          for (final t in added) {
                            store.removeTask(t);
                          }
                        },
                      );
                      break;
                    case 'delete':
                      _confirmDelete(context, store, habit);
                      break;
                  }
                },
                itemBuilder: (context) {
                  final gap = store.habitPoolGap(habit);
                  return [
                    PopupMenuItem(
                      value: 'edit',
                      child: Row(
                        children: [
                          Icon(Ic.pencilSimple, size: I.sm, color: c.inkDim),
                          const SizedBox(width: S.sm),
                          const Expanded(child: Text('Düzenle')),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'add_one',
                      child: Row(
                        children: [
                          Icon(Ic.plus, size: I.sm, color: c.inkDim),
                          const SizedBox(width: S.sm),
                          const Expanded(child: Text('Havuza 1 adet ekle')),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'add_calendar',
                      child: Row(
                        children: [
                          Icon(Ic.calendarPlus, size: I.sm, color: c.inkDim),
                          const SizedBox(width: S.sm),
                          const Expanded(child: Text('Takvime ekle')),
                        ],
                      ),
                    ),
                    if (gap > 1)
                      PopupMenuItem(
                        value: 'add_all',
                        child: Row(
                          children: [
                            Icon(Ic.tray, size: I.sm, color: c.inkDim),
                            const SizedBox(width: S.sm),
                            Expanded(child: Text('Tüm açığı havuza ekle ($gap)')),
                          ],
                        ),
                      ),
                    const PopupMenuDivider(),
                    PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(Ic.trash, size: I.sm, color: c.danger),
                          const SizedBox(width: S.sm),
                          Text('Sil', style: TextStyle(color: c.danger)),
                        ],
                      ),
                    ),
                  ];
                },
              ),
            ],
          ),
          const SizedBox(height: S.lg),
          Row(
            children: [
              _Stat(
                icon: Ic.flameFill,
                value: '$streak',
                label: 'gün seri',
                color: streak > 0 ? c.warning : c.inkFaint,
              ),
              const SizedBox(width: S.xl),
              _Stat(
                icon: Ic.percent,
                value: '${(rate * 100).round()}',
                label: 'son 30 gün',
                color: habit.color,
              ),
            ],
          ),
          const SizedBox(height: S.lg),
          HabitHeatmap(
            habit: habit,
            onToggleDay: (day) => store.toggleHabit(habit, day),
          ),
          const SizedBox(height: S.lg),
          // Haftalık hedefi takvimde yere koymanın iki yolu (H4, H6): belli
          // günler seç → haftalık rutin; ya da açığı havuza düşür, sonra
          // günlere sürükle.
          WeekdayPicker(
            height: 32,
            selected: habit.weekdays,
            onChanged: (days) => store.setHabitWeekdays(habit, days),
          ),
          const SizedBox(height: S.md),
          _PoolButton(habit: habit, store: store),
        ],
      ),
    );
  }

  void _confirmDelete(BuildContext context, AppStore store, Habit h) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Alışkanlığı sil'),
        content: Text('"${h.title}" ve tüm geçmişi silinsin mi?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Sil', style: TextStyle(color: ctx.colors.danger)),
          ),
        ],
      ),
    );
    if (ok == true) store.removeHabit(h);
  }
}

/// Alışkanlığı havuza ya da doğrudan takvime tek tek veya topluca ekleme alanı.
class _PoolButton extends StatelessWidget {
  const _PoolButton({required this.habit, required this.store});

  final Habit habit;
  final AppStore store;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final gap = store.habitPoolGap(habit);

    return Wrap(
      spacing: S.sm,
      runSpacing: S.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Pressable(
          child: ShadButton.outline(
            size: ShadButtonSize.sm,
            onPressed: () {
              final added = store.addHabitToPool(habit, count: 1);
              offerUndo(
                context,
                '${habit.title} havuza eklendi',
                () {
                  for (final t in added) {
                    store.removeTask(t);
                  }
                },
              );
            },
            leading: const Icon(Ic.plus, size: I.sm),
            child: const Text('Havuza 1 ekle'),
          ),
        ),
        Pressable(
          child: ShadButton.outline(
            size: ShadButtonSize.sm,
            onPressed: () => _showAddToDayDialog(context, store, habit),
            leading: const Icon(Ic.calendarPlus, size: I.sm),
            child: const Text('Takvime ekle'),
          ),
        ),
        if (gap > 1)
          Pressable(
            child: ShadButton.ghost(
              size: ShadButtonSize.sm,
              onPressed: () {
                final added = store.addHabitToPool(habit);
                offerUndo(
                  context,
                  'Havuza ${added.length} iş eklendi',
                  () {
                    for (final t in added) {
                      store.removeTask(t);
                    }
                  },
                );
              },
              leading: const Icon(Ic.tray, size: I.sm),
              child: Text('Tümünü ekle ($gap)'),
            ),
          ),
        if (gap == 0)
          Padding(
            padding: const EdgeInsets.only(left: S.xs),
            child: Text(
              'Bu haftalık hedef tamamlandı',
              style: TextStyle(
                color: c.inkFaint,
                fontSize: T.micro,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
      ],
    );
  }
}

class _TodayButton extends StatelessWidget {
  final bool done;
  final Color color;
  final VoidCallback onTap;
  const _TodayButton({
    required this.done,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final onColor = inkOn(color);

    return GestureDetector(
      onTap: onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: AnimatedContainer(
          duration: Motion.base,
          curve: Motion.curve,
          padding: const EdgeInsets.symmetric(horizontal: S.md, vertical: S.sm),
          decoration: BoxDecoration(
            color: done ? color : c.hover,
            borderRadius: R.radiusSm,
            border: Border.all(color: done ? color : c.line),
            boxShadow: done ? c.shadowSm : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                done ? Ic.check : Ic.plus,
                size: I.sm,
                color: done ? onColor : c.inkDim,
              ),
              const SizedBox(width: S.xs),
              Text(
                'Bugün',
                style: TextStyle(
                  color: done ? onColor : c.inkDim,
                  fontSize: T.caption,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final Color color;
  const _Stat({
    required this.icon,
    required this.value,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return Row(
      children: [
        Icon(icon, size: I.md, color: color),
        const SizedBox(width: S.sm),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: T.headline,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(width: S.xs),
        Text(
          label,
          style: TextStyle(
            color: c.inkFaint,
            fontSize: T.micro,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

// --- Ekleme ve düzenleme akışları ------------------------------------------

void _showAddHabit(BuildContext context, AppStore store) {
  showDialog(
    context: context,
    builder: (_) => _HabitFormDialog(store: store),
  );
}

void _showEditHabit(BuildContext context, AppStore store, Habit habit) {
  showDialog(
    context: context,
    builder: (_) => _HabitFormDialog(store: store, habit: habit),
  );
}

void _showAddToDayDialog(BuildContext context, AppStore store, Habit habit) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final tomorrow = today.add(const Duration(days: 1));

  const weekDays = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];
  const months = [
    'Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran',
    'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık',
  ];

  String dayLabel(DateTime d) {
    final dOnly = DateTime(d.year, d.month, d.day);
    if (dOnly == today) return 'Bugün (${weekDays[d.weekday - 1]})';
    if (dOnly == tomorrow) return 'Yarın (${weekDays[d.weekday - 1]})';
    return '${d.day} ${months[d.month - 1]} (${weekDays[d.weekday - 1]})';
  }

  void place(DateTime day) {
    final task = store.placeHabitDraft(store.habitDraft(habit), day);
    offerUndo(
      context,
      '"${habit.title}" ${dayLabel(day)} takvimine eklendi',
      () => store.removeTask(task),
    );
  }

  // Hızlı seçim için günler: Bugün, Yarın ve bu haftanın kalan günleri
  final quickDays = <DateTime>[today, tomorrow];
  final monday = Habit.weekStart(today);
  for (var i = 0; i < 7; i++) {
    final d = monday.add(Duration(days: i));
    final dOnly = DateTime(d.year, d.month, d.day);
    if (dOnly.isAfter(tomorrow) &&
        !quickDays.any((q) => DateTime(q.year, q.month, q.day) == dOnly)) {
      quickDays.add(dOnly);
    }
  }

  showDialog(
    context: context,
    builder: (ctx) {
      final c = ctx.colors;
      return AlertDialog(
        title: Row(
          children: [
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: habit.color,
                borderRadius: R.radiusXs,
              ),
            ),
            const SizedBox(width: S.sm),
            const Expanded(
              child: Text(
                'Takvime ekle',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '"${habit.title}" hangi güne eklensin?',
                style: TextStyle(color: c.inkDim, fontSize: T.caption),
              ),
              const SizedBox(height: S.md),
              for (final d in quickDays)
                Padding(
                  padding: const EdgeInsets.only(bottom: S.xs),
                  child: InkWell(
                    onTap: () {
                      Navigator.pop(ctx);
                      place(d);
                    },
                    borderRadius: R.radiusSm,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: S.md,
                        vertical: S.sm,
                      ),
                      decoration: BoxDecoration(
                        color: c.surfaceAlt,
                        borderRadius: R.radiusSm,
                        border: Border.all(color: c.lineSoft),
                      ),
                      child: Row(
                        children: [
                          Icon(Ic.calendarCheck, size: I.sm, color: habit.color),
                          const SizedBox(width: S.sm),
                          Expanded(
                            child: Text(
                              dayLabel(d),
                              style: TextStyle(
                                color: c.ink,
                                fontSize: T.body,
                                fontWeight:
                                    DateTime(d.year, d.month, d.day) == today
                                        ? FontWeight.w600
                                        : FontWeight.normal,
                              ),
                            ),
                          ),
                          Icon(Ic.caretRight, size: I.xs, color: c.inkFaint),
                        ],
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: S.xs),
              OutlinedButton.icon(
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: ctx,
                    initialDate: today,
                    firstDate: today.subtract(const Duration(days: 30)),
                    lastDate: today.add(const Duration(days: 365)),
                  );
                  if (picked != null && ctx.mounted) {
                    Navigator.pop(ctx);
                    place(picked);
                  }
                },
                icon: const Icon(Ic.calendar, size: I.sm),
                label: const Text('Farklı bir tarih seç...'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Vazgeç'),
          ),
        ],
      );
    },
  );
}

class _HabitFormDialog extends StatefulWidget {
  final AppStore store;
  final Habit? habit;
  const _HabitFormDialog({required this.store, this.habit});

  @override
  State<_HabitFormDialog> createState() => _HabitFormDialogState();
}

class _HabitFormDialogState extends State<_HabitFormDialog> {
  late final TextEditingController _controller;
  late Color _color;
  late int _target;
  late final Set<int> _days;

  @override
  void initState() {
    super.initState();
    final h = widget.habit;
    _controller = TextEditingController(text: h?.title ?? '');
    _color = h?.color ?? kTaskColors.first;
    _target = h?.targetPerWeek ?? 3;
    _days = h != null ? {...h.weekdays} : {};
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isEdit = widget.habit != null;

    return AlertDialog(
      title: Text(isEdit ? 'Alışkanlığı düzenle' : 'Yeni alışkanlık'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _controller,
              autofocus: !isEdit,
              style: TextStyle(color: c.ink),
              decoration: const InputDecoration(hintText: 'Ör. Sabah koşusu'),
            ),
            const SizedBox(height: S.lg),
            Text('Renk', style: Theme.of(context).textTheme.labelSmall),
            const SizedBox(height: S.sm),
            ColorDots(
              colors: kTaskColors,
              names: kTaskColorNames,
              selected: _color,
              onPick: (color) => setState(() => _color = color),
            ),
            const SizedBox(height: S.lg),
            Text('Ritim', style: Theme.of(context).textTheme.labelSmall),
            const SizedBox(height: S.xs),
            Text(
              'Alışkanlık süreksiz olan iştir: haftada kaç kez yeteceğini sen '
              'söylersin. Her gün belli bir saatte yapılacak bir şey ise onu '
              'rutin olarak ekle.',
              style: TextStyle(color: c.inkFaint, fontSize: T.caption),
            ),
            const SizedBox(height: S.md),
            Row(
              children: [
                Text(
                  'Hedef',
                  style: TextStyle(color: c.inkDim, fontSize: T.body),
                ),
                Expanded(
                  child: Slider(
                    value: _target.toDouble(),
                    min: 1,
                    max: 7,
                    divisions: 6,
                    label: '$_target',
                    onChanged: (v) => setState(() {
                      _target = v.round();
                      if (_target < _days.length) _target = _days.length;
                    }),
                  ),
                ),
                Text(
                  _target >= 7 ? 'Her gün' : '$_target/hafta',
                  style: TextStyle(
                    color: c.ink,
                    fontSize: T.body,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: S.md),
            Text('Günler', style: Theme.of(context).textTheme.labelSmall),
            const SizedBox(height: S.xs),
            Text(
              'İstersen günleri seç: takvime o günlere saatsiz yazılır.',
              style: TextStyle(color: c.inkFaint, fontSize: T.caption),
            ),
            const SizedBox(height: S.sm),
            WeekdayPicker(
              height: 32,
              selected: _days,
              onChanged: (days) => setState(() {
                _days
                  ..clear()
                  ..addAll(days);
                if (_days.length > _target) _target = _days.length;
              }),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Vazgeç'),
        ),
        ElevatedButton(
          onPressed: () {
            final title = _controller.text.trim();
            if (title.isEmpty) return;
            if (widget.habit == null) {
              final habit = Habit(
                title: title,
                color: _color,
                targetPerWeek: _target,
              );
              widget.store.addHabit(habit);
              if (_days.isNotEmpty) {
                widget.store.setHabitWeekdays(habit, {..._days});
              }
            } else {
              final h = widget.habit!;
              final oldTitle = h.title;
              h.title = title;
              h.color = _color;
              h.targetPerWeek = _target;
              widget.store.updateHabit(h);
              widget.store.setHabitWeekdays(h, {..._days});
              if (oldTitle != title) {
                final routine = widget.store.habitRoutine(h);
                if (routine != null) {
                  routine.title = title;
                  routine.color = _color;
                  widget.store.updateTask(routine);
                }
              }
            }
            Navigator.pop(context);
          },
          child: Text(isEdit ? 'Kaydet' : 'Ekle'),
        ),
      ],
    );
  }
}
