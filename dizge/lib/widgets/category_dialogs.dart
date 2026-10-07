/// Kategori ekleme, düzenleme ve silme pencereleri (E3).
///
/// İş düzenleyici ile Hesap → Görünüm → Kategoriler aynı pencereleri
/// kullanıyor: iki yerde ayrı ayrı yazılsaydı biri "Sil"i, öteki "Varsayılana
/// dön"ü unuturdu.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/app_store.dart';
import '../models/task.dart';
import '../theme.dart';

/// Yeni özel kategori sorar ve ekler. Aynı adda biri zaten varsa onu döndürür.
Future<TaskCategory?> addCategoryFlow(
  BuildContext context,
  WidgetRef ref,
) async {
  final result = await showDialog<_EditResult>(
    context: context,
    builder: (_) => const _CategoryDialog(),
  );
  final added = result?.saved;
  if (added == null) return null;
  final existing = AppData.categories
      .where((c) => c.name == added.name || c.label == added.name)
      .firstOrNull;
  if (existing != null) return existing;
  ref.read(appStoreProvider).addCategory(added);
  return added;
}

/// Var olan bir kategoriyi düzenler. Özelse silmeyi de sunar.
///
/// Silinirse `true` döner: çağıran, seçili kategori o idiyse seçimi
/// bırakabilsin diye.
Future<bool> editCategoryFlow(
  BuildContext context,
  WidgetRef ref,
  TaskCategory category,
) async {
  final result = await showDialog<_EditResult>(
    context: context,
    builder: (_) => _CategoryDialog(category: category),
  );
  if (result == null) return false;
  final store = ref.read(appStoreProvider);
  if (result.deleted) {
    if (!context.mounted) return false;
    final ok = await _confirmDelete(context, category);
    if (!ok) return false;
    store.removeCategory(category.name);
    return true;
  }
  if (result.saved != null) store.updateCategory(result.saved!);
  return false;
}

Future<bool> _confirmDelete(BuildContext context, TaskCategory category) async {
  final count = TaskRepository.all
      .where((t) => t.categoryName == category.name)
      .length;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('${category.label} silinsin mi?'),
      content: Text(
        count == 0
            ? 'Bu kategoride iş yok.'
            : 'Bu kategorideki $count iş adını ve rengini korur.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Vazgeç'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Sil'),
        ),
      ],
    ),
  );
  return ok ?? false;
}

class _EditResult {
  const _EditResult.saved(TaskCategory this.saved) : deleted = false;
  const _EditResult.deleted() : saved = null, deleted = true;

  final TaskCategory? saved;
  final bool deleted;
}

class _CategoryDialog extends StatefulWidget {
  const _CategoryDialog({this.category});

  /// null => yeni kategori.
  final TaskCategory? category;

  @override
  State<_CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends State<_CategoryDialog> {
  late final TextEditingController _ctrl;
  late Color _picked;

  TaskCategory? get _cat => widget.category;

  TaskCategory? get _preset => _cat == null
      ? null
      : kPresetCategories.where((p) => p.name == _cat!.name).firstOrNull;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: _cat?.label ?? '');
    _picked = _cat?.color ?? kTaskColors.first;
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _save() {
    final t = _ctrl.text.trim();
    if (t.isEmpty) return;
    final cat = _cat;
    if (cat == null) {
      Navigator.pop(context, _EditResult.saved(TaskCategory(t, _picked)));
      return;
    }
    // Varsayılan adla aynıysa özel ad tutulmaz: hazırın adı ileride
    // değişirse bu kategori de onunla birlikte değişsin.
    final isDefault = t == defaultCategoryLabel(cat.name);
    Navigator.pop(
      context,
      _EditResult.saved(
        cat.copyWith(
          color: _picked,
          customLabel: isDefault ? null : t,
          clearLabel: isDefault,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final preset = _preset;
    final cat = _cat;

    return AlertDialog(
      title: Text(
        cat == null
            ? 'Yeni kategori'
            : preset != null
            ? 'Hazır kategori'
            : 'Özel kategori',
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _ctrl,
            autofocus: true,
            style: TextStyle(color: c.ink),
            decoration: const InputDecoration(hintText: 'Kategori adı'),
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: S.lg),
          CategoryColorDots(
            selected: _picked,
            onPick: (color) => setState(() => _picked = color),
          ),
          if (preset != null) ...[
            const SizedBox(height: S.md),
            TextButton.icon(
              onPressed: () => setState(() {
                _ctrl.text = defaultCategoryLabel(preset.name);
                _picked = preset.color;
              }),
              icon: const Icon(Icons.restart_alt_rounded),
              label: const Text('Varsayılana dön'),
            ),
          ],
        ],
      ),
      actions: [
        if (cat != null && preset == null)
          TextButton(
            onPressed: () =>
                Navigator.pop(context, const _EditResult.deleted()),
            style: TextButton.styleFrom(foregroundColor: c.danger),
            child: const Text('Sil'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('İptal'),
        ),
        ElevatedButton(
          onPressed: _save,
          child: Text(cat == null ? 'Ekle' : 'Kaydet'),
        ),
      ],
    );
  }
}

/// Kategori renk seçici: [kTaskColors] noktaları.
class CategoryColorDots extends StatelessWidget {
  const CategoryColorDots({
    super.key,
    required this.selected,
    required this.onPick,
  });

  final Color selected;
  final ValueChanged<Color> onPick;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: kTaskColors.map((color) {
        final sel = color == selected;
        return GestureDetector(
          onTap: () => onPick(color),
          child: AnimatedContainer(
            duration: Motion.fast,
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(
                color: sel ? c.ink : Colors.transparent,
                width: 2.5,
              ),
            ),
            child: sel
                ? Icon(Icons.check_rounded, size: I.sm, color: inkOn(color))
                : null,
          ),
        );
      }).toList(),
    );
  }
}
