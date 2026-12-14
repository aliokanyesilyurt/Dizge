/// Kalem modunda yazılabilir metin alanı (kalem planı K4).
///
/// Alanın üstüne kalemle yazılan okunur ve imlecin yerine eklenir. Kalem
/// modunda alana dokunmak klavyeyi açmaz (Karar Kb); klavye, alanın yanındaki
/// küçük ⌨ düğmesiyle açılır. Mod kapalıyken alan olduğu gibi çalışır.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme.dart';
import 'ink_layer.dart';

/// [value]'ya [text]'i imlecin yerine ekler. Seçim varsa seçimin yerine
/// geçer; önceki karakter boşluk değilse araya bir boşluk konur.
TextEditingValue inkInsert(TextEditingValue value, String text) {
  final t = text.trim();
  if (t.isEmpty) return value;
  final sel = value.selection;
  final full = value.text;
  final start = sel.isValid ? sel.start : full.length;
  final end = sel.isValid ? sel.end : full.length;
  final before = full.substring(0, start);
  final after = full.substring(end);
  final gap = before.isEmpty || RegExp(r'\s$').hasMatch(before) ? '' : ' ';
  final inserted = '$gap$t';
  return TextEditingValue(
    text: '$before$inserted$after',
    selection: TextSelection.collapsed(offset: start + inserted.length),
  );
}

/// Klavye türünü kalem moduna göre veren alan sarmalayıcısı.
///
/// [builder], alanın kendisini [keyboardType] ve [FocusNode] ile kurar:
/// kalem modunda ve klavye istenmemişken [TextInputType.none] gelir, yoksa
/// null (alanın kendi varsayılanı). Odak düğümü alana **verilmeli**: ⌨
/// düğmesi odağı onunla alana taşır (15 Aralık: düğüm verilmeyen alanlarda
/// ⌨ hiçbir şey yapmıyordu).
///
/// Masaüstünde fiziksel klavye hep vardır: alan her zaman klavyeyle yazılır,
/// ⌨ düğmesi çizilmez; kalemle üstüne yazmak yine çalışır.
class InkField extends ConsumerStatefulWidget {
  const InkField({
    super.key,
    required this.controller,
    required this.builder,
    this.focusNode,
    this.onChanged,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;

  /// Yazı eklenince (alanın kendi onChanged'i programla yapılan değişikliği
  /// duymaz).
  final ValueChanged<String>? onChanged;

  final Widget Function(
    BuildContext context,
    TextInputType? keyboardType,
    FocusNode focusNode,
  )
  builder;

  @override
  ConsumerState<InkField> createState() => _InkFieldState();
}

class _InkFieldState extends ConsumerState<InkField> {
  bool _keyboard = false;

  FocusNode? _ownFocus;
  FocusNode get _focus => widget.focusNode ?? (_ownFocus ??= FocusNode());

  static bool get _desktop => switch (defaultTargetPlatform) {
    TargetPlatform.windows ||
    TargetPlatform.macOS ||
    TargetPlatform.linux => true,
    _ => false,
  };

  @override
  void dispose() {
    _ownFocus?.dispose();
    super.dispose();
  }

  void _write(String text) {
    widget.controller.value = inkInsert(widget.controller.value, text);
    widget.onChanged?.call(widget.controller.text);
  }

  void _openKeyboard() {
    setState(() => _keyboard = true);
    _focus.requestFocus();
    // Tür değişikliği bir sonraki karede bağlantıya iner; klavye ondan sonra.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      SystemChannels.textInput.invokeMethod<void>('TextInput.show');
    });
  }

  @override
  Widget build(BuildContext context) {
    final ink = ref.watch(inkModeProvider);
    final keyboard = _keyboard || _desktop;
    final field = widget.builder(
      context,
      ink && !keyboard ? TextInputType.none : null,
      _focus,
    );
    if (!ink) return field;
    return InkTarget(
      onText: (drop) => InkProposal(
        where: 'Metin',
        immediate: true,
        commit: (text) {
          _write(text);
          return null;
        },
      ),
      child: Row(
        children: [
          Expanded(child: field),
          if (!keyboard)
            IconButton(
              tooltip: 'Klavye',
              visualDensity: VisualDensity.compact,
              onPressed: _openKeyboard,
              icon: Icon(
                Ic.keyboard,
                size: I.md,
                color: context.colors.inkFaint,
              ),
            ),
        ],
      ),
    );
  }
}
