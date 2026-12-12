import 'package:flutter/material.dart';

import '../core/due_labels.dart';
import '../models/task.dart';
import '../theme.dart';
import '../widgets/content_column.dart';
import '../widgets/due_badge.dart';
import '../widgets/ink_layer.dart';
import '../widgets/owner_avatar.dart';
import '../widgets/pressable.dart';
import '../widgets/task_check.dart';
import 'section_header.dart';

/// Liste satırının sağ ucundaki tek eylem.
///
/// Ayrı bir tür, çünkü üç parçası (ikon, etiket, çağrı) hep birlikte anlamlı:
/// üçünü ayrı alan olarak taşımak, ikisi verilip biri unutulan bir satırın
/// derlenmesine izin verirdi.
@immutable
class TaskRowAction {
  const TaskRowAction({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;

  /// Hem fare ipucu hem ekran okuyucu etiketi. Satırda yazılı görünmüyor.
  final String label;

  final VoidCallback onPressed;
}

/// Rutinler ve Yapılacaklar ekranlarının paylaştığı liste düzeni.
class TaskListScaffold extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData emptyIcon;
  final String emptyText;
  final List<Task> tasks;

  /// Satırın sağında gösterilecek metin (tekrar özeti, tarih vb.).
  final String Function(Task) trailingTextFor;
  final ValueChanged<Task> onTap;

  /// Kayan ekleme düğmesi. Null ise hiç çizilmez — her listenin "yeni" diye
  /// bir karşılığı yok (havuz, var olan işlerin bekleme yeri).
  final VoidCallback? onAdd;

  /// Kalem modunda listeye yazılan (kalem planı §6).
  final InkTextHandler? onInk;

  /// Satırın sağ ucundaki tek eylem. Null dönen satırda düğme çıkmaz.
  ///
  /// Tek eylem, çünkü liste satırı bir menü değil: "bugün iptal" ya da
  /// "takvime geri koy" — ekranın o listede yapılabilecek en doğal ikinci
  /// hareketi. Üçüncüsü gerekiyorsa yeri satıra dokunup açılan düzenleyici.
  final TaskRowAction? Function(Task)? actionFor;

  /// Satır başındaki onay kutusunun durumu. Null ise kutu hiç çizilmez —
  /// tamamlama kavramı olmayan bir liste bu iskeleti kullanabilsin diye.
  final bool Function(Task)? isDone;

  /// Kutuya dokunulduğunda çağrılır. [isDone] varsa bu da olmalı.
  final ValueChanged<Task>? onToggleDone;

  /// Kutunun **hangi güne** baktığını söyleyen kısa ek ("bugün").
  ///
  /// Rutinlerde zorunlu: tekrar eden bir işin yanındaki tek kutu, hangi günü
  /// kastettiğini söylemezse "bu rutini tamamen bitirdim" diye okunur.
  /// Yapılacaklarda gereksiz — orada işin zaten tek bir günü var.
  final String? checkScopeLabel;

  const TaskListScaffold({
    super.key,
    required this.title,
    required this.subtitle,
    required this.emptyIcon,
    required this.emptyText,
    required this.tasks,
    required this.trailingTextFor,
    required this.onTap,
    this.onAdd,
    this.onInk,
    this.actionFor,
    this.isDone,
    this.onToggleDone,
    this.checkScopeLabel,
  }) : assert(
         (isDone == null) == (onToggleDone == null),
         'onay kutusu ya tam bağlanır ya hiç çizilmez',
       );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: ContentColumn(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeader(title: title, subtitle: subtitle),
              Expanded(
                child: InkTarget(
                  onText: onInk,
                  child: tasks.isEmpty
                      ? EmptyState(
                          icon: emptyIcon,
                          text: emptyText,
                          actionLabel: 'Ekle',
                          onAction: onAdd,
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(
                            S.gutter,
                            S.xs,
                            S.gutter,
                            S.fabGap,
                          ),
                          separatorBuilder: (_, _) => Divider(
                            height: 1,
                            // Çizgi şeridin sağından başlar: renk vuruşları
                            // alt alta kesintisiz bir sütun gibi okunur.
                            indent: S.md + 3 + S.md,
                            endIndent: S.md,
                            color: c.lineSoft,
                          ),
                          itemCount: tasks.length,
                          itemBuilder: (_, i) => _Row(
                            task: tasks[i],
                            trailing: trailingTextFor(tasks[i]),
                            onTap: () => onTap(tasks[i]),
                            done: isDone?.call(tasks[i]),
                            onToggleDone: onToggleDone == null
                                ? null
                                : () => onToggleDone!(tasks[i]),
                            checkScopeLabel: checkScopeLabel,
                            action: actionFor?.call(tasks[i]),
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: onAdd == null
          ? null
          : Pressable(
              child: FloatingActionButton(
                onPressed: onAdd,
                child: const Icon(Ic.plus, size: I.lg),
              ),
            ),
    );
  }
}

/// Boş durum: ikonu bir daire içinde yumuşatılmış, metni ortalanmış.
///
/// Uygulama genelinde tek bir boş-durum dili olsun diye paylaşılıyor.
/// [title] verilirse iki kademeli okunur: kalın bir tespit, altında soluk bir
/// yönlendirme. Verilmezse [text] tek başına yeterlidir.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String? title;
  final String text;

  /// Boş durumdan çıkışın yolu: "ilk işi ekle" gibi tek bir eylem (Taste T6).
  /// Boş ekran yalnız "burada bir şey yok" dememeli, nasıl dolacağını da
  /// göstermeli.
  final String? actionLabel;
  final VoidCallback? onAction;

  const EmptyState({
    super.key,
    required this.icon,
    required this.text,
    this.title,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    final body = Padding(
      padding: const EdgeInsets.symmetric(horizontal: S.xxl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            // Sayfada tek başına duran simge. Daire değil, uygulamanın köşe
            // dilindeki bir kare (Taste T9).
            width: I.hero,
            height: I.hero,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: R.radiusMd,
              border: Border.all(color: c.lineSoft),
            ),
            child: Icon(icon, size: I.lg, color: c.inkFaint),
          ),
          const SizedBox(height: S.lg),
          if (title != null) ...[
            Text(
              title!,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: c.inkDim,
                fontSize: T.strong,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.1,
              ),
            ),
            const SizedBox(height: S.xs),
          ],
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: c.inkFaint,
                fontSize: T.body,
                height: 1.55,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: S.lg),
            OutlinedButton.icon(
              onPressed: onAction,
              icon: const Icon(Ic.plus, size: I.sm),
              label: Text(actionLabel!),
            ),
          ],
        ],
      ),
    );

    // Boş durum bir anda belirmez, aşağıdan kısa bir mesafe kayarak gelir:
    // liste boşaldığında (son iş tamamlandı, filtre değişti) değişim fark
    // edilsin.
    return Center(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Motion.of(context, Motion.slow),
        curve: Motion.curve,
        builder: (context, t, child) => Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, Motion.shift * (1 - t)),
            child: child,
          ),
        ),
        child: body,
      ),
    );
  }
}

class _Row extends StatefulWidget {
  final Task task;
  final String trailing;
  final VoidCallback onTap;

  /// Null ise satırda onay kutusu yok.
  final bool? done;
  final VoidCallback? onToggleDone;
  final String? checkScopeLabel;

  /// Satırın sağ ucundaki tek eylem düğmesi. Null ise çizilmez.
  final TaskRowAction? action;

  const _Row({
    required this.task,
    required this.trailing,
    required this.onTap,
    this.done,
    this.onToggleDone,
    this.checkScopeLabel,
    this.action,
  });

  @override
  State<_Row> createState() => _RowState();
}

class _RowState extends State<_Row> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = widget.task;
    final done = widget.done;
    final action = widget.action;

    // Kutunun kapsamı satırda yazıyor ("bugün tamam"). Rutinlerde bu bilgi
    // olmadan kutu, hangi günü kastettiğini söyleyemez.
    final scope = widget.checkScopeLabel;
    final meta = [
      if (t.scheduled) t.timeString,
      if (t.categoryName.isNotEmpty) categoryLabel(t.categoryName),
      if (scope != null && done != null) '$scope ${done ? 'tamam' : 'açık'}',
    ];

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: Motion.fast,
          curve: Motion.curve,
          padding: const EdgeInsets.fromLTRB(S.md, S.md, S.lg, S.md),
          // Satır bir kart değil (Taste: kart yalnız gerçek bir yükseklik
          // anlatırken). Liste düz durur, satırları ince çizgi ayırır;
          // üzerine gelince satırın zemini belirir.
          decoration: BoxDecoration(
            color: _hovered ? c.hover : Colors.transparent,
            borderRadius: R.radiusSm,
          ),
          child: Row(
            children: [
              // Kategori rengi ince bir dikey vuruş olarak; kutu değil, aksan.
              Container(
                width: 3,
                height: 30,
                decoration: BoxDecoration(
                  color: t.color,
                  borderRadius: R.radiusHair,
                ),
              ),
              const SizedBox(width: S.md),
              // Onay kutusu şeridin hemen sağında: göz soldan tarıyor ve
              // "bunu yaptım mı" sorusu başlığı okumadan önce geliyor.
              if (done != null) ...[
                TaskCheck(
                  done: done,
                  onToggle: widget.onToggleDone!,
                  label: t.title,
                ),
                const SizedBox(width: S.sm),
              ],
              // Sahiplik rozeti (Y4.4d). Burada **satır başında**: listede
              // yer var ve göz zaten soldan tarıyor, "kimin işi" sorusu
              // başlığı okumadan yanıtlanıyor. Kişisel bağlamda gizli.
              if (t.ownerId != null) ...[
                OwnerAvatar(ownerId: t.ownerId, size: I.sm),
                const SizedBox(width: S.sm),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: done == true ? c.inkDim : c.ink,
                        fontSize: T.strong,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.1,
                        // Üstü çizili: tamamlanmışlık yalnız kutunun rengine
                        // bırakılmıyor (WCAG 1.4.1).
                        decoration: done == true
                            ? TextDecoration.lineThrough
                            : null,
                        decorationColor: c.inkFaint,
                      ),
                    ),
                    if (meta.isNotEmpty || showsDue(t))
                      Padding(
                        padding: const EdgeInsets.only(top: S.xs),
                        child: _meta(c, meta, t),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: S.sm),
              Text(
                widget.trailing,
                style: TextStyle(
                  color: c.inkDim,
                  fontSize: T.caption,
                  fontWeight: FontWeight.w500,
                ),
              ),
              // Eylem en sağda ve **yalnız** ikon: etiketi ipucunda ve ekran
              // okuyucuda duruyor. Satırın asıl işi başlığı okutmak; ikinci
              // bir kelime, birinciyle yarışırdı.
              if (action != null)
                Padding(
                  padding: const EdgeInsets.only(left: S.xs),
                  child: IconButton(
                    onPressed: action.onPressed,
                    icon: Icon(action.icon, size: I.sm),
                    color: c.inkFaint,
                    tooltip: action.label,
                    // Yoğun: varsayılan 48'lik hedef satırı büyütüyordu.
                    // 40x40 hâlâ parmakla rahat vurulur.
                    visualDensity: VisualDensity.compact,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Başlığın altındaki satır: saat · kategori, sağında son gün rozeti (S4).
  Widget _meta(AppPalette c, List<String> meta, Task t) => Row(
    children: [
      if (meta.isNotEmpty)
        Flexible(
          child: Text(
            meta.join('  ·  '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: c.inkFaint,
              fontSize: T.caption,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      if (meta.isNotEmpty && showsDue(t)) const SizedBox(width: S.sm),
      if (showsDue(t)) DueBadge(task: t),
    ],
  );
}
