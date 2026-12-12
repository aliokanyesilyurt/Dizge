import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/pool_labels.dart';
import '../data/app_store.dart';
import '../theme/icons.dart';
import '../widgets/cancel_action.dart';
import '../widgets/ink_targets.dart';
import '../widgets/quick_add_sheet.dart';
import '../widgets/task_editor_sheet.dart';
import '../widgets/undo_toast.dart';
import 'task_list_scaffold.dart';

/// Kenarda bekleyen işler — havuzun ikinci kapısı.
///
/// Havuz bugüne kadar yalnız haftalık ızgaranın sağ kenarındaydı ve **boşken
/// hiç görünmüyordu**: hiç kullanmamış biri için ekranda sıfır iz vardı.
/// "Havuzun nerede olduğu belli değil" şikâyetinin sebebi buydu — özelliğin
/// eksikliği değil, keşfedilemezliği (plan K4).
///
/// Haftalık şerit yerinde kalıyor: sürükle-bırak hedefi olarak orada olması
/// gerekiyor. Değişen tek şey, havuzun artık kenar çubuğunda da bir satırı
/// olması.
class PoolScreen extends ConsumerWidget {
  const PoolScreen({super.key});

  static const _months = [
    'Oca',
    'Şub',
    'Mar',
    'Nis',
    'May',
    'Haz',
    'Tem',
    'Ağu',
    'Eyl',
    'Eki',
    'Kas',
    'Ara',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pooled = ref.watch(poolProvider);
    final store = ref.read(appStoreProvider);

    return TaskListScaffold(
      title: kPoolName,
      subtitle: pooled.isEmpty
          ? 'önce yaz, sonra günlere dağıt'
          : '${pooled.length} iş bekliyor · en uzun bekleyen üstte',
      emptyIcon: Ic.tray,
      // Boş durum bir kusur değil, bir tarif: kullanıcı buraya işin nasıl
      // geldiğini öğrenmek için de girer.
      emptyText:
          'Havuz boş.\nBir işi "Bugün iptal" ile takvimden '
          'çekince burada birikir. Silinmez, unutulmaz.',
      tasks: pooled,
      // Havuzdaki iş hangi günden çekildiyse o gün yazıyor: geri koyarken
      // "ne zamandı bu" sorusunun cevabı satırda dursun.
      trailingTextFor: (t) => '${t.date.day} ${_months[t.date.month - 1]}',
      // Onay kutusu (S2): havuzdaki iş takvime konmadan da yapılabiliyor.
      // İşaretlemek onu bugüne tamamlanmış olarak indirir, yani satır
      // listeden düşer — havuzda bitmiş iş hiç durmaz, kutu hep boş görünür.
      isDone: (_) => false,
      onToggleDone: (t) => completeFromPool(context, store, t),
      actionFor: (t) => TaskRowAction(
        icon: Ic.calendarCheck,
        label: 'Takvime geri koy',
        onPressed: () {
          store.pullFromPool(t);
          offerUndo(context, 'Takvime kondu', () => store.moveToPool(t));
        },
      ),
      onTap: (t) => showTaskEditor(context, date: t.date, existing: t),
      // "Yeni" artık var (plan H4): havuz yalnız takvimden çekilenin bekleme
      // yeri değil, işin doğduğu yer de. Önce buraya yazılır, sonra günlere
      // dağıtılır.
      onAdd: () => showQuickAdd(context, date: DateTime.now(), toPool: true),
      onInk: inkPool(store),
    );
  }
}
