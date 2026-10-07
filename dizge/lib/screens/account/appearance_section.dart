/// Görünüm bölümü: tema tercihi ve kullanım kipi.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/holidays.dart';
import '../../core/theme_mode_controller.dart';
import '../../core/usage_mode_controller.dart';
import '../../data/app_store.dart';
import '../../models/task.dart';
import '../../theme.dart';
import '../../widgets/category_dialogs.dart';
import 'account_tiles.dart';

/// Tema seçici: üç büyük, dokunulası kart. Anahtar yerine kart tercih edildi
/// çünkü "sistem" üçüncü bir durum ve iki konumlu bir anahtara sığmaz.
class ThemeCard extends ConsumerWidget {
  const ThemeCard({super.key});

  static const _options = <(IconData, String, String, ThemeMode)>[
    (Icons.light_mode_rounded, 'Açık', 'Gündüz', ThemeMode.light),
    (Icons.dark_mode_rounded, 'Koyu', 'Gece', ThemeMode.dark),
    (Icons.brightness_auto_rounded, 'Sistem', 'Otomatik', ThemeMode.system),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final mode = ref.watch(themeModeProvider);

    return AccountCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.palette_rounded, size: I.md, color: c.inkDim),
              const SizedBox(width: S.md),
              Expanded(
                child: Text(
                  'Tema',
                  style: TextStyle(
                    color: c.ink,
                    fontSize: T.strong,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: S.xs),
          Text(
            'Tercihin bu cihazda saklanır ve uygulama açılır açılmaz uygulanır.',
            style: TextStyle(
              color: c.inkFaint,
              fontSize: T.micro,
              height: 1.4,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: S.md),
          Row(
            children: [
              for (final o in _options) ...[
                Expanded(
                  child: _ThemeOptionCard(
                    icon: o.$1,
                    title: o.$2,
                    caption: o.$3,
                    selected: mode == o.$4,
                    onTap: () => ref.read(themeModeProvider.notifier).set(o.$4),
                  ),
                ),
                if (o != _options.last) const SizedBox(width: S.sm),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// Görev yazmanın hangi yoldan gideceği (A2).
///
/// Tema kartıyla aynı kalıpta ve onun hemen altında duruyor — ikisi de
/// "uygulama bana nasıl görünsün/davransın" sorusunun yanıtı ve ikisi de bu
/// cihaza özel.
class UsageModeCard extends ConsumerWidget {
  const UsageModeCard({super.key});

  static const _icons = <UsageMode, IconData>{
    UsageMode.klasik: Icons.keyboard_rounded,
    UsageMode.ajanda: Icons.draw_rounded,
    UsageMode.karma: Icons.auto_awesome_motion_rounded,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final mode = ref.watch(usageModeProvider);

    return AccountCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.edit_note_rounded, size: I.md, color: c.inkDim),
              const SizedBox(width: S.md),
              Expanded(
                child: Text(
                  'Yazma biçimi',
                  style: TextStyle(
                    color: c.ink,
                    fontSize: T.strong,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: S.xs),
          Text(
            'Hiçbir ekran kaybolmaz; değişen tek şey yeni bir iş eklerken '
            'önce neyin açıldığı.',
            style: TextStyle(
              color: c.inkFaint,
              fontSize: T.micro,
              height: 1.4,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: S.md),
          Row(
            children: [
              for (final option in UsageMode.values) ...[
                Expanded(
                  child: _ThemeOptionCard(
                    icon: _icons[option]!,
                    title: option.label,
                    caption: option.description,
                    selected: mode == option,
                    onTap: () =>
                        ref.read(usageModeProvider.notifier).set(option),
                  ),
                ),
                if (option != UsageMode.values.last)
                  const SizedBox(width: S.sm),
              ],
            ],
          ),
          const SizedBox(height: S.xl),
          ActionTile(
            icon: Icons.label_outline_rounded,
            title: 'Kategoriler',
            subtitle: 'Hazır ve özel kategorileri düzenle',
            onTap: () => _showCategories(context),
          ),
          const SizedBox(height: S.sm),
          const _HolidaysTile(),
        ],
      ),
    );
  }

  void _showCategories(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => const _CategoriesSheet(),
    );
  }
}

/// "Bayramlar" (G3): hepsini açıp kapatan anahtar; dokununca tek tek liste.
class _HolidaysTile extends ConsumerWidget {
  const _HolidaysTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final prefs = ref.watch(holidaysProvider);
    final hiddenCount = prefs.hidden.length;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: R.radiusMd,
        onTap: () => showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (_) => const _HolidaysSheet(),
        ),
        child: AccountCard(
          child: Row(
            children: [
              Icon(Icons.flag_rounded, size: I.md, color: c.accent),
              const SizedBox(width: S.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Bayramlar',
                      style: TextStyle(
                        color: c.ink,
                        fontSize: T.strong,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: S.hair),
                    Text(
                      prefs.enabled && hiddenCount > 0
                          ? '$hiddenCount bayram gizli · dokun, tek tek seç'
                          : 'Milli ve dini bayramlar · dokun, tek tek seç',
                      style: TextStyle(
                        color: c.inkFaint,
                        fontSize: T.caption,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: S.sm),
              Switch(
                value: prefs.enabled,
                onChanged: (v) => ref.read(holidaysProvider.notifier).set(v),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HolidaysSheet extends ConsumerWidget {
  const _HolidaysSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final prefs = ref.watch(holidaysProvider);
    final ctrl = ref.read(holidaysProvider.notifier);
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: const EdgeInsets.fromLTRB(S.xl, S.lg, S.xl, S.xxl),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.75,
        ),
        child: ListView(
          shrinkWrap: true,
          children: [
            Text(
              'Bayramlar',
              style: TextStyle(
                color: c.ink,
                fontSize: T.headline,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: S.sm),
            Text(
              'Takvimde görünmesini istemediklerini kapat. Dini bayramların '
              'arifesi bayramla birlikte açılıp kapanır.',
              style: TextStyle(color: c.inkFaint, fontSize: T.body),
            ),
            const SizedBox(height: S.md),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Hepsi'),
              value: prefs.enabled,
              onChanged: ctrl.set,
            ),
            const Divider(),
            for (final key in kHolidayKeys)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(key),
                value: prefs.enabled && !prefs.hidden.contains(key),
                onChanged: prefs.enabled ? (v) => ctrl.toggle(key, v) : null,
              ),
          ],
        ),
      ),
    );
  }
}

class _CategoriesSheet extends ConsumerWidget {
  const _CategoriesSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    // AppStore güncellendiğinde bu sheet de yenilenecek.
    ref.watch(appStoreProvider);
    final presets = AppData.categories.where((x) => x.isPreset).toList();
    final customs = AppData.categories.where((x) => !x.isPreset).toList();

    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: S.lg, bottom: S.sm),
      child: Text(
        text,
        style: TextStyle(
          color: c.inkDim,
          fontSize: T.caption,
          fontWeight: FontWeight.w600,
        ),
      ),
    );

    Widget row(TaskCategory cat) => Padding(
      padding: const EdgeInsets.only(bottom: S.sm),
      child: _CategoryRow(category: cat),
    );

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: EdgeInsets.only(
        left: S.xl,
        right: S.xl,
        top: S.md,
        bottom: S.xxl + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(bottom: S.xl),
              decoration: BoxDecoration(
                color: c.line,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Text(
            'Kategoriler',
            style: TextStyle(
              color: c.ink,
              fontSize: T.headline,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: S.md),
          Text(
            'Hazır kategoriler sabit durur, adını ve rengini değiştirebilirsin. '
            'Özel kategorileri düzenleyip silebilirsin; silinen kategorideki '
            'işler adını ve rengini korur.',
            style: TextStyle(color: c.inkFaint, fontSize: T.body, height: 1.4),
          ),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.6,
            ),
            child: ListView(
              shrinkWrap: true,
              children: [
                heading('Hazır'),
                for (final cat in presets) row(cat),
                heading('Özel'),
                for (final cat in customs) row(cat),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => addCategoryFlow(context, ref),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Ekle'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryRow extends ConsumerWidget {
  const _CategoryRow({required this.category});

  final TaskCategory category;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: R.radiusMd,
        onTap: () => editCategoryFlow(context, ref, category),
        child: Container(
          padding: const EdgeInsets.all(S.md),
          decoration: BoxDecoration(
            border: Border.all(color: c.line),
            borderRadius: R.radiusMd,
          ),
          child: Row(
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: category.color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: S.md),
              Expanded(
                child: Text(
                  category.label,
                  style: TextStyle(
                    color: c.ink,
                    fontSize: T.strong,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (category.isPreset)
                Padding(
                  padding: const EdgeInsets.only(right: S.sm),
                  child: Icon(
                    Icons.lock_outline_rounded,
                    size: I.xs,
                    color: c.inkFaint,
                  ),
                ),
              Icon(Icons.edit_rounded, size: I.sm, color: c.inkFaint),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThemeOptionCard extends StatelessWidget {
  const _ThemeOptionCard({
    required this.icon,
    required this.title,
    required this.caption,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String caption;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return GestureDetector(
      onTap: onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: AnimatedContainer(
          duration: Motion.base,
          curve: Motion.curve,
          padding: const EdgeInsets.symmetric(vertical: S.md),
          decoration: BoxDecoration(
            color: selected ? c.accentSoft : c.bg,
            borderRadius: R.radiusSm,
            border: Border.all(
              color: selected ? c.accent : c.line,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Column(
            children: [
              Icon(
                icon,
                size: I.md,
                color: selected ? c.navActiveInk : c.inkDim,
              ),
              const SizedBox(height: S.sm),
              Text(
                title,
                style: TextStyle(
                  color: selected ? c.navActiveInk : c.ink,
                  fontSize: T.body,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: S.hair),
              Text(
                caption,
                style: TextStyle(
                  color: c.inkFaint,
                  fontSize: T.micro,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
