/// Görev önerisinin (E3) üç yüzü: ızgaradaki saydam blok, alıcının karar
/// sayfası ve önerenin "Öner" sayfası.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/profile_directory.dart';
import '../core/proposals.dart';
import '../data/sync/supabase_api.dart';
import '../models/task.dart';
import '../models/task_proposal.dart';
import '../models/team.dart';
import '../theme.dart';
import 'editor/time_rows.dart';
import 'user_avatar.dart';

/// Izgarada bekleyen bir öneri: %55 opak, kesik kenarlı, köşesinde önerenin
/// rozeti (plan §6). Takvimdeki işlerden bir bakışta ayrılsın diye dolgu
/// soluk, kenar kesik — "henüz senin değil".
class ProposalTile extends ConsumerWidget {
  const ProposalTile({
    super.key,
    required this.task,
    required this.badgeUserId,
    this.onTap,
  });

  final Task task;

  /// Köşedeki rozetin sahibi: alıcının ızgarasında öneren, önerenin
  /// gördüğü üye takviminde yine öneren (yani kendisi).
  final String badgeUserId;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final profile = ref.watch(profileProvider(badgeUserId));
    final tile = Opacity(
      opacity: kProposalOpacity,
      child: CustomPaint(
        foregroundPainter: DashedBorder(color: task.color),
        child: Container(
          decoration: BoxDecoration(
            color: task.color.withValues(alpha: 0.18),
            borderRadius: R.radiusXs,
          ),
          padding: const EdgeInsets.fromLTRB(S.xs, S.hair, S.hair, S.hair),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  task.title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: c.ink, fontSize: T.micro),
                ),
              ),
              UserAvatar(profile: profile, userId: badgeUserId, size: I.xs),
            ],
          ),
        ),
      ),
    );
    return Semantics(
      button: onTap != null,
      label: 'Öneri: ${task.title}',
      child: onTap == null
          ? IgnorePointer(child: tile)
          : GestureDetector(onTap: onTap, child: tile),
    );
  }
}

/// Henüz takvime girmemiş bloğun kesik kenarı: öneri ve asistan taslağı.
class DashedBorder extends CustomPainter {
  const DashedBorder({required this.color});

  final Color color;

  static const _dash = 4.0;
  static const _gap = 3.0;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          const Radius.circular(R.xs),
        ).deflate(0.75),
      );
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + _dash), paint);
        d += _dash + _gap;
      }
    }
  }

  @override
  bool shouldRepaint(DashedBorder old) => old.color != color;
}

String _when(Task t) {
  final start = t.startHour ?? 0;
  final d = t.date;
  return '${d.day} ${kMonthNames[d.month - 1]} '
      '${Repeat.weekdayShort[d.weekday - 1]} · '
      '${Task.formatTime(start)} – ${Task.formatTime(start + t.durationHours)}';
}

String _errorText(Object e) => e is RemoteException ? e.message : '$e';

/// Alıcının karar sayfası: **Kabul et**, **Başka saate**, **Reddet**.
Future<void> showProposalDecisionSheet(
  BuildContext context,
  TaskProposal proposal,
) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (_) => _DecisionSheet(proposal: proposal),
);

class _DecisionSheet extends ConsumerStatefulWidget {
  const _DecisionSheet({required this.proposal});
  final TaskProposal proposal;

  @override
  ConsumerState<_DecisionSheet> createState() => _DecisionSheetState();
}

class _DecisionSheetState extends ConsumerState<_DecisionSheet> {
  bool _busy = false;

  Future<void> _run(Future<void> Function(ProposalsController c) action) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final nav = Navigator.of(context);
    setState(() => _busy = true);
    try {
      await action(ref.read(proposalsProvider.notifier));
      nav.pop();
    } catch (e) {
      if (mounted) setState(() => _busy = false);
      messenger?.showSnackBar(
        SnackBar(content: Text('Yanıt gönderilemedi: ${_errorText(e)}')),
      );
    }
  }

  Future<void> _moveElsewhere() async {
    final task = widget.proposal.task;
    final date = await showDatePicker(
      context: context,
      helpText: 'Hangi gün?',
      initialDate: task.date,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
    );
    if (date == null || !mounted) return;
    final hour = await askHour(
      context,
      helpText: 'Hangi saatte?',
      initial: task.startHour ?? 9,
    );
    if (hour == null || !mounted) return;
    final latest = 24 - task.durationHours;
    await _run(
      (c) => c.accept(
        widget.proposal,
        date: date,
        startHour: hour > latest ? latest : hour,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final p = widget.proposal;
    final task = p.task;
    final profile = ref.watch(profileProvider(p.fromUser));

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(S.lg, 0, S.lg, S.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                UserAvatar(profile: profile, userId: p.fromUser, size: I.lg),
                const SizedBox(width: S.sm),
                Expanded(
                  child: Text(
                    '${profile?.label ?? 'Bir üye'} öneriyor',
                    style: TextStyle(color: c.inkDim, fontSize: T.body),
                  ),
                ),
              ],
            ),
            const SizedBox(height: S.md),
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
              _when(task),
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
            const SizedBox(height: S.lg),
            Wrap(
              spacing: S.sm,
              runSpacing: S.sm,
              children: [
                FilledButton(
                  onPressed: _busy ? null : () => _run((c) => c.accept(p)),
                  child: const Text('Kabul et'),
                ),
                OutlinedButton(
                  onPressed: _busy ? null : _moveElsewhere,
                  child: const Text('Başka saate'),
                ),
                TextButton(
                  onPressed: _busy ? null : () => _run((c) => c.decline(p)),
                  child: const Text('Reddet'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Bekleyen bütün öneriler, alt alta (üst şeritteki "Gör" düğmesi).
Future<void> showIncomingProposals(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => const _IncomingList(),
    );

class _IncomingList extends ConsumerWidget {
  const _IncomingList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final list = ref.watch(incomingProposalsProvider);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(S.lg, 0, S.lg, S.sm),
              child: Text(
                'Görev önerileri',
                style: TextStyle(
                  color: c.ink,
                  fontSize: T.title,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.all(S.lg),
                child: Text(
                  'Bekleyen öneri yok.',
                  style: TextStyle(color: c.inkDim, fontSize: T.body),
                ),
              ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final p in list)
                    ListTile(
                      leading: UserAvatar(
                        profile: ref.watch(profileProvider(p.fromUser)),
                        userId: p.fromUser,
                        size: I.lg,
                      ),
                      title: Text(p.task.title),
                      subtitle: Text(_when(p.task)),
                      trailing: const Icon(Ic.caretRight),
                      onTap: () => showProposalDecisionSheet(context, p),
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

/// Önerenin sayfası: bir üyenin takvimine iş önermek.
///
/// [template] havuzdan sürüklenen işse başlığı ve rengi ondan gelir; boş
/// alana dokunulduysa null ve başlık yazılır. Gün ve saat bırakılan yerden.
Future<void> showProposeSheet(
  BuildContext context, {
  required String groupId,
  required String toUser,
  required DateTime day,
  required double hour,
  Task? template,
}) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (_) => _ProposeSheet(
    groupId: groupId,
    toUsers: [toUser],
    day: day,
    hour: hour,
    template: template,
  ),
);

/// Bir ekibe iş önermek (B3): ekipteki **her üyeye ayrı** bir öneri gider,
/// her biri kendi takviminde kabul eder, reddeder ya da taşır. Öneren
/// kendine önermez. Gün de seçilir — ekip satırından açılınca bırakılan bir
/// gün yok.
Future<void> showTeamProposeSheet(
  BuildContext context, {
  required String groupId,
  required Team team,
  required String? myId,
}) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (_) => _ProposeSheet(
    groupId: groupId,
    toUsers: [
      for (final m in team.members)
        if (m != myId) m,
    ],
    teamName: team.name,
    day: Task.dayKey(DateTime.now()),
    hour: 9,
  ),
);

class _ProposeSheet extends ConsumerStatefulWidget {
  const _ProposeSheet({
    required this.groupId,
    required this.toUsers,
    required this.day,
    required this.hour,
    this.template,
    this.teamName,
  });

  final String groupId;
  final List<String> toUsers;
  final DateTime day;
  final double hour;
  final Task? template;

  /// Doluysa öneri bir ekibe gidiyor: başlık ekibin adını taşır, gün seçilir.
  final String? teamName;

  @override
  ConsumerState<_ProposeSheet> createState() => _ProposeSheetState();
}

class _ProposeSheetState extends ConsumerState<_ProposeSheet> {
  late final _title = TextEditingController(text: widget.template?.title);
  late double _hour = widget.hour;
  late DateTime _day = widget.day;
  bool _busy = false;

  double get _duration {
    final d = widget.template?.durationHours ?? 1.0;
    return d <= 0 ? 1.0 : d;
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Task _build() {
    final t = widget.template;
    return Task(
      title: _title.text.trim(),
      note: t?.note ?? '',
      place: t?.place ?? '',
      color: t?.color ?? context.colors.accent,
      date: _day,
      startHour: _hour,
      durationHours: _duration,
    );
  }

  Future<void> _send() async {
    if (_title.text.trim().isEmpty) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final nav = Navigator.of(context);
    setState(() => _busy = true);
    // Kişi kişi gönderiliyor: biri düşse de ötekiler gitsin; sonunda kaçının
    // gittiği söylenir.
    final (sent, error) = await ref
        .read(proposalsProvider.notifier)
        .proposeMany(widget.groupId, widget.toUsers, _build());
    final total = widget.toUsers.length;
    if (sent == 0) {
      if (mounted) setState(() => _busy = false);
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            'Öneri gönderilemedi: ${error == null ? 'alıcı yok' : _errorText(error)}',
          ),
        ),
      );
      return;
    }
    nav.pop();
    messenger?.showSnackBar(
      SnackBar(
        content: Text(
          total == 1
              ? 'Öneri gönderildi; yanıt bekleniyor'
              : sent == total
              ? '$total kişiye önerildi; yanıtlar bekleniyor'
              : '$total kişiden $sent kişiye gönderilebildi',
        ),
      ),
    );
  }

  Future<void> _pickDay() async {
    final d = await showDatePicker(
      context: context,
      helpText: 'Hangi gün?',
      initialDate: _day,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
    );
    if (d == null || !mounted) return;
    setState(() => _day = Task.dayKey(d));
  }

  Future<void> _pickHour() async {
    final h = await askHour(context, helpText: 'Saat', initial: _hour);
    if (h == null || !mounted) return;
    final latest = 24 - _duration;
    setState(() => _hour = h > latest ? latest : h);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final team = widget.teamName;
    final profile = ref.watch(profileProvider(widget.toUsers.firstOrNull));
    final heading = team != null
        ? '$team ekibine öneri · ${widget.toUsers.length} kişi'
        : '${profile?.label ?? 'Üye'} için öneri';
    final when = _when(
      Task(
        title: '',
        color: c.accent,
        date: _day,
        startHour: _hour,
        durationHours: _duration,
      ),
    );

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(S.lg, 0, S.lg, S.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                heading,
                style: TextStyle(
                  color: c.ink,
                  fontSize: T.title,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: S.xs),
              Text(
                team != null
                    ? 'Her üyeye ayrı gider; takvimine ancak kabul ederse girer.'
                    : 'Takvimine ancak kabul ederse girer.',
                style: TextStyle(color: c.inkDim, fontSize: T.caption),
              ),
              const SizedBox(height: S.md),
              TextField(
                controller: _title,
                autofocus: widget.template == null,
                maxLength: 200,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _send(),
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Ne yapılacak?',
                  counterText: '',
                ),
              ),
              const SizedBox(height: S.sm),
              Wrap(
                spacing: S.sm,
                children: [
                  if (team != null)
                    TextButton.icon(
                      onPressed: _busy ? null : _pickDay,
                      icon: const Icon(Ic.calendar),
                      label: const Text('Gün'),
                    ),
                  TextButton.icon(
                    onPressed: _busy ? null : _pickHour,
                    icon: const Icon(Ic.clock),
                    label: Text(when),
                  ),
                ],
              ),
              const SizedBox(height: S.md),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  onPressed:
                      _busy ||
                          _title.text.trim().isEmpty ||
                          widget.toUsers.isEmpty
                      ? null
                      : _send,
                  child: const Text('Öner'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
