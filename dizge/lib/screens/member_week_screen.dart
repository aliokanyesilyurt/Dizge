import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/member_calendar.dart';
import '../core/profile_directory.dart';
import '../core/proposals.dart';
import '../core/time_grid.dart';
import '../data/app_store.dart';
import '../models/group.dart';
import '../models/task.dart';
import '../theme.dart';
import '../widgets/proposal_sheets.dart';
import '../widgets/user_avatar.dart';

/// Bir grup üyesinin kişisel haftası, salt okunur (E1).
///
/// Ne kadarının görüneceğine üyenin kendisi karar verir ([VisibilityLevel]);
/// budama sunucuda yapılır, bu ekran yalnız geleni çizer. Düzenleme yok:
/// başkasının takvimine iş **önerilir** (E3). Boş alana dokunmak ya da
/// alttaki havuz şeridinden bir işi sürükleyip bırakmak "Öner" sayfasını
/// açar; bekleyen öneriler ızgarada saydam, kesik kenarlı durur.
class MemberWeekScreen extends ConsumerStatefulWidget {
  const MemberWeekScreen({
    super.key,
    required this.group,
    required this.member,
    this.initialMonday,
  });

  final Group group;
  final GroupMember member;

  /// Test için; verilmezse bu haftanın pazartesisi.
  final DateTime? initialMonday;

  @override
  ConsumerState<MemberWeekScreen> createState() => _MemberWeekScreenState();
}

class _MemberWeekScreenState extends ConsumerState<MemberWeekScreen> {
  static const _refreshEvery = Duration(minutes: 5);

  late DateTime _monday;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _monday = widget.initialMonday ?? mondayOf(DateTime.now());
    // Realtime bu veriyi taşıyamaz (dinleyenin satırı okuma izni yok); bu
    // yüzden ekran açıkken arada bir tazelenir.
    _timer = Timer.periodic(_refreshEvery, (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  MemberWeekQuery get _query => (groupId: widget.group.id, monday: _monday);

  void _refresh() {
    ref.invalidate(memberCalendarProvider(_query));
    ref.read(proposalsProvider.notifier).refresh();
  }

  void _propose(DateTime day, double hour, {Task? template}) =>
      showProposeSheet(
        context,
        groupId: widget.group.id,
        toUser: widget.member.userId,
        day: day,
        hour: hour,
        template: template,
      );

  void _shiftWeek(int weeks) => setState(
    () => _monday = Task.dayKey(_monday.add(Duration(days: 7 * weeks))),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final profile = ref.watch(profileProvider(widget.member.userId));
    final name = profile?.displayName ?? 'Bilinmiyor';
    final calendar = ref.watch(memberCalendarProvider(_query));
    final proposals = [
      for (final p in ref.watch(outgoingProposalsProvider))
        if (p.toUser == widget.member.userId) p,
    ];
    final pool = ref.watch(poolProvider);

    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        elevation: 0,
        iconTheme: IconThemeData(color: c.ink),
        titleSpacing: 0,
        title: Row(
          children: [
            UserAvatar(
              profile: profile,
              userId: widget.member.userId,
              size: I.lg,
            ),
            const SizedBox(width: S.sm),
            Flexible(
              child: Text(
                name,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Tazele',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          _WeekBar(
            monday: _monday,
            level: widget.member.visibility,
            onPrev: () => _shiftWeek(-1),
            onNext: () => _shiftWeek(1),
          ),
          if (calendar.valueOrNull case final cal? when cal.stale)
            _StaleNote(fetchedAt: cal.fetchedAt),
          Expanded(
            child: calendar.when(
              data: (cal) => _MemberGrid(
                monday: _monday,
                blocksByDay: [
                  for (var i = 0; i < 7; i++)
                    blocksWithProposals(
                      cal.entries.where(
                        (e) => e.userId == widget.member.userId,
                      ),
                      proposals,
                      _monday.add(Duration(days: i)),
                    ),
                ],
                onTapEmpty: _propose,
                onDropTask: (task, day, hour) =>
                    _propose(day, hour, template: task),
              ),
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => _ErrorNote(onRetry: _refresh),
            ),
          ),
          if (pool.isNotEmpty) _PoolStrip(tasks: pool),
        ],
      ),
    );
  }
}

class _WeekBar extends StatelessWidget {
  const _WeekBar({
    required this.monday,
    required this.level,
    required this.onPrev,
    required this.onNext,
  });

  final DateTime monday;
  final VisibilityLevel level;
  final VoidCallback onPrev;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final sunday = monday.add(const Duration(days: 6));
    String fmt(DateTime d) => '${d.day} ${kMonthNames[d.month - 1]}';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: S.sm),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Önceki hafta',
            onPressed: onPrev,
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Expanded(
            child: Text(
              '${fmt(monday)} – ${fmt(sunday)}',
              textAlign: TextAlign.center,
              style: TextStyle(color: c.ink, fontSize: T.strong),
            ),
          ),
          IconButton(
            tooltip: 'Sonraki hafta',
            onPressed: onNext,
            icon: const Icon(Icons.chevron_right_rounded),
          ),
          const SizedBox(width: S.xs),
          Tooltip(
            message: level.description,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: S.sm,
                vertical: S.xs,
              ),
              decoration: BoxDecoration(
                color: c.surfaceAlt,
                borderRadius: R.radiusPill,
              ),
              child: Text(
                level.label,
                style: TextStyle(color: c.inkDim, fontSize: T.caption),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StaleNote extends StatelessWidget {
  const _StaleNote({required this.fetchedAt});
  final DateTime fetchedAt;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final hh = fetchedAt.hour.toString().padLeft(2, '0');
    final mm = fetchedAt.minute.toString().padLeft(2, '0');
    return Padding(
      padding: const EdgeInsets.only(bottom: S.xs),
      child: Text(
        'Bağlantı yok · son güncelleme $hh:$mm',
        style: TextStyle(color: c.warning, fontSize: T.caption),
      ),
    );
  }
}

class _ErrorNote extends StatelessWidget {
  const _ErrorNote({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(S.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Takvim alınamadı.',
              style: TextStyle(color: c.ink, fontSize: T.strong),
            ),
            const SizedBox(height: S.xs),
            Text(
              'Bağlantıyı kontrol edip yeniden dene.',
              textAlign: TextAlign.center,
              style: TextStyle(color: c.inkDim, fontSize: T.body),
            ),
            const SizedBox(height: S.md),
            OutlinedButton(
              onPressed: onRetry,
              child: const Text('Yeniden dene'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Yedi sütunluk salt okunur ızgara.
///
/// Haftalık ızgara (`WeekTimeGrid`) yeniden kullanılmadı: o, sürükleme,
/// boyutlandırma ve on bir geri çağırmalı bir düzenleme yüzeyi. Burada
/// yalnız konum ve renk lazım.
class _MemberGrid extends StatefulWidget {
  const _MemberGrid({
    required this.monday,
    required this.blocksByDay,
    required this.onTapEmpty,
    required this.onDropTask,
  });

  final DateTime monday;
  final List<List<MemberBlock>> blocksByDay;
  final void Function(DateTime day, double hour) onTapEmpty;
  final void Function(Task task, DateTime day, double hour) onDropTask;

  @override
  State<_MemberGrid> createState() => _MemberGridState();
}

class _MemberGridState extends State<_MemberGrid> {
  static const _hourHeight = 44.0;
  static const _gutter = 40.0;

  // Gece saatleri boş geçer; açılışta sabah 8 hizası.
  final _scroll = ScrollController(initialScrollOffset: 8 * _hourHeight);

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final today = Task.dayKey(DateTime.now());

    return Column(
      children: [
        // Gün başlıkları
        Row(
          children: [
            const SizedBox(width: _gutter),
            for (var i = 0; i < 7; i++)
              Expanded(
                child: _DayHead(
                  day: widget.monday.add(Duration(days: i)),
                  isToday: widget.monday.add(Duration(days: i)) == today,
                ),
              ),
          ],
        ),
        Divider(height: 1, color: c.lineSoft),
        Expanded(
          child: SingleChildScrollView(
            controller: _scroll,
            child: SizedBox(
              height: 24 * _hourHeight,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: _gutter,
                    child: Stack(
                      children: [
                        for (var h = 1; h < 24; h++)
                          Positioned(
                            top: h * _hourHeight - 7,
                            right: S.xs,
                            child: Text(
                              '${h.toString().padLeft(2, '0')}:00',
                              style: TextStyle(
                                color: c.inkFaint,
                                fontSize: T.micro,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  for (var i = 0; i < 7; i++)
                    Expanded(
                      child: _DayColumn(
                        blocks: widget.blocksByDay[i],
                        hourHeight: _hourHeight,
                        onTapEmpty: (h) => widget.onTapEmpty(
                          widget.monday.add(Duration(days: i)),
                          h,
                        ),
                        onDropTask: (t, h) => widget.onDropTask(
                          t,
                          widget.monday.add(Duration(days: i)),
                          h,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DayHead extends StatelessWidget {
  const _DayHead({required this.day, required this.isToday});
  final DateTime day;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = isToday ? c.accent : c.inkDim;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: S.xs),
      child: Column(
        children: [
          Text(
            Repeat.weekdayShort[day.weekday - 1],
            style: TextStyle(color: color, fontSize: T.micro),
          ),
          Text(
            '${day.day}',
            style: TextStyle(
              color: isToday ? c.accent : c.ink,
              fontSize: T.strong,
              fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _DayColumn extends StatefulWidget {
  const _DayColumn({
    required this.blocks,
    required this.hourHeight,
    required this.onTapEmpty,
    required this.onDropTask,
  });

  final List<MemberBlock> blocks;
  final double hourHeight;
  final ValueChanged<double> onTapEmpty;
  final void Function(Task task, double hour) onDropTask;

  @override
  State<_DayColumn> createState() => _DayColumnState();
}

class _DayColumnState extends State<_DayColumn> {
  bool _hover = false;

  /// Dokunulan ya da bırakılan yerin saati: yarım saate oturur, işin süresi
  /// gün içinde kalacak şekilde kırpılır.
  double _hourAt(double dy, {double duration = 1}) {
    final raw = snapHour(dy / widget.hourHeight, minutes: 30);
    final latest = 24 - (duration <= 0 ? 1 : duration);
    return raw.clamp(0.0, latest).toDouble();
  }

  void _setHover(bool on) {
    if (_hover != on) setState(() => _hover = on);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final blocks = widget.blocks;
    final hourHeight = widget.hourHeight;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: _hover ? c.accentSoft : null,
        border: Border(left: BorderSide(color: c.gridColumnLine)),
      ),
      child: DragTarget<Task>(
        onWillAcceptWithDetails: (_) {
          _setHover(true);
          return true;
        },
        onLeave: (_) => _setHover(false),
        onAcceptWithDetails: (d) {
          _setHover(false);
          final box = context.findRenderObject() as RenderBox?;
          if (box == null) return;
          final local = box.globalToLocal(d.offset);
          widget.onDropTask(
            d.data,
            _hourAt(local.dy, duration: d.data.durationHours),
          );
        },
        builder: (context, _, _) => LayoutBuilder(
          builder: (context, box) {
            final laneWidth = box.maxWidth;
            return Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTapUp: (d) =>
                        widget.onTapEmpty(_hourAt(d.localPosition.dy)),
                  ),
                ),
                for (var h = 1; h < 24; h++)
                  Positioned(
                    top: h * hourHeight,
                    left: 0,
                    right: 0,
                    child: Divider(height: 1, color: c.gridHourLine),
                  ),
                for (final b in blocks)
                  Positioned(
                    top: b.start * hourHeight,
                    height: (b.end - b.start) * hourHeight,
                    left: laneWidth * b.lane / b.lanes,
                    width: laneWidth / b.lanes,
                    child: Padding(
                      padding: const EdgeInsets.all(S.hair),
                      child: switch (b.proposal) {
                        final p? => ProposalTile(
                          key: ValueKey('proposal-${p.id}'),
                          task: p.task,
                          badgeUserId: p.fromUser,
                        ),
                        null => MemberBlockTile(block: b),
                      },
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Önerilecek işlerin kaynağı: kendi havuzum. Uzun bas, sürükle, bir günün
/// üstüne bırak. Havuzdaki iş yerinde kalır — öneri bir kopya; kabul
/// edilmezse kaybolan bir şey olmasın.
class _PoolStrip extends StatelessWidget {
  const _PoolStrip({required this.tasks});
  final List<Task> tasks;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(top: BorderSide(color: c.lineSoft)),
      ),
      padding: const EdgeInsets.fromLTRB(S.sm, S.xs, S.sm, S.sm),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Havuzundan sürükle, bir saate bırak',
              style: TextStyle(color: c.inkDim, fontSize: T.caption),
            ),
            const SizedBox(height: S.xs),
            SizedBox(
              height: 36,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: tasks.length,
                separatorBuilder: (_, _) => const SizedBox(width: S.xs),
                itemBuilder: (context, i) {
                  final t = tasks[i];
                  final chip = Container(
                    padding: const EdgeInsets.symmetric(horizontal: S.sm),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: t.color.withValues(alpha: 0.16),
                      borderRadius: R.radiusPill,
                      border: Border.all(color: t.color.withValues(alpha: 0.5)),
                    ),
                    child: Text(
                      t.title.isEmpty ? 'Başlıksız' : t.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.ink, fontSize: T.caption),
                    ),
                  );
                  return LongPressDraggable<Task>(
                    data: t,
                    dragAnchorStrategy: pointerDragAnchorStrategy,
                    feedback: Material(
                      color: Colors.transparent,
                      child: Opacity(opacity: 0.9, child: chip),
                    ),
                    childWhenDragging: Opacity(opacity: 0.3, child: chip),
                    child: chip,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tek bir blok. Başlık gelmediyse "Meşgul" yazan gri, dokunulamaz bir kutu.
class MemberBlockTile extends StatelessWidget {
  const MemberBlockTile({super.key, required this.block});

  final MemberBlock block;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final entry = block.entry;

    if (!entry.hasTitle) {
      return IgnorePointer(
        child: Container(
          decoration: BoxDecoration(
            color: c.surfaceAlt,
            borderRadius: R.radiusXs,
            border: Border.all(color: c.line),
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: S.xs,
            vertical: S.hair,
          ),
          alignment: Alignment.topLeft,
          child: Text(
            'Meşgul',
            maxLines: 1,
            overflow: TextOverflow.clip,
            style: TextStyle(color: c.inkFaint, fontSize: T.micro),
          ),
        ),
      );
    }

    final tile = Container(
      decoration: BoxDecoration(
        color: c.accentSoft,
        borderRadius: R.radiusXs,
        border: Border(left: BorderSide(color: c.accent, width: 3)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: S.xs, vertical: S.hair),
      alignment: Alignment.topLeft,
      child: Text(
        entry.task.title,
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: c.ink, fontSize: T.micro),
      ),
    );

    if (!entry.hasDetails) return IgnorePointer(child: tile);
    return GestureDetector(
      onTap: () => _showDetails(context, block),
      child: tile,
    );
  }

  static void _showDetails(BuildContext context, MemberBlock b) {
    final task = b.entry.task;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        final c = context.colors;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(S.lg, 0, S.lg, S.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  task.title,
                  style: TextStyle(
                    color: c.ink,
                    fontSize: T.title,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: S.xs),
                Text(
                  '${Task.formatTime(b.start)} – ${Task.formatTime(b.end)}',
                  style: TextStyle(color: c.inkDim, fontSize: T.body),
                ),
                if (task.place.isNotEmpty) ...[
                  const SizedBox(height: S.xs),
                  Text(
                    task.place,
                    style: TextStyle(color: c.inkDim, fontSize: T.body),
                  ),
                ],
                if (task.note.isNotEmpty) ...[
                  const SizedBox(height: S.md),
                  Text(
                    task.note,
                    style: TextStyle(color: c.ink, fontSize: T.body),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
