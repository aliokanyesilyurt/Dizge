/// Asistanın arayüzü (asistan planı §8): komutu kopyala, cevabı yapıştır,
/// taslağı onayla. Onaylanana dek takvime hiçbir şey yazılmaz.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../core/assistant.dart';
import '../core/assistant_controller.dart';
import '../core/group_context.dart';
import '../core/navigation_controller.dart';
import '../core/special_days.dart';
import '../data/app_store.dart';
import '../models/task.dart';
import '../theme.dart';
import 'ink_field.dart';
import 'undo_toast.dart';

/// Taslak varsa listesiyle, yoksa komut adımıyla açılır.
Future<void> showAssistantSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _AssistantSheet(),
    );

/// Seçili taslakları kaydeder, tek "Geri al" sunar.
void _accept(BuildContext context, WidgetRef ref) {
  final count = ref.read(assistantProvider).selected.length;
  if (count == 0) return;
  final undo = ref.read(assistantProvider.notifier).accept();
  offerUndo(
    context,
    '$count kayıt eklendi',
    undo,
    // Toplu ekleme: haftaya göz gezdirmek tek işten uzun sürer.
    duration: const Duration(seconds: 10),
  );
}

class _AssistantSheet extends ConsumerStatefulWidget {
  const _AssistantSheet();

  @override
  ConsumerState<_AssistantSheet> createState() => _AssistantSheetState();
}

class _AssistantSheetState extends ConsumerState<_AssistantSheet> {
  final _request = TextEditingController();
  final _reply = TextEditingController();

  late bool _review = !ref.read(assistantProvider).isEmpty;
  bool _copied = false;
  String? _error;

  @override
  void dispose() {
    _request.dispose();
    _reply.dispose();
    super.dispose();
  }

  Future<void> _copy() async {
    final prompt = assistantPrompt(
      request: _request.text,
      now: DateTime.now(),
      categories: AppData.categories,
      tasksOn: ref.read(appStoreProvider).tasksForDate,
    );
    try {
      await Clipboard.setData(ClipboardData(text: prompt));
    } catch (_) {
      if (mounted) setState(() => _error = 'Panoya kopyalanamadı.');
      return;
    }
    if (!mounted) return;
    setState(() {
      _copied = true;
      _error = null;
    });
  }

  /// Alan boşsa panodan alır, doluysa yazılanı okur.
  Future<void> _load() async {
    if (_reply.text.trim().isEmpty) {
      String? text;
      try {
        text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
      } catch (_) {
        // Tarayıcı pano iznini vermeyebilir; alan elle yapıştırmaya açık.
      }
      if (!mounted) return;
      if (text == null || text.trim().isEmpty) {
        setState(
          () => _error =
              'Panodan metin alınamadı. Cevabı kopyala ya da alana elle '
              'yapıştır.',
        );
        return;
      }
      _reply.text = text;
    }
    try {
      ref.read(assistantProvider.notifier).load(_reply.text);
    } on FormatException catch (e) {
      // Alan boşalıyor: düğme yine panodan alsın, düzeltilmiş cevap tek
      // dokunuşla gelsin.
      _reply.clear();
      setState(() => _error = e.message);
      return;
    }
    _reply.clear();
    // Hayaletler arkadaki haftada dursun.
    ref.read(navigationProvider.notifier).go(AppSection.week);
    setState(() {
      _review = true;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final state = ref.watch(assistantProvider);
    final review = _review && !state.isEmpty;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        decoration: BoxDecoration(
          color: c.surfaceAlt,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(R.lg)),
          boxShadow: c.shadowLg,
        ),
        // Yazı alanları ve onay kutuları kendi yüzeyini ister.
        child: Material(
          type: MaterialType.transparency,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              S.xl,
              S.md,
              S.xl,
              S.xl + MediaQuery.paddingOf(context).bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: I.xl,
                    height: S.xs,
                    decoration: BoxDecoration(
                      color: c.line,
                      borderRadius: R.radiusPill,
                    ),
                  ),
                ),
                const SizedBox(height: S.lg),
                Text(
                  review ? 'Taslak' : 'Asistan',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: S.xs),
                if (review) ..._reviewBody(c, state) else ..._composeBody(c),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // --- 1. adım: komut ve cevap ------------------------------------------------

  List<Widget> _composeBody(AppPalette c) => [
    Flexible(
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _hint(
              'Programını anlat, komutu kopyala ve Claude, ChatGPT ya da '
              'kullandığın sohbete yapıştır. Ders programının ekran '
              'görüntüsünü orada ekleyebilirsin.',
            ),
            const SizedBox(height: S.lg),
            InkField(
              controller: _request,
              builder: (context, keyboardType, focus) => TextField(
                key: const ValueKey('assistant-request'),
                controller: _request,
                focusNode: focus,
                keyboardType: keyboardType ?? TextInputType.multiline,
                textCapitalization: TextCapitalization.sentences,
                minLines: 3,
                maxLines: 6,
                onChanged: (_) {
                  if (_copied) setState(() => _copied = false);
                },
                decoration: const InputDecoration(
                  hintText:
                      'Hafta içi 9–17 iş, salı ve perşembe 19:00 spor, '
                      'pazar annemi arıyorum',
                ),
              ),
            ),
            const SizedBox(height: S.sm),
            FilledButton.icon(
              onPressed: _copy,
              icon: Icon(_copied ? Ic.check : Ic.copy, size: I.sm),
              label: Text(_copied ? 'Kopyalandı' : 'Komutu kopyala'),
            ),
            const SizedBox(height: S.sm),
            _hint(
              'Komuta kategori adların ve $kAssistantBusyDays günlük dolu '
              'saatlerin eklenir; işlerinin adı eklenmez.',
            ),
            const SizedBox(height: S.xl),
            TextField(
              key: const ValueKey('assistant-reply'),
              controller: _reply,
              minLines: 2,
              maxLines: 5,
              autocorrect: false,
              enableSuggestions: false,
              style: const TextStyle(
                fontFamily: kMonoFamily,
                fontSize: T.caption,
              ),
              onChanged: (_) => setState(() => _error = null),
              decoration: const InputDecoration(
                hintText: 'Sohbetin verdiği JSON',
              ),
            ),
            if (_error case final error?) ...[
              const SizedBox(height: S.sm),
              Semantics(
                liveRegion: true,
                child: Text(
                  error,
                  style: TextStyle(color: c.danger, fontSize: T.body),
                ),
              ),
            ],
            const SizedBox(height: S.sm),
            Wrap(
              spacing: S.sm,
              children: [
                OutlinedButton(
                  onPressed: _load,
                  child: Text(
                    _reply.text.trim().isEmpty
                        ? 'Panodan yapıştır'
                        : 'Taslağı göster',
                  ),
                ),
                if (!ref.watch(assistantProvider).isEmpty)
                  TextButton(
                    onPressed: () => setState(() => _review = true),
                    child: const Text('Taslağa dön'),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  ];

  // --- 2. adım: taslak --------------------------------------------------------

  List<Widget> _reviewBody(AppPalette c, AssistantState state) {
    final issues = ref.watch(assistantIssuesProvider);
    final group = ref.watch(groupContextProvider).active;
    final count = state.selected.length;
    final controller = ref.read(assistantProvider.notifier);
    return [
      _hint(
        'Onaylamadan takvime hiçbir şey eklenmez.'
        '${group == null ? '' : ' Kayıtlar "${group.name}" grubuna girer.'}',
      ),
      if (state.question case final q?) ...[
        const SizedBox(height: S.md),
        Text(
          'Sohbet soruyor: $q',
          style: TextStyle(color: c.ink, fontSize: T.body),
        ),
      ],
      const SizedBox(height: S.sm),
      Flexible(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final d in state.drafts)
              _DraftRow(
                key: ValueKey('assistant-row-${d.id}'),
                draft: d,
                issue: issues[d.id],
                onChanged: (v) => controller.select(d.id, v),
              ),
            if (state.skipped.isNotEmpty) ...[
              const SizedBox(height: S.md),
              Text(
                'Okunamayanlar',
                style: TextStyle(
                  color: c.inkDim,
                  fontSize: T.caption,
                  fontWeight: FontWeight.w600,
                ),
              ),
              for (final s in state.skipped)
                Padding(
                  padding: const EdgeInsets.only(top: S.xs),
                  child: _hint(s),
                ),
            ],
          ],
        ),
      ),
      const SizedBox(height: S.md),
      SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: S.sm,
          runSpacing: S.sm,
          children: [
            TextButton(
              onPressed: () {
                controller.clear();
                Navigator.pop(context);
              },
              child: const Text('Taslağı at'),
            ),
            TextButton(
              onPressed: () => setState(() => _review = false),
              child: const Text('Yeniden yapıştır'),
            ),
            FilledButton(
              onPressed: count == 0
                  ? null
                  : () {
                      _accept(context, ref);
                      Navigator.pop(context);
                    },
              child: Text(count == 0 ? 'Ekle' : '$count kaydı ekle'),
            ),
          ],
        ),
      ),
    ];
  }

  Widget _hint(String text) => Text(
    text,
    style: TextStyle(
      color: context.colors.inkDim,
      fontSize: T.caption,
      height: 1.4,
    ),
  );
}

/// Taslağın listedeki satırı: kutu, ne, ne zaman ve varsa uyarısı.
class _DraftRow extends StatelessWidget {
  const _DraftRow({
    super.key,
    required this.draft,
    required this.issue,
    required this.onChanged,
  });

  final AssistantDraft draft;
  final DraftIssue? issue;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final task = draft.tasks.firstOrNull;
    final color = draft.habit?.color ?? task!.color;
    final category = task == null || task.special ? '' : task.categoryName;
    final details = [
      if (category.isNotEmpty) categoryLabel(category),
      if (task != null && task.place.isNotEmpty) task.place,
    ].join(' · ');

    return CheckboxListTile(
      value: draft.selected,
      onChanged: (v) => onChanged(v ?? false),
      controlAffinity: ListTileControlAffinity.leading,
      contentPadding: EdgeInsets.zero,
      dense: true,
      secondary: Icon(
        switch (draft.kind) {
          DraftKind.task => task!.isRoutine ? Ic.repeat : Ic.calendar,
          DraftKind.pool => Ic.tray,
          DraftKind.special => specialKindIcon(task!.specialKind),
          DraftKind.habit => Ic.flameFill,
        },
        size: I.md,
        color: color,
      ),
      title: Text(
        draft.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: c.ink,
          fontSize: T.strong,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            details.isEmpty ? draft.when : '${draft.when} · $details',
            style: TextStyle(color: c.inkDim, fontSize: T.caption),
          ),
          if (issue case final issue?)
            Text(
              issue.text,
              style: TextStyle(
                color: issue.clash ? c.danger : c.inkDim,
                fontSize: T.caption,
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
    );
  }
}

/// Haftanın altındaki taslak şeridi; taslak yoksa hiç yer kaplamaz.
class AssistantBar extends ConsumerWidget {
  const AssistantBar({super.key, required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(assistantProvider);
    if (state.isEmpty) return const SizedBox.shrink();
    final c = context.colors;
    final issues = ref.watch(assistantIssuesProvider);
    final count = state.selected.length;
    final clashes = state.selected
        .where((d) => issues[d.id]?.clash ?? false)
        .length;

    return Container(
      key: const ValueKey('assistant-bar'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: S.lg, vertical: S.xs),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(top: BorderSide(color: c.lineSoft)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Taslak · $count kayıt'
              '${clashes == 0 ? '' : ' · $clashes çakışma'}',
              maxLines: 2,
              style: TextStyle(
                color: c.ink,
                fontSize: T.body,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ShadButton.ghost(
            size: ShadButtonSize.sm,
            onPressed: onOpen,
            child: const Text('Liste'),
          ),
          ShadButton(
            size: ShadButtonSize.sm,
            enabled: count > 0,
            onPressed: () => _accept(context, ref),
            child: const Text('Ekle'),
          ),
        ],
      ),
    );
  }
}
