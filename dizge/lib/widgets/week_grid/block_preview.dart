/// Bloğun iki hafif kopyası: tıklayınca açılan önizleme ve sürüklenen hayalet.
library;

import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../models/task.dart';
import '../../theme.dart';
import '../cancel_action.dart';
import '../owner_avatar.dart';
import '../pressable.dart';
import '../task_check.dart';

/// Bloğa tıklayınca açılan hafif önizleme.
///
/// Neden doğrudan düzenleyici değil: bir işin ne olduğuna bakmak, onu
/// değiştirmekten çok daha sık yapılan bir şey. Tam sheet ekranı kaplayıp
/// takvimi gizliyordu; burada hafta arkada durmaya devam ediyor. Düzenlemek
/// isteyen tek tıkla oraya geçiyor.
class Preview extends StatelessWidget {
  const Preview({
    super.key,
    required this.task,
    required this.day,
    required this.done,
    required this.onEdit,
    required this.onToggleDone,
    this.cancelled = false,
    this.onCancel,
    this.onDeleteWeek,
    this.onSplit,
  });

  final Task task;
  final DateTime day;
  final bool done;
  final VoidCallback onEdit;

  /// İşin **bu gününü** tamamlar / geri alır.
  ///
  /// Kart açıldığında görünen ilk şey bu kutu. Eskiden burada yalnız
  /// tamamlanmışlığı *bildiren* soluk bir ✓ ikonu vardı: takvimden bir işi
  /// yaptım demenin hiçbir yolu yoktu, tek yer gün görünümüydü.
  final VoidCallback onToggleDone;

  /// İş bu gün için iptal edilmiş mi? Başlığın üstü çizili görünmesini de bu
  /// belirliyor: iptal edilen iş, tamamlanan iş gibi "bugünkü listeden düştü".
  final bool cancelled;

  /// İşin bu gününü iptal eder / iptali geri alır. Tek düğme, tek etiket:
  /// rutinde günü atlamak, tek günlük işte havuza almak demek ama kart bunu
  /// bilmiyor (plan K3). Havuz bağlanmamışken null.
  final VoidCallback? onCancel;

  /// Rutini bu haftanın tüm günlerinden siler / gizler.
  final VoidCallback? onDeleteWeek;

  /// "İşi böl" — dokunmatikte sağ tık yok, uzun basmayı bilmeyen de buradan
  /// ulaşsın. Bölünemeyen işte null.
  final VoidCallback? onSplit;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final style = c.event(task.color, done: done);

    // Bloğun kendisinde yer yok diye kırpılan alanlar burada tam görünür.
    final details = <(IconData, String)>[
      (Ic.clock, task.timeString),
      // Bölünmüş işte parçalar ve net süre: "09:00–12:00 · 13:00–15:00".
      if (task.hasGaps)
        (
          Ic.scissors,
          '${task.segmentsString} · ${task.durationString} çalışma',
        ),
      if (task.repeat.type != RepeatType.once)
        (Ic.repeat, task.repeat.describe(task.date)),
      if (task.categoryName.isNotEmpty) (Ic.tag, task.categoryName),
      if (task.place.isNotEmpty) (Ic.mapPin, task.place),
      if (task.note.isNotEmpty) (Ic.notepad, task.note),
    ];

    return ConstrainedBox(
      // 260px'ti; "Kenara al" eklenince iki düğme 43 piksel taştı. Düğmelerden
      // birini ikona indirmek yerine kart genişledi: ikisi de tek kelimeyle
      // anlaşılmayan eylemler.
      constraints: const BoxConstraints(maxWidth: 320),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Bloktaki şeridin küçük yankısı: hangi bloğu açtığın belli olsun.
              Container(
                width: 3,
                height: 16,
                margin: const EdgeInsets.only(top: S.hair, right: S.sm),
                decoration: BoxDecoration(
                  color: style.stripe,
                  borderRadius: R.radiusHair,
                ),
              ),
              Expanded(
                child: Text(
                  task.title.isEmpty ? 'Başlıksız' : task.title,
                  style: TextStyle(
                    color: c.ink,
                    fontSize: T.strong,
                    fontWeight: FontWeight.w600,
                    height: 1.25,
                    decoration: (done || cancelled)
                        ? TextDecoration.lineThrough
                        : null,
                  ),
                ),
              ),
              // Durum bildiren ikonun yerinde artık dokunulabilir bir kutu
              // var. Aynı köşe, aynı boy — fark, işe yarıyor olması.
              TaskCheck(
                done: done,
                onToggle: onToggleDone,
                label: task.title.isEmpty ? 'Başlıksız' : task.title,
              ),
            ],
          ),
          const SizedBox(height: S.sm),
          // "Kimin işi" satırı (Y4.4f). Detay listesinin **üstünde**: saatten
          // önce gelen soru, paylaşılan bir takvimde "bu benim mi" sorusu.
          // Kişisel bağlamda kendini gizliyor.
          if (task.ownerId != null)
            Padding(
              padding: const EdgeInsets.only(bottom: S.xs),
              child: OwnerLine(
                ownerId: task.ownerId,
                style: TextStyle(
                  color: c.inkDim,
                  fontSize: T.caption,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          for (final (icon, text) in details)
            Padding(
              padding: const EdgeInsets.only(bottom: S.xs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: I.xs, color: c.inkFaint),
                  const SizedBox(width: S.xs),
                  Expanded(
                    child: Text(
                      text,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: c.inkDim,
                        fontSize: T.caption,
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: S.sm),
          // İki kat: üstte ikincil eylemler, altta tam genişlikte "Düzenle".
          // Eskiden hepsi tek `Wrap`'teydi; üç ikincil eylem varken "Düzenle"
          // tek başına ikinci satıra düşüp sağda sarkıyordu — kart taşmış
          // gibi görünüyordu. Artık ikinci satır her zaman var ve kasıtlı.
          // İkinciller hâlâ `Wrap`: "İptali geri al" ya da büyük metin
          // ölçeğinde kendi içinde kırılabilsinler.
          Wrap(
            spacing: S.xs,
            runSpacing: S.xs,
            children: [
              // "Bugün iptal" burada, sağ tık menüsünde olduğu gibi: sağ tık
              // dokunmatik ekranda hiç yok, menüye orada ulaşılamıyor.
              // Önizleme her iki girdi türünde de tek dokunuşla açılıyor.
              //
              // Tek düğme: eskiden rutin "Bugün atla", tek günlük iş "Kenara
              // al" diyordu ve kart hangisini çizeceğine kendisi karar
              // veriyordu. İki etiket aynı niyetin iki adıydı.
              //
              // İkonsuz: iki kelimelik etiketin yanında ikon, sıranın
              // kırılma eşiğini boş yere aşağı çekiyordu.
              if (onCancel != null)
                Pressable(
                  child: ShadButton.ghost(
                    size: ShadButtonSize.sm,
                    onPressed: onCancel,
                    child: Text(cancelLabel(cancelled)),
                  ),
                ),
              if (onDeleteWeek != null && task.isRoutine)
                Pressable(
                  child: ShadButton.ghost(
                    size: ShadButtonSize.sm,
                    onPressed: onDeleteWeek,
                    child: const Text('Bu haftayı sil'),
                  ),
                ),
              if (onSplit != null)
                Pressable(
                  child: ShadButton.ghost(
                    size: ShadButtonSize.sm,
                    onPressed: onSplit,
                    child: const Text('İşi böl'),
                  ),
                ),
            ],
          ),
          const SizedBox(height: S.xs),
          Pressable(
            child: ShadButton.outline(
              size: ShadButtonSize.sm,
              width: double.infinity,
              onPressed: onEdit,
              child: const Text('Düzenle'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Sürüklenirken parmağı takip eden yükseltilmiş kopya + canlı saat rozeti.
class DragPreview extends StatelessWidget {
  const DragPreview({super.key, required this.task, required this.label});

  final Task task;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final style = c.event(task.color);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: style.fill,
        borderRadius: R.radiusXs,
        border: Border.all(color: c.surface, width: 1.5),
        boxShadow: c.shadowLg,
      ),
      // Sürüklenen kopya da yerdeki blokla aynı dili konuşur: solda şerit,
      // gövdede aynı soluk zemin. Farklı görünseydi parmağın altındaki şeyin
      // bırakılınca neye dönüşeceği belirsiz kalırdı.
      child: ClipRRect(
        borderRadius: R.radiusXs,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(width: 3, child: ColoredBox(color: style.stripe)),
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(S.xs, S.xs, S.xs, S.xs),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          color: style.ink,
                          fontFamily: kMonoFamily,
                          fontFamilyFallback: kFontFallback,
                          fontSize: T.micro,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: S.hair),
                      Flexible(
                        child: Text(
                          task.title.isEmpty ? 'Başlıksız' : task.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: style.ink.withValues(alpha: 0.9),
                            fontSize: T.micro,
                            height: 1.15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
