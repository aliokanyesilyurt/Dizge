import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/profile_directory.dart';
import '../core/screen_shape.dart';
import '../core/teams.dart';
import '../data/sync/supabase_api.dart';
import '../models/group.dart';
import '../models/team.dart';
import '../theme.dart';
import '../widgets/color_picker.dart';
import '../widgets/proposal_sheets.dart';
import '../widgets/skeleton.dart';
import '../widgets/user_avatar.dart';

/// Ekibin rengi: seçildiyse o, yoksa kimlikten türeyen kararlı renk.
Color teamColorOf(Team team) => team.color == null
    ? avatarColorFor(team.id)
    : decodePaletteColor(team.color!);

String _errorText(Object e) => e is RemoteException ? e.message : '$e';

/// Grup sayfasındaki "Ekipler" bölümü (B2).
///
/// Discord'daki rol–kanal gibi: kişi birden çok ekipte olabilir, kendisi
/// katılıp ayrılabilir; sahip herkesi koyup çıkarabilir ve ekip kurar.
class GroupTeamsSection extends ConsumerWidget {
  const GroupTeamsSection({
    super.key,
    required this.group,
    required this.members,
    required this.myId,
  });

  final Group group;
  final List<GroupMember> members;
  final String? myId;

  bool get _isOwner => group.isOwnedBy(myId);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final teams = ref.watch(teamsProvider(group.id));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Ekipler',
                style: TextStyle(
                  color: c.ink,
                  fontSize: T.title,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (_isOwner)
              TextButton.icon(
                onPressed: () => _showTeamEditor(context),
                icon: const Icon(Ic.plus, size: I.sm),
                label: const Text('Ekip kur'),
              ),
          ],
        ),
        const SizedBox(height: S.xs),
        Text(
          'Ekibe bağlanan işi yalnız ekibin üyeleri ve grubun sahibi görür.',
          style: TextStyle(color: c.inkDim, fontSize: T.body),
        ),
        const SizedBox(height: S.sm),
        teams.when(
          // Taste T6: liste yüklenirken döngü değil, listenin şekli.
          loading: () => const Padding(
            padding: EdgeInsets.all(S.md),
            child: SkeletonList(rows: 2),
          ),
          // Göç 09 çalışmadan da grup sayfası açılmalı; burası yalnız söyler.
          error: (e, _) => Text(
            'Ekipler henüz açılmadı.',
            style: TextStyle(color: c.inkFaint, fontSize: T.body),
          ),
          data: (list) => list.isEmpty
              ? Text(
                  _isOwner
                      ? 'Henüz ekip yok. "Ekip kur" ile başla.'
                      : 'Henüz ekip yok.',
                  style: TextStyle(color: c.inkFaint, fontSize: T.body),
                )
              : Column(
                  children: [
                    for (final t in list)
                      _TeamTile(
                        team: t,
                        myId: myId,
                        onOpen: () => _showTeamSheet(context, t),
                        onToggleMe: myId == null
                            ? null
                            : () => _run(
                                context,
                                () => ref
                                    .read(teamActionsProvider)
                                    .setMember(t, myId!, !t.has(myId)),
                              ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  Future<void> _run(BuildContext context, Future<void> Function() job) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await job();
    } catch (e) {
      messenger?.showSnackBar(
        SnackBar(content: Text('Olmadı: ${_errorText(e)}')),
      );
    }
  }

  Future<void> _showTeamEditor(BuildContext context, {Team? team}) =>
      showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (_) => _TeamEditor(group: group, team: team),
      );

  Future<void> _showTeamSheet(BuildContext context, Team team) =>
      showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (_) => _TeamSheet(
          group: group,
          teamId: team.id,
          members: members,
          myId: myId,
          onEdit: (t) => _showTeamEditor(context, team: t),
        ),
      );
}

class _TeamTile extends ConsumerWidget {
  const _TeamTile({
    required this.team,
    required this.myId,
    required this.onOpen,
    required this.onToggleMe,
  });

  final Team team;
  final String? myId;
  final VoidCallback onOpen;
  final VoidCallback? onToggleMe;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final directory = ref.watch(profileDirectoryProvider);
    final shown = team.members.take(4).toList();
    final mine = team.has(myId);

    return InkWell(
      onTap: onOpen,
      borderRadius: R.radiusSm,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: S.sm),
        child: Row(
          children: [
            Container(
              width: S.md,
              height: S.md,
              decoration: BoxDecoration(
                color: teamColorOf(team),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: S.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    team.name,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: c.ink,
                      fontSize: T.body,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    '${team.members.length} kişi',
                    style: TextStyle(color: c.inkFaint, fontSize: T.caption),
                  ),
                ],
              ),
            ),
            for (final id in shown)
              Padding(
                padding: const EdgeInsets.only(left: S.xs),
                child: UserAvatar(
                  profile: directory[id],
                  userId: id,
                  size: I.lg,
                ),
              ),
            const SizedBox(width: S.sm),
            if (onToggleMe != null)
              TextButton(
                onPressed: onToggleMe,
                child: Text(mine ? 'Ayrıl' : 'Katıl'),
              ),
          ],
        ),
      ),
    );
  }
}

/// Ekibin ayrıntısı: üyeler (sahip koyup çıkarır), "Ekibe iş öner",
/// sahipse düzenle/sil.
class _TeamSheet extends ConsumerWidget {
  const _TeamSheet({
    required this.group,
    required this.teamId,
    required this.members,
    required this.myId,
    required this.onEdit,
  });

  final Group group;
  final String teamId;
  final List<GroupMember> members;
  final String? myId;
  final ValueChanged<Team> onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final directory = ref.watch(profileDirectoryProvider);
    final team = ref
        .watch(teamsProvider(group.id))
        .valueOrNull
        ?.where((t) => t.id == teamId)
        .firstOrNull;
    if (team == null) return const SizedBox(height: S.xxl);
    final isOwner = group.isOwnedBy(myId);
    final others = team.members.where((m) => m != myId).length;

    Future<void> run(Future<void> Function() job) async {
      final messenger = ScaffoldMessenger.maybeOf(context);
      try {
        await job();
      } catch (e) {
        messenger?.showSnackBar(
          SnackBar(content: Text('Olmadı: ${_errorText(e)}')),
        );
      }
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(S.lg, 0, S.lg, S.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: S.md,
                  height: S.md,
                  decoration: BoxDecoration(
                    color: teamColorOf(team),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: S.sm),
                Expanded(
                  child: Text(
                    team.name,
                    style: TextStyle(
                      color: c.ink,
                      fontSize: T.title,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (isOwner) ...[
                  IconButton(
                    tooltip: 'Düzenle',
                    onPressed: () {
                      Navigator.pop(context);
                      onEdit(team);
                    },
                    icon: const Icon(Ic.pencilSimple, size: I.md),
                  ),
                  IconButton(
                    tooltip: 'Ekibi sil',
                    onPressed: () async {
                      Navigator.pop(context);
                      await run(
                        () => ref.read(teamActionsProvider).delete(team),
                      );
                    },
                    icon: Icon(Ic.trash, size: I.md, color: c.danger),
                  ),
                ],
              ],
            ),
            const SizedBox(height: S.sm),
            Text(
              isOwner
                  ? 'Ekipte olanları işaretle.'
                  : 'Ekibe kendin katılıp ayrılabilirsin.',
              style: TextStyle(color: c.inkDim, fontSize: T.caption),
            ),
            const SizedBox(height: S.xs),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final m in members)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: team.has(m.userId),
                      // Sahip herkesi, üye yalnız kendini değiştirir — sunucu
                      // da aynı kuralla reddediyor (`set_team_member`).
                      onChanged: isOwner || m.userId == myId
                          ? (on) => run(
                              () => ref
                                  .read(teamActionsProvider)
                                  .setMember(team, m.userId, on ?? false),
                            )
                          : null,
                      secondary: UserAvatar(
                        profile: directory[m.userId],
                        userId: m.userId,
                        size: I.xl,
                      ),
                      title: Text(
                        directory[m.userId]?.label ?? 'Üye',
                        style: TextStyle(color: c.ink, fontSize: T.body),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: S.md),
            FilledButton.icon(
              onPressed: others == 0
                  ? null
                  : () {
                      Navigator.pop(context);
                      showTeamProposeSheet(
                        context,
                        groupId: group.id,
                        team: team,
                        myId: myId,
                      );
                    },
              icon: const Icon(Ic.paperPlaneTilt, size: I.sm),
              label: Text(
                others == 0 ? 'Ekipte senden başka kimse yok' : 'Ekibe iş öner',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ekip kurma ve düzenleme: ad ve renk.
class _TeamEditor extends ConsumerStatefulWidget {
  const _TeamEditor({required this.group, this.team});

  final Group group;
  final Team? team;

  @override
  ConsumerState<_TeamEditor> createState() => _TeamEditorState();
}

class _TeamEditorState extends ConsumerState<_TeamEditor> {
  late final _name = TextEditingController(text: widget.team?.name ?? '');
  late int? _color = widget.team?.color;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty || _busy) return;
    setState(() => _busy = true);
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final actions = ref.read(teamActionsProvider);
    try {
      final team = widget.team;
      if (team == null) {
        await actions.create(widget.group.id, name, color: _color);
      } else {
        await actions.update(team.copyWith(name: name, color: _color));
      }
      nav.pop();
    } catch (e) {
      if (mounted) setState(() => _busy = false);
      messenger?.showSnackBar(
        SnackBar(content: Text('Kaydedilemedi: ${_errorText(e)}')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = Theme.of(context).textTheme.labelSmall;
    final color = _color;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        S.lg,
        0,
        S.lg,
        S.lg + sheetBottomInset(context),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.team == null ? 'Yeni ekip' : 'Ekibi düzenle',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: S.md),
          TextField(
            key: const ValueKey('team-name'),
            controller: _name,
            autofocus: widget.team == null,
            maxLength: Team.maxName,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _save(),
            decoration: const InputDecoration(
              labelText: 'Ekip adı',
              hintText: 'Ör. Tasarım',
              counterText: '',
            ),
          ),
          const SizedBox(height: S.md),
          Text('Renk', style: label),
          const SizedBox(height: S.sm),
          ColorDots(
            colors: kAvatarColors,
            names: kAvatarColorNames,
            selected: color == null ? null : decodePaletteColor(color),
            preview: ColorPreview.avatar,
            normalize: quantizePaletteColor,
            onPick: (col) => setState(() => _color = encodePaletteColor(col)),
          ),
          const SizedBox(height: S.lg),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Vazgeç'),
              ),
              const SizedBox(width: S.sm),
              FilledButton(
                onPressed: _busy || _name.text.trim().isEmpty ? null : _save,
                child: Text(widget.team == null ? 'Kur' : 'Kaydet'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
