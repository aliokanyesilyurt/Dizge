/// "İşi böl" kartları: bölme ve ara (plan `docs/isi-bol-plani.md` §4).
library;

import 'package:flutter/material.dart';

import '../../models/task.dart';
import '../../theme.dart';
import '../editor/editor_controls.dart';
import '../editor/time_rows.dart';

/// Böl kartının sonucu.
typedef SplitChoice = ({double hour, double length, bool keepEnd});

const List<double> _lengthPresets = [0.25, 0.5, 0.75, 1.0];

/// Böl kartını açar; vazgeçilirse null.
///
/// Kart işi **değiştirmiyor**, yalnız seçimi döndürüyor: geri alma ve kayıt
/// ekranın işi, diğer ızgara eylemleri gibi.
Future<SplitChoice?> showSplitSheet(
  BuildContext context, {
  required Task task,
  required double hour,
}) => showModalBottomSheet<SplitChoice>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (_) => _SplitSheet(task: task, hour: hour),
);

class _SplitSheet extends StatefulWidget {
  const _SplitSheet({required this.task, required this.hour});

  final Task task;
  final double hour;

  @override
  State<_SplitSheet> createState() => _SplitSheetState();
}

class _SplitSheetState extends State<_SplitSheet> {
  late double _hour = widget.hour;

  /// İlk bölmede 30 dk (16 Ekim kararı).
  double _length = kDefaultGapHours;

  /// Kımıldatılamaz işte (ders, randevu) bitiş yerinde kalır; esnek işte
  /// çalışma süresi korunur, iş kayar.
  late bool _keepEnd = widget.task.isFixed;

  /// Seçimin sonucu; olmuyorsa null. Asıl iş değişmesin diye kopyada
  /// deneniyor — kartın önizlemesi ile kaydedilen aynı hesaptan çıksın.
  Task? get _result {
    final copy = widget.task.copy();
    return copy.splitAt(_hour, _length, keepEnd: _keepEnd) ? copy : null;
  }

  String _endIf(bool keepEnd) {
    final copy = widget.task.copy();
    final ok = copy.splitAt(_hour, _length, keepEnd: keepEnd);
    return ok ? copy.endString : widget.task.endString;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final result = _result;
    final label = TextStyle(
      color: c.inkDim,
      fontSize: T.caption,
      fontWeight: FontWeight.w600,
    );

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(S.lg, 0, S.lg, S.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    "${Task.formatTime(_hour)}'den böl",
                    style: TextStyle(
                      color: c.ink,
                      fontSize: T.title,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () async {
                    final picked = await askHour(
                      context,
                      helpText: 'Nereden bölünsün?',
                      initial: _hour,
                    );
                    if (picked != null && mounted) {
                      setState(() => _hour = picked);
                    }
                  },
                  child: const Text('Saati değiştir'),
                ),
              ],
            ),
            const SizedBox(height: S.md),
            Text('Ara', style: label),
            const SizedBox(height: S.xs),
            Wrap(
              spacing: S.sm,
              runSpacing: S.sm,
              children: [
                for (final l in _lengthPresets)
                  ChoiceChipTile(
                    text: Task.formatDuration(l),
                    selected: _length == l,
                    onTap: () => setState(() => _length = l),
                  ),
                ChoiceChipTile(
                  text: _lengthPresets.contains(_length)
                      ? 'Özel…'
                      : Task.formatDuration(_length),
                  selected: !_lengthPresets.contains(_length),
                  onTap: () async {
                    // Saat seçici süre için de iş görüyor: "01:30" = 1,5 sa.
                    final picked = await askHour(
                      context,
                      helpText: 'Ara ne kadar? (sa:dk)',
                      initial: _length,
                    );
                    if (picked != null && picked > 0 && mounted) {
                      setState(() => _length = picked);
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: S.md),
            Text('Bitiş', style: label),
            const SizedBox(height: S.xs),
            Wrap(
              spacing: S.sm,
              runSpacing: S.sm,
              children: [
                ChoiceChipTile(
                  text: "${widget.task.endString}'te kalsın",
                  selected: _keepEnd,
                  onTap: () => setState(() => _keepEnd = true),
                ),
                ChoiceChipTile(
                  text: "${_endIf(false)}'a kaysın",
                  selected: !_keepEnd,
                  onTap: () => setState(() => _keepEnd = false),
                ),
              ],
            ),
            const SizedBox(height: S.md),
            // Önizleme: bölününce takvimde ne görüneceği.
            Text(
              result == null
                  ? 'Buradan bölünmüyor: her parça en az 15 dk olmalı.'
                  : '${result.segmentsString} · '
                        '${Task.formatDuration(result.durationHours)} çalışma',
              key: const ValueKey('split-preview'),
              style: TextStyle(
                color: result == null ? c.danger : c.inkDim,
                fontSize: T.body,
              ),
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
                  onPressed: result == null
                      ? null
                      : () => Navigator.pop<SplitChoice>(context, (
                          hour: _hour,
                          length: _length,
                          keepEnd: _keepEnd,
                        )),
                  child: const Text('Böl'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Aranın kartı: uzat, kısalt, birleştir.
///
/// Geri çağrılar işi değiştirip başarıyı döndürüyor; kart açık kalıp yeni
/// hâli gösteriyor. Birleştir kartı kapatıyor — ara artık yok.
Future<void> showGapSheet(
  BuildContext context, {
  required Task task,
  required int index,
  required bool Function(double length) onResize,
  required VoidCallback onMerge,
}) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  builder: (_) =>
      _GapSheet(task: task, index: index, onResize: onResize, onMerge: onMerge),
);

class _GapSheet extends StatefulWidget {
  const _GapSheet({
    required this.task,
    required this.index,
    required this.onResize,
    required this.onMerge,
  });

  final Task task;
  final int index;
  final bool Function(double length) onResize;
  final VoidCallback onMerge;

  @override
  State<_GapSheet> createState() => _GapSheetState();
}

class _GapSheetState extends State<_GapSheet> {
  static const double _step = 0.25;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final task = widget.task;
    final gaps = task.liveGaps;
    if (widget.index >= gaps.length) return const SizedBox.shrink();
    final gap = gaps[widget.index];
    final segs = task.segments;
    final from = segs[widget.index].$2;
    final to = segs[widget.index + 1].$1;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(S.lg, 0, S.lg, S.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Ara · ${Task.formatDuration(gap.length)}',
              style: TextStyle(
                color: c.ink,
                fontSize: T.title,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: S.xs),
            Text(
              '${Task.formatTime(from)} – ${Task.formatTime(to)} · '
              '${task.title.isEmpty ? 'Başlıksız' : task.title}',
              style: TextStyle(color: c.inkDim, fontSize: T.body),
            ),
            const SizedBox(height: S.lg),
            Wrap(
              spacing: S.sm,
              runSpacing: S.sm,
              children: [
                OutlinedButton(
                  onPressed: gap.length - _step < kMinPartHours - 1e-9
                      ? null
                      : () {
                          if (widget.onResize(gap.length - _step)) {
                            setState(() {});
                          }
                        },
                  child: const Text('−15 dk'),
                ),
                OutlinedButton(
                  onPressed: () {
                    if (widget.onResize(gap.length + _step)) setState(() {});
                  },
                  child: const Text('+15 dk'),
                ),
                FilledButton.icon(
                  icon: const Icon(Ic.arrowsInLineVertical, size: I.sm),
                  onPressed: () {
                    Navigator.pop(context);
                    widget.onMerge();
                  },
                  label: const Text('Birleştir'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
