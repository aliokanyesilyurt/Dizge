import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../core/due_labels.dart';
import '../../core/pool_labels.dart';
import '../../models/habit.dart';
import '../../models/task.dart';
import '../../theme.dart';
import '../../widgets/due_badge.dart';
import '../../widgets/ink_layer.dart';
import '../../widgets/pressable.dart';

/// "Kenarda Bekleyenler" — havuz paneli.
///
/// Takvimin sağında duran, daraltılabilir bir sütun. Havuza atılan iş
/// takvimden çekilir ama silinmez; burada, bir gün seçilmeyi bekler.
///
/// **Neden sağda bir sütun, açılır katman değil:** havuzun işi sürükleyip
/// bırakmak. Bir katman açıkken takvim görünmez, yani "şu işi perşembeye
/// koyayım" hareketi iki adıma bölünürdü. Sütun ikisini aynı anda gösteriyor.
/// Dar ekranda bu mümkün değil — orada panel bir modal sayfaya iniyor
/// (bkz. [PoolRail]).
///
/// Durum tutmaz: listeyi ve genişliği dışarıdan alır.
class PoolPanel extends StatelessWidget {
  const PoolPanel({
    super.key,
    required this.tasks,
    required this.onCollapse,
    required this.onOpenTask,
    required this.onRestore,
    this.onComplete,
    this.onAdd,
    this.onInk,
    this.hover,
    this.habits,
    this.onAddHabit,
    this.draftOf,
  });

  final List<Task> tasks;
  final VoidCallback onCollapse;
  final ValueChanged<Task> onOpenTask;

  /// İşi takvime geri koyar (eski gününe).
  final ValueChanged<Task> onRestore;

  /// İşi takvime koymadan "yaptım" diye kapatır (son-gün planı S2).
  final ValueChanged<Task>? onComplete;

  /// Havuza doğrudan yeni iş yazar (plan H4). null ise giriş satırı çizilmez.
  final ValueChanged<String>? onAdd;

  /// Izgaradan sürüklenen blok panelin üstünde mi? Sürükleme sırasında
  /// ızgara yazıyor, panel dinliyor — aradaki ekranı yeniden çizmeden.
  final ValueListenable<bool>? hover;

  /// Alışkanlıklar listesi (tek tek havuza ekleme veya takvime sürükleme için).
  final List<Habit>? habits;

  /// Alışkanlığa tıklandığında havuza 1 adet ekleme geri çağrısı.
  final ValueChanged<Habit>? onAddHabit;

  /// Kalem modunda panele yazılan: havuza iş (kalem planı §6).
  final InkTextHandler? onInk;

  /// Takvime sürükleme için alışkanlık taslağı oluşturucu.
  final Task Function(Habit habit)? draftOf;

  static const double width = 248;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return SizedBox(
      width: width,
      child: InkTarget(
        onText: onInk,
        child: ValueListenableBuilder<bool>(
          valueListenable: hover ?? const _AlwaysFalse(),
          builder: (context, isHovered, _) => AnimatedContainer(
            duration: Motion.fast,
            decoration: BoxDecoration(
              color: isHovered ? c.dropTarget : c.surface,
              border: Border(left: BorderSide(color: c.lineSoft)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Header(count: tasks.length, onCollapse: onCollapse),
                if (onAdd != null) PoolAddField(onAdd: onAdd!),
                if (habits != null && habits!.isNotEmpty)
                  _HabitQuickRow(
                    habits: habits!,
                    onAddHabit: onAddHabit,
                    draftOf: draftOf,
                  ),
                Expanded(
                  child: tasks.isEmpty
                      ? const _EmptyPool()
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(
                            S.sm,
                            S.xs,
                            S.sm,
                            S.lg,
                          ),
                          itemCount: tasks.length,
                          itemBuilder: (context, i) => _PoolCard(
                            task: tasks[i],
                            onTap: () => onOpenTask(tasks[i]),
                            onRestore: () => onRestore(tasks[i]),
                            onComplete: onComplete == null
                                ? null
                                : () => onComplete!(tasks[i]),
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Panel daraltılmışken kalan ince şerit.
///
/// Tamamen gizlemek yerine şerit bırakılıyor: havuzda bekleyen işin sayısı
/// görünmezse havuz sessizce bir çöp kutusuna döner. Sayı hep göz ucunda.
class PoolRail extends StatelessWidget {
  const PoolRail({super.key, required this.count, required this.onExpand});

  final int count;
  final VoidCallback onExpand;

  static const double width = 44;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return SizedBox(
      width: width,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: c.surface,
          border: Border(left: BorderSide(color: c.lineSoft)),
        ),
        child: Tooltip(
          message: poolCountLabel(count),
          child: InkWell(
            onTap: onExpand,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: S.md),
              child: Column(
                children: [
                  Icon(Ic.tray, size: I.md, color: c.inkDim),
                  const SizedBox(height: S.sm),
                  if (count > 0)
                    ShadBadge(
                      padding: const EdgeInsets.symmetric(
                        horizontal: S.xs,
                        vertical: S.hair,
                      ),
                      child: Text(
                        '$count',
                        style: const TextStyle(
                          fontSize: T.dense,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  // Eskiden burada dikey döndürülmüş bir başlık vardı. Taste
                  // T12: döndürülmüş yazı okunmuyor ve şablon gibi duruyor.
                  // Ad ipucunda, sayı rozette; ikon gerisini söylüyor.
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.count, required this.onCollapse});

  final int count;
  final VoidCallback onCollapse;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return Padding(
      padding: const EdgeInsets.fromLTRB(S.md, S.md, S.xs, S.sm),
      child: Row(
        children: [
          Expanded(
            child: Text(
              kPoolName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: c.ink,
                fontSize: T.body,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.1,
              ),
            ),
          ),
          if (count > 0) ...[
            const SizedBox(width: S.xs),
            ShadBadge.secondary(
              padding: const EdgeInsets.symmetric(
                horizontal: S.xs,
                vertical: S.hair,
              ),
              child: Text(
                '$count',
                style: const TextStyle(
                  fontSize: T.dense,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
          Tooltip(
            message: 'Paneli daralt',
            child: Pressable(
              child: ShadButton.ghost(
                width: 30,
                height: 30,
                padding: EdgeInsets.zero,
                onPressed: onCollapse,
                child: const Icon(
                  Ic.caretRight,
                  size: I.md,
                  semanticLabel: 'Paneli daralt',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyPool extends StatelessWidget {
  const _EmptyPool();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return Padding(
      padding: const EdgeInsets.fromLTRB(S.lg, S.sm, S.lg, S.xl),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Ic.tray, size: I.lg, color: c.inkFaint),
          const SizedBox(height: S.sm),
          Text(
            'Burası boş',
            style: TextStyle(
              color: c.inkDim,
              fontSize: T.caption,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: S.xs),
          Text(
            'Bu hafta yapman gerekenleri yaz, sonra günlere sürükle.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: c.inkFaint,
              fontSize: T.micro,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }
}

/// Havuzun başındaki tek satırlık giriş: yaz, Enter → havuza düşer.
///
/// Düzenleyici açılmıyor: havuza yazmak bir beyin boşaltması, her işte
/// kategori/saat sormak o hızı öldürürdü. Ayrıntı sonra, karta dokunarak.
/// Alan Enter'dan sonra odağı koruyor ki beş işi art arda yazmak beş
/// tıklama istemesin.
class PoolAddField extends StatefulWidget {
  const PoolAddField({super.key, required this.onAdd});

  final ValueChanged<String> onAdd;

  @override
  State<PoolAddField> createState() => _PoolAddFieldState();
}

class _PoolAddFieldState extends State<PoolAddField> {
  final _text = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _submit() {
    final title = _text.text.trim();
    if (title.isEmpty) return;
    widget.onAdd(title);
    _text.clear();
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return Padding(
      padding: const EdgeInsets.fromLTRB(S.sm, 0, S.sm, S.sm),
      child: TextField(
        controller: _text,
        focusNode: _focus,
        textInputAction: TextInputAction.done,
        textCapitalization: TextCapitalization.sentences,
        onSubmitted: (_) => _submit(),
        style: TextStyle(color: c.ink, fontSize: T.caption),
        decoration: InputDecoration(
          isDense: true,
          hintText: 'Havuza ekle…',
          hintStyle: TextStyle(color: c.inkFaint, fontSize: T.caption),
          prefixIcon: Icon(Ic.plus, size: I.sm, color: c.inkDim),
          prefixIconConstraints: const BoxConstraints(minWidth: 32),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: S.sm,
            vertical: S.sm,
          ),
        ),
      ),
    );
  }
}

/// Havuzdaki tek iş.
class _PoolCard extends StatelessWidget {
  const _PoolCard({
    required this.task,
    required this.onTap,
    required this.onRestore,
    this.onComplete,
  });

  final Task task;
  final VoidCallback onTap;
  final VoidCallback onRestore;
  final VoidCallback? onComplete;

  /// Bu kadar gündür bekleyen iş soluklaşır. Havuzun asıl riski çöp kutusuna
  /// dönmesi; solan kart "bunu ya yap ya sil" diyen sessiz bir uyarı.
  static const int _staleDays = 30;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final waited = DateTime.now().difference(task.updatedAt).inDays;
    final stale = waited >= _staleDays;
    final style = c.event(task.color);

    final card = Opacity(
      opacity: stale ? 0.55 : 1,
      child: Container(
        margin: const EdgeInsets.only(bottom: S.sm),
        decoration: BoxDecoration(
          color: style.fill,
          borderRadius: R.radiusSm,
          border: Border.all(color: style.edge, width: 0.8),
        ),
        child: ClipRRect(
          borderRadius: R.radiusSm,
          // Izgaradaki blok sabit yükseklikte; buradaki kart içeriği kadar
          // uzuyor. `stretch` tek başına sonsuz yükseklik ister — şeridin
          // kartın boyunca inmesi için önce yükseklik ölçülmeli.
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(width: 3, child: ColoredBox(color: style.stripe)),
                if (onComplete != null)
                  // Kartın solunda boş daire: listelerdeki onay kutusuyla aynı
                  // yer. Dokunmak işi bugüne tamamlanmış olarak indirir.
                  Tooltip(
                    message: 'Yaptım',
                    child: InkWell(
                      onTap: onComplete,
                      child: Padding(
                        padding: const EdgeInsets.only(left: S.sm, top: S.sm),
                        child: Icon(
                          Ic.circle,
                          size: I.sm,
                          color: style.ink.withValues(alpha: 0.75),
                          semanticLabel: 'Yaptım',
                        ),
                      ),
                    ),
                  ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(S.sm, S.sm, S.sm, S.sm),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          task.title.isEmpty ? 'Başlıksız' : task.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: style.ink,
                            fontSize: T.caption,
                            height: 1.25,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: S.xs),
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                _waitLabel(waited),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: style.ink.withValues(alpha: 0.75),
                                  fontSize: T.dense,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            // Havuzda son gün en değerli bilgi: iş hiçbir
                            // günde değil, "ne zamana kadar" tek pusula.
                            if (showsDue(task)) ...[
                              const SizedBox(width: S.sm),
                              DueBadge(task: task, color: style.ink),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return Semantics(
      button: true,
      label: '${task.title}, havuzda, ${_waitLabel(waited)}',
      excludeSemantics: true,
      child: ShadContextMenuRegion(
        items: [
          if (onComplete != null)
            ShadContextMenuItem(
              leading: const Icon(Ic.check, size: I.sm),
              onPressed: onComplete,
              child: const Text('Yaptım'),
            ),
          ShadContextMenuItem(
            leading: const Icon(Ic.calendarCheck, size: I.sm),
            onPressed: onRestore,
            child: const Text('Takvime geri koy'),
          ),
          ShadContextMenuItem(
            leading: const Icon(Ic.pencilSimple, size: I.sm),
            onPressed: onTap,
            child: const Text('Düzenle'),
          ),
        ],
        // Uzun bas + sürükle, düz sürükleme değil: kartlar dikey kaydırılan bir
        // listede duruyor ve düz sürükleme her kaydırma denemesinde kartı
        // kaldırırdı. Izgaradaki blok da aynı dili konuşuyor — kullanıcı
        // hareketi bir kez öğreniyor.
        child: LongPressDraggable<Task>(
          data: task,
          dragAnchorStrategy: pointerDragAnchorStrategy,
          feedback: _DragFeedback(task: task),
          childWhenDragging: Opacity(opacity: 0.3, child: card),
          // Sürükleme durumunu dışarı bildiren geri çağrılar kalktı (T2):
          // tek tüketicileri, ızgaranın ortasındaki "Bu hafta boş" kartını
          // bırakma sırasında yoldan çekmekti. Kart gidince yamanın da yeri
          // kalmadı — ızgaranın üstünde artık kesecek bir katman yok.
          child: GestureDetector(
            onTap: onTap,
            child: MouseRegion(cursor: SystemMouseCursors.click, child: card),
          ),
        ),
      ),
    );
  }

  /// "3 gündür bekliyor" — sayı değil cümle: rozet olsaydı neyin sayısı
  /// olduğu anlaşılmazdı.
  static String _waitLabel(int days) {
    if (days <= 0) return 'Bugün havuza alındı';
    if (days == 1) return 'Dünden beri bekliyor';
    return '$days gündür bekliyor';
  }
}

/// Dar ekranın havuzu: haftalık görünümün altında daraltılabilir şerit
/// (plan H6).
///
/// Yan panel 900 px'in altında takvimi yutuyor; havuz ayrı bir sekmedeyken de
/// sürükleyecek takvim yanında değil. Şerit ikisini aynı ekranda tutuyor:
/// kartlar yatayda dizili, uzun bas + gün başlığına ya da saate sürükle.
///
/// Kapalıyken yalnız "Havuz · 4" yazan ince bir çubuk kalıyor — sayı göz
/// ucunda, ızgaradan alınan yer bir satır.
class PoolDrawer extends StatelessWidget {
  const PoolDrawer({
    super.key,
    required this.tasks,
    required this.open,
    required this.onToggle,
    required this.onOpenTask,
    required this.onAdd,
    this.habits,
    this.onAddHabit,
    this.draftOf,
  });

  final List<Task> tasks;
  final bool open;
  final VoidCallback onToggle;
  final ValueChanged<Task> onOpenTask;

  /// Havuza yeni iş yazar (hızlı ekleme, "Havuz" seçili açılır).
  final VoidCallback onAdd;

  final List<Habit>? habits;
  final ValueChanged<Habit>? onAddHabit;
  final Task Function(Habit habit)? draftOf;

  static const double barHeight = 40;
  static const double trayHeight = 64;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(top: BorderSide(color: c.lineSoft)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: barHeight,
            child: InkWell(
              onTap: onToggle,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: S.md),
                child: Row(
                  children: [
                    Icon(Ic.tray, size: I.sm, color: c.inkDim),
                    const SizedBox(width: S.sm),
                    Text(
                      tasks.isEmpty
                          ? kPoolName
                          : '$kPoolName · ${tasks.length}',
                      style: TextStyle(
                        color: c.ink,
                        fontSize: T.caption,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    Tooltip(
                      message: 'Havuza ekle',
                      child: IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: onAdd,
                        icon: Icon(
                          Ic.plus,
                          size: I.md,
                          color: c.inkDim,
                          semanticLabel: 'Havuza ekle',
                        ),
                      ),
                    ),
                    Icon(
                      open ? Ic.caretDown : Ic.caretUp,
                      size: I.md,
                      color: c.inkDim,
                      semanticLabel: open ? 'Havuzu kapat' : 'Havuzu aç',
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (open && habits != null && habits!.isNotEmpty)
            _HabitQuickRow(
              habits: habits!,
              onAddHabit: onAddHabit,
              draftOf: draftOf,
            ),
          if (open)
            SizedBox(
              height: trayHeight,
              child: tasks.isEmpty
                  ? Center(
                      child: Text(
                        'Havuz boş. + ile yaz, sonra günlere sürükle.',
                        style: TextStyle(color: c.inkFaint, fontSize: T.micro),
                      ),
                    )
                  : ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.fromLTRB(S.md, 0, S.md, S.sm),
                      itemCount: tasks.length,
                      separatorBuilder: (_, _) => const SizedBox(width: S.sm),
                      itemBuilder: (context, i) => _DrawerChip(
                        task: tasks[i],
                        onTap: () => onOpenTask(tasks[i]),
                      ),
                    ),
            ),
        ],
      ),
    );
  }
}

/// Şeritteki tek iş: başlık ve renk şeridi, uzun basınca sürüklenir.
class _DrawerChip extends StatelessWidget {
  const _DrawerChip({required this.task, required this.onTap});

  final Task task;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final style = c.event(task.color);

    final chip = Container(
      width: 132,
      decoration: BoxDecoration(
        color: style.fill,
        borderRadius: R.radiusSm,
        border: Border.all(color: style.edge, width: 0.8),
      ),
      child: ClipRRect(
        borderRadius: R.radiusSm,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: 3, child: ColoredBox(color: style.stripe)),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: S.sm),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          task.title.isEmpty ? 'Başlıksız' : task.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: style.ink,
                            fontSize: T.micro,
                            height: 1.25,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (showsDue(task))
                        DueBadge(task: task, compact: true, color: style.ink),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    // Panel kartıyla aynı dil: uzun bas + sürükle. Şerit yatayda kaydığı
    // için düz sürükleme her kaydırmada kartı kaldırırdı.
    return Semantics(
      button: true,
      label: '${task.title}, havuzda',
      excludeSemantics: true,
      child: LongPressDraggable<Task>(
        data: task,
        dragAnchorStrategy: pointerDragAnchorStrategy,
        feedback: _DragFeedback(task: task),
        childWhenDragging: Opacity(opacity: 0.3, child: chip),
        child: GestureDetector(onTap: onTap, child: chip),
      ),
    );
  }
}

/// Havuz panelinde alışkanlıkları yatay liste olarak sunar.
class _HabitQuickRow extends StatelessWidget {
  const _HabitQuickRow({required this.habits, this.onAddHabit, this.draftOf});

  final List<Habit> habits;
  final ValueChanged<Habit>? onAddHabit;
  final Task Function(Habit habit)? draftOf;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return Padding(
      padding: const EdgeInsets.fromLTRB(S.sm, 0, S.sm, S.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: S.xs,
              vertical: S.hair,
            ),
            child: Row(
              children: [
                Icon(Ic.flameFill, size: I.xs, color: c.inkFaint),
                const SizedBox(width: S.xs),
                Text(
                  'ALIŞKANLIKLAR',
                  style: TextStyle(
                    color: c.inkFaint,
                    fontSize: T.micro,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: S.hair),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final habit in habits)
                  Padding(
                    padding: const EdgeInsets.only(right: S.xs),
                    child: _HabitQuickChip(
                      habit: habit,
                      onAdd: onAddHabit == null
                          ? null
                          : () => onAddHabit!(habit),
                      draft: draftOf?.call(habit),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: S.xs),
          Divider(height: 1, color: c.lineSoft),
        ],
      ),
    );
  }
}

class _HabitQuickChip extends StatelessWidget {
  const _HabitQuickChip({required this.habit, this.onAdd, this.draft});

  final Habit habit;
  final VoidCallback? onAdd;
  final Task? draft;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tagStyle = c.tag(habit.color, selected: false);

    final chipWidget = Tooltip(
      message: '${habit.title} — Takvime sürükle veya havuza 1 ekle',
      child: InkWell(
        onTap: onAdd,
        borderRadius: R.radiusSm,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: S.sm, vertical: S.xs),
          decoration: BoxDecoration(
            color: tagStyle.fill,
            borderRadius: R.radiusSm,
            border: Border.all(
              color: habit.color.withValues(alpha: 0.35),
              width: 0.8,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: habit.color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: S.xs),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 100),
                child: Text(
                  habit.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tagStyle.text,
                    fontSize: T.micro,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: S.xs),
              Icon(
                Ic.plus,
                size: I.xs,
                color: tagStyle.text.withValues(alpha: 0.7),
              ),
            ],
          ),
        ),
      ),
    );

    if (draft == null) return chipWidget;

    return LongPressDraggable<Task>(
      data: draft!,
      delay: const Duration(milliseconds: 150),
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: _DragFeedback(task: draft!),
      childWhenDragging: Opacity(opacity: 0.35, child: chipWidget),
      child: chipWidget,
    );
  }
}

/// Panelden sürüklenen işin parmağın altındaki hâli.
class _DragFeedback extends StatelessWidget {
  const _DragFeedback({required this.task});

  final Task task;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final style = c.event(task.color);

    return Material(
      color: Colors.transparent,
      child: Opacity(
        opacity: 0.92,
        child: Container(
          width: 168,
          padding: const EdgeInsets.symmetric(horizontal: S.sm, vertical: S.sm),
          decoration: BoxDecoration(
            color: style.fill,
            borderRadius: R.radiusXs,
            border: Border.all(color: style.stripe, width: 1.2),
            boxShadow: c.shadowMd,
          ),
          child: Text(
            task.title.isEmpty ? 'Başlıksız' : task.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: style.ink,
              fontSize: T.caption,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

/// `hover` verilmediğinde kullanılan sabit değer — `ValueListenableBuilder`
/// null kabul etmiyor, testlerde panel tek başına kurulabilsin diye.
class _AlwaysFalse implements ValueListenable<bool> {
  const _AlwaysFalse();

  @override
  bool get value => false;

  @override
  void addListener(VoidCallback listener) {}

  @override
  void removeListener(VoidCallback listener) {}
}
