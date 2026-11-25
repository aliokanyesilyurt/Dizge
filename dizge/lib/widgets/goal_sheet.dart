import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/screen_shape.dart';
import '../data/app_store.dart';
import '../models/node.dart';
import '../models/task.dart' show kTaskColors;
import '../theme.dart';
import 'color_picker.dart';

/// Hedef kurma ve düzenleme sayfası (H1). [goal] null ise yeni hedef.
///
/// Adımlar tek bir metin alanında, her satır bir adım: YKS öğrencisi konu
/// listesini bir yerden kopyalayıp yapıştırabilsin, tek tek yazmasın. Sıra da
/// burada değişir — satırların yerini değiştirmek adımların sırasını değiştirir.
Future<Note?> showGoalSheet(BuildContext context, {Note? goal}) =>
    showModalBottomSheet<Note>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => GoalSheet(goal: goal),
    );

class GoalSheet extends ConsumerStatefulWidget {
  const GoalSheet({super.key, this.goal});

  final Note? goal;

  @override
  ConsumerState<GoalSheet> createState() => _GoalSheetState();
}

class _GoalSheetState extends ConsumerState<GoalSheet> {
  late final _title = TextEditingController(text: widget.goal?.title ?? '');
  late final _steps = TextEditingController(
    text: widget.goal?.goal?.steps.map((s) => s.title).join('\n') ?? '',
  );
  late Color _color = widget.goal?.goal?.color ?? kTaskColors[1];

  bool get _canSave => _title.text.trim().isNotEmpty;

  @override
  void dispose() {
    _title.dispose();
    _steps.dispose();
    super.dispose();
  }

  /// Satırlardan adımlar; adı değişmeyen adım **kimliğini korur**.
  ///
  /// Kimlik takvimdeki işi adıma bağlayan şey. Düzenlemede her adıma yeni
  /// kimlik verilseydi, sırayı değiştirmek bile bütün ilerlemeyi sıfırlardı.
  /// Adı değişen adım yeni sayılır: "Vektörler" artık "Kuvvet" ise eski işin
  /// ona sayılması yanlış olurdu.
  List<GoalStep> _parsedSteps() {
    final pool = [...?widget.goal?.goal?.steps];
    return [
      for (final s in Goal.parseLines(_steps.text))
        if (pool.indexWhere((p) => p.title == s.title) case final i when i >= 0)
          pool.removeAt(i)
        else
          s,
    ];
  }

  void _save() {
    if (!_canSave) return;
    final store = ref.read(appStoreProvider);
    final steps = _parsedSteps();
    final existing = widget.goal;
    if (existing == null) {
      final note = store.addGoal(
        _title.text,
        Goal(color: _color, steps: steps),
      );
      Navigator.pop(context, note);
    } else {
      store.updateGoal(
        existing,
        title: _title.text,
        goal: (existing.goal ?? Goal(color: _color)).copyWith(
          color: _color,
          steps: steps,
        ),
      );
      Navigator.pop(context, existing);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final label = Theme.of(context).textTheme.labelSmall;
    final count = Goal.parseLines(_steps.text).length;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        S.lg,
        0,
        S.lg,
        S.lg + sheetBottomInset(context),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.goal == null ? 'Yeni hedef' : 'Hedefi düzenle',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: S.md),
            TextField(
              key: const ValueKey('goal-title'),
              controller: _title,
              autofocus: widget.goal == null,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Hedef',
                hintText: 'Ör. YKS Fizik tekrarı',
              ),
            ),
            const SizedBox(height: S.lg),
            Text('Renk', style: label),
            const SizedBox(height: S.sm),
            ColorDots(
              colors: kTaskColors,
              names: kTaskColorNames,
              selected: _color,
              onPick: (col) => setState(() => _color = col),
            ),
            const SizedBox(height: S.lg),
            Text(count == 0 ? 'Adımlar' : 'Adımlar · $count', style: label),
            const SizedBox(height: S.xs),
            Text(
              'Her satır bir adım, yukarıdan aşağı sırayla. Konu listesini '
              'yapıştırabilirsin; baştaki numara ve işaretler atılır.',
              style: TextStyle(color: c.inkFaint, fontSize: T.caption),
            ),
            const SizedBox(height: S.sm),
            TextField(
              key: const ValueKey('goal-steps'),
              controller: _steps,
              minLines: 4,
              maxLines: 10,
              keyboardType: TextInputType.multiline,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'Vektörler\nKuvvet ve hareket\nNewton\'un yasaları',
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
                  onPressed: _canSave ? _save : null,
                  child: Text(widget.goal == null ? 'Kur' : 'Kaydet'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// İki katmanlı doluluk çubuğu (karar S2-A): biten kısım dolu, programa
/// yazılıp henüz yapılmamış kısım çizgili.
class GoalProgressBar extends StatelessWidget {
  const GoalProgressBar({
    super.key,
    required this.color,
    required this.done,
    required this.planned,
  });

  final Color color;

  /// 0–1 arası; [planned] bitenin **üstüne** eklenir.
  final double done;
  final double planned;

  static const _height = 10.0;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      label: 'Doluluk',
      value:
          '%${(done * 100).round()} bitti, '
          '%${(planned * 100).round()} programda',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(R.pill),
        child: SizedBox(
          height: _height,
          child: CustomPaint(
            painter: _BarPainter(
              track: c.lineSoft,
              color: color,
              done: done.clamp(0, 1),
              planned: planned.clamp(0, 1 - done.clamp(0, 1)),
            ),
            size: Size.infinite,
          ),
        ),
      ),
    );
  }
}

class _BarPainter extends CustomPainter {
  _BarPainter({
    required this.track,
    required this.color,
    required this.done,
    required this.planned,
  });

  final Color track;
  final Color color;
  final double done;
  final double planned;

  /// Çizgilerin aralığı.
  static const _stripe = 6.0;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = track);

    final doneW = size.width * done;
    final plannedRect = Rect.fromLTWH(
      doneW,
      0,
      size.width * planned,
      size.height,
    );
    if (plannedRect.width > 0) {
      canvas.drawRect(
        plannedRect,
        Paint()..color = color.withValues(alpha: 0.25),
      );
      canvas.save();
      canvas.clipRect(plannedRect);
      final line = Paint()
        ..color = color.withValues(alpha: 0.7)
        ..strokeWidth = 2;
      for (
        var x = plannedRect.left - size.height;
        x < plannedRect.right;
        x += _stripe
      ) {
        canvas.drawLine(
          Offset(x, size.height),
          Offset(x + size.height, 0),
          line,
        );
      }
      canvas.restore();
    }
    if (doneW > 0) {
      canvas.drawRect(
        Rect.fromLTWH(0, 0, doneW, size.height),
        Paint()..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.done != done ||
      old.planned != planned ||
      old.color != color ||
      old.track != track;
}
