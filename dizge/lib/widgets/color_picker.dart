import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/screen_shape.dart';
import '../data/local_store.dart';
import '../data/persistence_providers.dart';
import '../models/node.dart' show colorToHex;
import '../theme.dart';

/// Özel rengin önizlemesi neye benzesin: rozet mi, iş bloğu mu (R2).
enum ColorPreview { block, avatar }

/// Hazır renklerin okunabilir adları; ekran okuyucu "üçüncü daire" diyemez.
const kTaskColorNames = [
  'pembe',
  'mavi',
  'yeşil',
  'turuncu',
  'mor',
  'turkuaz',
  'sarı',
  'kırmızı',
  'limon',
  'çivit',
  'fuşya',
  'şeftali',
  'gül',
  'buz',
  'zeytin',
  'gri',
];

const kAvatarColorNames = [
  'mavi',
  'deniz yeşili',
  'kiremit',
  'mor',
  'gül',
  'camgöbeği',
  'hardal',
  'kurşun',
  'yaprak',
  'kehribar',
  'orkide',
  'lavanta',
  'mercan',
  'kum',
  'nane',
  'taş',
];

/// Son kullanılan özel renklerin anahtarı. Tema kipiyle aynı şifreli kutuda.
const String kCustomColorsKey = 'settings.customColors';

/// Son kullanılan özel renkler, en yenisi başta. Cihaza özel: başka cihazda
/// açan kişinin seçicisi kendi geçmişini gösterir, kayıtların rengi zaten
/// kaydın içinde.
class CustomColorsController extends StateNotifier<List<Color>> {
  CustomColorsController(this._store) : super(_read(_store));

  final LocalStore _store;

  static const max = 6;

  static List<Color> _read(LocalStore store) {
    try {
      final raw = store.readString(kCustomColorsKey);
      if (raw == null || raw.isEmpty) return const [];
      return [
        for (final hex in raw.split(','))
          if (int.tryParse(hex, radix: 16) case final v?) Color(v),
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<void> remember(Color color) async {
    final next = [
      color,
      for (final c in state)
        if (c.toARGB32() != color.toARGB32()) c,
    ].take(max).toList();
    state = next;
    await _store.writeString(kCustomColorsKey, next.map(colorToHex).join(','));
  }
}

final customColorsProvider =
    StateNotifierProvider<CustomColorsController, List<Color>>(
      (ref) => CustomColorsController(ref.watch(localStoreProvider)),
    );

/// Ortak renk seçici (R2): hazır renkler, son kullanılan özel renkler ve
/// "+" ile özel renk.
///
/// Seçimin halkası rengin **dışında**: içeri çizilseydi seçili daire
/// diğerlerinden dar görünür, karşılaştırma bozulurdu. Halka ve tik birlikte
/// var, çünkü seçimi yalnız renkle anlatmak renk körü birine bir şey söylemez.
class ColorDots extends ConsumerWidget {
  const ColorDots({
    super.key,
    required this.colors,
    required this.selected,
    required this.onPick,
    this.names,
    this.size = I.xl,
    this.enabled = true,
    this.allowCustom = true,
    this.preview = ColorPreview.block,
    this.normalize,
  });

  final List<Color> colors;
  final Color? selected;
  final ValueChanged<Color> onPick;

  /// [colors] ile aynı sırada adlar; yoksa hex okunur.
  final List<String>? names;
  final double size;
  final bool enabled;
  final bool allowCustom;
  final ColorPreview preview;

  /// Özel rengi kaydedilecek hassasiyete çevirir (rozette
  /// [quantizePaletteColor]); seçicide görünen ile kaydedilen aynı olsun.
  final Color Function(Color)? normalize;

  bool _same(Color a, Color? b) => b != null && a.toARGB32() == b.toARGB32();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final presets = colors.map((c) => c.toARGB32()).toSet();
    final recents = allowCustom
        ? ref.watch(customColorsProvider)
        : const <Color>[];
    final sel = selected;
    // Kayıttan gelen özel renk geçmişte olmayabilir (başka cihazda seçildi);
    // seçili olduğu hâlde görünmemesi kafa karıştırırdı.
    final customs = [
      if (sel != null &&
          !presets.contains(sel.toARGB32()) &&
          !recents.any((r) => _same(r, sel)))
        sel,
      for (final r in recents)
        if (!presets.contains(r.toARGB32())) r,
    ];

    return Wrap(
      spacing: S.sm,
      runSpacing: S.sm,
      children: [
        for (var i = 0; i < colors.length; i++)
          _Dot(
            color: colors[i],
            label: names != null && i < names!.length
                ? names![i]
                : '#${colorToHex(colors[i]).substring(2)}',
            size: size,
            selected: _same(colors[i], selected),
            onTap: enabled ? () => onPick(colors[i]) : null,
          ),
        for (final color in customs)
          _Dot(
            color: color,
            label: 'özel renk #${colorToHex(color).substring(2)}',
            size: size,
            selected: _same(color, selected),
            onTap: enabled ? () => onPick(color) : null,
          ),
        if (allowCustom)
          _AddDot(
            size: size,
            onTap: enabled
                ? () async {
                    var picked = await showCustomColorSheet(
                      context,
                      initial: selected ?? colors.first,
                      preview: preview,
                    );
                    if (picked == null) return;
                    picked = normalize?.call(picked) ?? picked;
                    await ref
                        .read(customColorsProvider.notifier)
                        .remember(picked);
                    onPick(picked);
                  }
                : null,
          ),
      ],
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({
    required this.color,
    required this.label,
    required this.size,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final String label;
  final double size;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      label: label,
      button: true,
      selected: selected,
      child: Tooltip(
        message: label,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: Opacity(
            opacity: onTap == null ? 0.4 : 1,
            child: AnimatedContainer(
              duration: Motion.fast,
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? c.ink : Colors.transparent,
                  width: 2.5,
                ),
              ),
              child: selected
                  ? Icon(Ic.check, size: I.sm, color: inkOn(color))
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}

class _AddDot extends StatelessWidget {
  const _AddDot({required this.size, required this.onTap});

  final double size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Tooltip(
      message: 'Özel renk',
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: c.line, width: 1.5),
          ),
          child: Icon(Ic.plus, size: I.sm, color: c.inkDim),
        ),
      ),
    );
  }
}

/// Özel renk sayfası: ton şeridi, doygunluk, açıklık ve hex. Seçilen rengi
/// döner; vazgeçilirse null.
Future<Color?> showCustomColorSheet(
  BuildContext context, {
  required Color initial,
  ColorPreview preview = ColorPreview.block,
}) => showModalBottomSheet<Color>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => CustomColorSheet(initial: initial, preview: preview),
);

class CustomColorSheet extends StatefulWidget {
  const CustomColorSheet({
    super.key,
    required this.initial,
    this.preview = ColorPreview.block,
  });

  final Color initial;
  final ColorPreview preview;

  @override
  State<CustomColorSheet> createState() => _CustomColorSheetState();
}

class _CustomColorSheetState extends State<CustomColorSheet> {
  late HSVColor _hsv = HSVColor.fromColor(widget.initial.withValues(alpha: 1));
  late final _hex = TextEditingController(text: _hexOf(_hsv.toColor()));

  /// Açıklığın alt sınırı: daha koyusu iki temada da zeminle karışıyor.
  static const _minValue = 0.25;

  static String _hexOf(Color c) => colorToHex(c).substring(2);

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  void _set(HSVColor next, {bool syncHex = true}) {
    setState(() => _hsv = next);
    if (syncHex) _hex.text = _hexOf(next.toColor());
  }

  void _hexChanged(String raw) {
    final t = raw.trim().replaceFirst('#', '');
    if (t.length != 6) return;
    final v = int.tryParse(t, radix: 16);
    if (v == null) return;
    _set(HSVColor.fromColor(Color(0xFF000000 | v)), syncHex: false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = _hsv.toColor();
    final ink = inkOn(color);
    final lowContrast =
        widget.preview == ColorPreview.avatar &&
        contrastRatio(ink, color) < 4.5;
    final label = Theme.of(context).textTheme.labelSmall;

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
          Text('Özel renk', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: S.md),
          Center(
            child: _Preview(color: color, kind: widget.preview),
          ),
          const SizedBox(height: S.lg),
          Text('Ton', style: label),
          const SizedBox(height: S.xs),
          _HueStrip(hue: _hsv.hue, onChanged: (h) => _set(_hsv.withHue(h))),
          const SizedBox(height: S.md),
          Text('Doygunluk', style: label),
          Slider(
            value: _hsv.saturation,
            onChanged: (v) => _set(_hsv.withSaturation(v)),
          ),
          Text('Açıklık', style: label),
          Slider(
            value: _hsv.value.clamp(_minValue, 1),
            min: _minValue,
            onChanged: (v) => _set(_hsv.withValue(v)),
          ),
          TextField(
            key: const ValueKey('custom-color-hex'),
            controller: _hex,
            onChanged: _hexChanged,
            maxLength: 7,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp('[#0-9a-fA-F]')),
            ],
            decoration: const InputDecoration(
              prefixText: '# ',
              labelText: 'Hex',
              counterText: '',
            ),
          ),
          if (lowContrast) ...[
            const SizedBox(height: S.sm),
            Text(
              'Bu renkte harfler zor okunur.',
              style: TextStyle(color: c.warning, fontSize: T.caption),
            ),
          ],
          const SizedBox(height: S.lg),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Vazgeç'),
              ),
              const SizedBox(width: S.sm),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(color),
                child: const Text('Seç'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({required this.color, required this.kind});

  final Color color;
  final ColorPreview kind;

  @override
  Widget build(BuildContext context) {
    final ink = inkOn(color);
    if (kind == ColorPreview.avatar) {
      return Container(
        width: 56,
        height: 56,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        child: Text(
          'AB',
          style: TextStyle(
            color: ink,
            fontSize: T.title,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }
    return Container(
      width: 180,
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: S.md),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(R.md),
      ),
      child: Text(
        'Örnek iş',
        style: TextStyle(color: ink, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// Bütün tonları yan yana gösteren şerit; dokunulan ya da sürüklenen yer tonu
/// seçer.
class _HueStrip extends StatelessWidget {
  const _HueStrip({required this.hue, required this.onChanged});

  final double hue;
  final ValueChanged<double> onChanged;

  static const _height = 28.0;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        void pick(Offset p) => onChanged((p.dx / w).clamp(0.0, 1.0) * 359.9);
        return Semantics(
          label: 'Ton',
          value: '${hue.round()}°',
          child: GestureDetector(
            key: const ValueKey('custom-color-hue'),
            onTapDown: (d) => pick(d.localPosition),
            onHorizontalDragUpdate: (d) => pick(d.localPosition),
            child: SizedBox(
              height: _height,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(R.sm),
                        gradient: LinearGradient(
                          colors: [
                            for (var h = 0; h <= 360; h += 60)
                              HSVColor.fromAHSV(
                                1,
                                h.toDouble() % 360,
                                1,
                                1,
                              ).toColor(),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: (hue / 360 * w) - 3,
                    top: -2,
                    bottom: -2,
                    width: 6,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: R.radiusHair,
                        border: Border.all(color: c.ink, width: 1),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
