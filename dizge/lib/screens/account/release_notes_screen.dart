/// Hesap → Sürüm → Yenilikler: her sürümün getirdiği ve sırada bekleyenler
/// (`docs/yenilikler-plani.md`).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_version.dart';
import '../../core/notes_seen_controller.dart';
import '../../core/release_notes.dart';
import '../../theme.dart';
import 'account_tiles.dart';

/// Hesap'taki satır. Görülmemiş not varsa başlığın yanında nokta.
class ReleaseNotesTile extends ConsumerWidget {
  const ReleaseNotesTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    ref.watch(notesSeenProvider);
    final unseen = ref.read(notesSeenProvider.notifier).hasUnseen;
    final newest = kReleaseNotes.first;

    return Stack(
      children: [
        ActionTile(
          icon: Ic.sparkle,
          title: 'Yenilikler',
          subtitle: '${newest.version} · ${newest.date}',
          onTap: () {
            ref.read(notesSeenProvider.notifier).markSeen();
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const ReleaseNotesScreen(),
              ),
            );
          },
        ),
        if (unseen)
          Positioned(
            top: S.md,
            right: S.md,
            child: Container(
              key: const ValueKey('notes-unseen'),
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: c.accent,
                shape: BoxShape.circle,
              ),
            ),
          ),
      ],
    );
  }
}

class ReleaseNotesScreen extends StatelessWidget {
  const ReleaseNotesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    const current = AppVersion.current;

    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        elevation: 0,
        iconTheme: IconThemeData(color: c.ink),
        title: const Text(
          'Yenilikler',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(S.lg),
            children: [
              const GroupLabel('Sırada'),
              _Section(
                title: 'Sonraki sürümde',
                subtitle: 'Bitti, henüz sürüme girmedi',
                initiallyOpen: true,
                children: [for (final n in kNextNotes) _NoteRow(n)],
              ),
              const SizedBox(height: S.sm),
              _Section(
                title: 'Planlandı',
                subtitle: 'Planı yazıldı, henüz yapılmadı',
                initiallyOpen: true,
                children: [for (final t in kPlannedNotes) _NoteRow.plain(t)],
              ),
              const SizedBox(height: S.xl),
              const GroupLabel('Çıkan sürümler'),
              for (var i = 0; i < kReleaseNotes.length; i++) ...[
                _Section(
                  title: kReleaseNotes[i].version,
                  subtitle: kReleaseNotes[i].date,
                  badge: _badgeFor(kReleaseNotes[i], current),
                  initiallyOpen: i < 2,
                  children: [
                    for (final n in kReleaseNotes[i].items) _NoteRow(n),
                    if (kReleaseNotes[i].footnote != null)
                      Padding(
                        padding: const EdgeInsets.only(top: S.xs),
                        child: Text(
                          kReleaseNotes[i].footnote!,
                          style: TextStyle(
                            color: c.inkFaint,
                            fontSize: T.caption,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: S.sm),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static String? _badgeFor(ReleaseNote note, AppVersion current) {
    if (current.isDev) return null;
    if (note.build == current.build) return 'Bu cihazda';
    if (note.build > current.build) return 'Yeni';
    return null;
  }
}

/// Açılıp kapanan bir sürüm (ya da "Sırada" kümesi).
class _Section extends StatefulWidget {
  const _Section({
    required this.title,
    required this.subtitle,
    required this.children,
    this.badge,
    this.initiallyOpen = false,
  });

  final String title;
  final String subtitle;
  final String? badge;
  final bool initiallyOpen;
  final List<Widget> children;

  @override
  State<_Section> createState() => _SectionState();
}

class _SectionState extends State<_Section> {
  late bool _open = widget.initiallyOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AccountCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () => setState(() => _open = !_open),
            child: Row(
              children: [
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: widget.title,
                          style: TextStyle(
                            color: c.ink,
                            fontSize: T.strong,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        TextSpan(
                          text: '  ·  ${widget.subtitle}',
                          style: TextStyle(
                            color: c.inkFaint,
                            fontSize: T.caption,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (widget.badge != null) ...[
                  _Tag(widget.badge!, c.accent),
                  const SizedBox(width: S.sm),
                ],
                Icon(
                  _open ? Ic.caretUp : Ic.caretDown,
                  size: I.sm,
                  color: c.inkFaint,
                ),
              ],
            ),
          ),
          if (_open) ...[const SizedBox(height: S.sm), ...widget.children],
        ],
      ),
    );
  }
}

class _NoteRow extends StatelessWidget {
  const _NoteRow(Note this.note) : text = null;
  const _NoteRow.plain(String this.text) : note = null;

  final Note? note;
  final String? text;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final n = note;
    final color = switch (n?.kind) {
      NoteKind.added => c.accent,
      NoteKind.improved => c.secondary,
      NoteKind.fixed => c.warning,
      null => c.inkFaint,
    };

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: S.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 64,
            child: n == null
                ? Padding(
                    padding: const EdgeInsets.only(top: S.xs),
                    child: Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                    ),
                  )
                : Align(
                    alignment: Alignment.centerLeft,
                    child: _Tag(n.kind.label, color),
                  ),
          ),
          Expanded(
            child: Text(
              n?.text ?? text!,
              style: TextStyle(color: c.inkDim, fontSize: T.body),
            ),
          ),
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, this.color);

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: S.xs, vertical: S.hair),
    decoration: BoxDecoration(
      borderRadius: R.radiusPill,
      border: Border.all(color: color.withValues(alpha: 0.6)),
    ),
    child: Text(
      text,
      style: TextStyle(
        color: color,
        fontSize: T.micro,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}
