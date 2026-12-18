# Çoklu Seçim Planı

**Durum:** ✅ S1–S4 indi (18 Aralık), testler geçiyor (1124). Cihazda
denenmedi, sürüm bekliyor.
**Tarih:** 18 Aralık 2026

**Kararlar (kullanıcı, 18 Aralık):** çubukta üç eylem yeter; birlikte
taşıma (S4) aynı turda. Uygulamada "Kenara al" adı kaldırılmış olduğu için
(havuz adı testi) çubuktaki düğme **"İptal et"** oldu — davranış aynı: tek
günlük iş havuza, rutin o gün atlanır.

---

## 1. İstenen (kullanıcı, 18 Aralık)

> "Masaüstünde dosyaları seçebildiğim gibi o haftaki işleri de mouse sol tık
> basarak veya Ctrl basarak istediğim sayıda seçebileyim; aynı şekilde aylık
> görünümde de. Günlükte ise Ctrl ile seçebileyim; kaydırmaya gerek yok,
> saatin üstünden de işi seçebileyim."

Üç görünüm, iki yöntem:

| Görünüm | Sol tıkla sürükleyip kutu çizme | Ctrl + tık |
|---|---|---|
| Haftalık | ✔ | ✔ |
| Aylık | ✔ | ✔ |
| Günlük | — | ✔ (kartlarda **ve saat diskinin diliminde**) |

---

## 2. Bugün ne var (koddan doğrulandı)

| Yer | Sol tık | Sol tıkla sürükleme | Ctrl |
|---|---|---|---|
| Haftalık boş alan (`week_time_grid.dart` `_onEmptyTap`) | O saate iş ekler | **Hiçbir şey** (masaüstünde fareyle kaydırma kapalı) | Yok |
| Haftalık blok (`event_block.dart`) | Önizleme kartı | Uzun basınca taşıma | Yok |
| Haftalık "Saatsiz" şeridi (`untimed_row.dart`) | Düzenleyici | `Draggable` (hemen taşır) | Yok |
| Aylık hücre boşluğu | Günü seçer (alt liste) | Hiçbir şey | Yok |
| Aylık iş satırı (`_MonthTaskRow`) | Tamamla/geri al | `Draggable` (hemen taşır) | Yok |
| Günlük kart (`_TaskCard`) | Diskte **tek** işi vurgular (`_selected`) | `Draggable` | Yok |
| Günlük saat diski (`DayPieChart`) | O saate hızlı ekleme | Havuzdan bırakma | Yok |

Uygulamada çoklu seçim **hiç yok**; klavye kısayolu da yok. Boş alanda sol
tıkla sürükleme bugün boşta — kutu çizmek hiçbir şeyi bozmadan oraya oturuyor.

---

## 3. Davranış (masaüstü dosya gezgini gibi)

**Ctrl + tık** (Mac'te ⌘): iş seçime girer / çıkar. Önizleme, tamamlama,
düzenleyici **açılmaz** — Ctrl'li tık yalnız seçimdir.

**Kutu çizme** (haftalık, aylık): boş bir yerde sol tuşa basıp sürükle →
yarı saydam vurgu renginde dikdörtgen. Kutuya **değen** her iş seçilir
(gezgindeki gibi tamamen içine alması gerekmez).
- Ctrl basılıyken çizilen kutu mevcut seçime **ekler**; basılı değilken
  seçimi **yeniler**.
- Sürükleme 6 px'i geçmezse kutu değil, eskisi gibi **tık** sayılır
  (boş saate iş ekleme bozulmasın).
- Haftalıkta kutu ızgaranın alt/üst kenarına gelince ızgara kendiliğinden
  kayar (sürükleyip taşımadaki otomatik kaydırmanın aynısı).
- Kutu bir işin **üstünden** başlamaz — orası işin kendi jestlerinin
  (önizleme, taşıma). Gezginde de dosyanın üstünden başlayan sürükleme
  dosyayı taşır.

**Seçimi bırakma:** Esc, boş alana Ctrl'siz tık (bu tık iş **eklemez**,
yalnız seçimi kapatır — önizleme kartındaki kuralla aynı), ya da çubuktaki ✕.
Hafta/ay/gün değişince seçim kapanır.

**Seçili iş görünümü:** vurgu renginde 2 px çerçeve + sol üstte küçük ✓
işareti (renk tek başına bilgi taşımasın). Seçimsiz işler soluklaşmaz.

**Günlük:**
- Karta Ctrl + tık → seçime ekler/çıkarır.
- **Saat diskinde** bir işin dilimine Ctrl + tık → o iş seçilir (listeyi
  kaydırmaya gerek kalmaz). Ctrl'siz tık eskisi gibi o saate hızlı ekleme.
- Bugünkü tek-iş vurgusu (`_selected`) seçim kümesine dönüşür: diskte
  seçili dilimler parlak, diğerleri soluk — bugünkü görünümün çoğulu.
- Kutu çizme yok (istenmedi).

**Dokunmatik (Android):** bu dilimde değişmiyor. Ctrl yok, sürükleme kaydırma.
Telefonda istenirse ayrı iş ("uzun bas → seçim kipi").

---

## 4. Seçilenlerle ne yapılır — ❓ ONAY

Seçim olunca ekranın altında yüzen bir **seçim çubuğu** belirir:

```
┌───────────────────────────────────────────────────────────────┐
│  3 iş seçildi   ✓ Tamamla   ↷ İptal et   🗑 Sil   ✕           │
└───────────────────────────────────────────────────────────────┘
```

| Düğme | Ne yapar | Geri al |
|---|---|---|
| ✓ Tamamla | Hepsini o günlerinde tamamlandı yapar (hepsi bittiyse "Geri al") | 5 sn toast |
| ↷ İptal et | Tek günlük iş havuza, rutin o gün atlanır — bloktaki "Bugün iptal"in aynısı | 5 sn toast |
| 🗑 Sil | Hepsini siler; rutin varsa "yalnız o gün mü, hepsi mi" sorusu bir kez sorulur | 5 sn toast |
| ✕ | Seçimi bırakır | — |

Klavye: **Delete** = Sil, **Esc** = bırak, **Ctrl+A** = görünümdeki bütün işler.

**Birlikte taşıma** (seçilenlerden birini sürükleyince hepsi aynı farkla
kayar) ayrı dilim **S4** olarak önerildi: yeni gün/saat çakışma kuralları,
hayalet çizimi ve sayfa çevirme taşıması (`DragCarry`) tek iş için yazıldı;
çoklu hâli en riskli kısım. İstersen S1–S3 ile birlikte yaparım, istersen
sonra.

> **Sorular:**
> 1. Çubuktaki üç eylem yeterli mi? (Renk/kategori değiştir, "başka güne
>    taşı" da eklenebilir.)
> 2. Birlikte sürükleyip taşıma (S4) bu turda mı, sonra mı?

---

## 5. Yapı (widget ağacı)

Yeni dosya `lib/core/task_selection.dart`:

```dart
/// Seçili işler. Anahtar iş + gün (+ çoklu saatte tekrarın saati): aynı rutin
/// pazartesi ve çarşamba ayrı ayrı seçilebilsin.
class TaskSelectionController extends ChangeNotifier {
  Set<SelectionKey> keys;
  bool contains(Task t, DateTime day, [double? hour]);
  void toggle(...); void addAll(...); void replaceWith(...); void clear();
}
final taskSelectionProvider = ChangeNotifierProvider(...);
bool get ctrlHeld => HardwareKeyboard.instance.isControlPressed
                  || HardwareKeyboard.instance.isMetaPressed;
```

Yeni widget'lar:
- `lib/widgets/selection/marquee.dart` — `MarqueeSelect`: boş alandaki
  `Listener` (fare, sol tuş) → dikdörtgeni çizer, bırakınca/gezinirken
  `hitRects` ile kesişenleri bildirir. Haftalık ve aylık ortak kullanır.
- `lib/widgets/selection/selection_bar.dart` — `SelectionBar`: alttan kayan
  çubuk (`AnimatedSlide`), eylemler `AppStore` üzerinden, geri alma
  `offerUndo` ile. Bildirimler `showToast`tan geçer.
- `lib/widgets/selection/selection_shortcuts.dart` — Esc / Delete / Ctrl+A
  için `CallbackShortcuts` sarmalayıcısı.

Dokunulan yerler:
- `week_time_grid.dart`: zemin katmanı (2) `MarqueeSelect`'e sarılır; her
  blok çizilirken dikdörtgeni kaydedilir (`_blockRects`); boş tık seçim
  açıkken yalnız seçimi kapatır.
- `event_block.dart`: `onTap` başında `ctrlHeld` → `onSelectToggle`;
  `selected` bayrağı çerçeve + ✓ çizer.
- `untimed_row.dart`, `monthly_view_screen.dart` `_MonthTaskRow`:
  Ctrl + tık seçim; `Draggable` Ctrl basılıyken başlamaz.
- `monthly_view_screen.dart` ızgarası: hücre boşluklarına `MarqueeSelect`;
  satırların dikdörtgenleri `GlobalKey` ile toplanır.
- `day_view_screen.dart`: `_selected` → `taskSelectionProvider`; kart ve
  disk Ctrl + tıkla seçer.
- `day_pie_chart.dart`: `taskAt(local)` (açı + yarıçap → dilimdeki iş);
  `selected: Task?` → `selectedIds: Set<String>`.
- `week_view_screen.dart`, `monthly_view_screen.dart`, `day_view_screen.dart`:
  `Stack` içine `SelectionBar`, sayfa değişince `clear()`.

Yeni model, göç ya da senkron değişikliği **yok** — seçim yalnız ekranda.

---

## 6. Dilimler

| # | İş | Test |
|---|---|---|
| S1 | `TaskSelectionController` + `SelectionBar` + kısayollar; **günlük**: kart ve saat diski Ctrl + tık | Ctrl + tık seçer/bırakır; diskte dilime Ctrl + tık işi seçer, Ctrl'siz tık hızlı ekleme açar; çubuktaki Tamamla/Sil + geri al |
| S2 | **Haftalık**: blok ve saatsiz satırda Ctrl + tık; boş alanda kutu çizme; otomatik kaydırma | Kutu kesişen blokları seçer; 6 px altı sürükleme tık sayılır ve iş ekler; seçim açıkken boş tık yalnız kapatır; Ctrl'li kutu ekler |
| S3 | **Aylık**: satırda Ctrl + tık, hücrelerde kutu çizme | Ctrl + tık tamamlamaz, seçer; kutu birden çok hücredeki satırları seçer; ay değişince seçim kapanır |
| S4 | (❓) Seçilenleri birlikte sürükleyip taşıma | — |

Her dilim sonunda `flutter analyze` + bütün testler; `kNextNotes`'a madde.

---

## 7. Ne indi (18 Aralık)

- `core/task_selection.dart` — `TaskSelection` (iş + gün anahtarı),
  `selectionModifierHeld`.
- `widgets/selection/` — `SelectionScope`, `MarqueeSelect` + `SelectableItem`
  (yalnız fare, 6 px eşik, kenarda kendiliğinden kaydırma, kalem modunda
  kapalı), `SelectionBar` + eylemler (tek bildirim, tek geri alma),
  `SelectionShortcuts` (Esc / Delete / Ctrl+A; metin alanında devre dışı).
- `AppStore.shiftTasks` — birlikte kaydırma kuralları (§ kodda).
- Haftalık: blok ve saatsiz şeritte Ctrl + tık; boş alandan kutu; seçili
  blok sürüklenince grup hayaletleri ve `onMoveGroup`; havuza bırakılan grup
  = "İptal et"; sayfa çevirerek taşımada da grup.
- Aylık: satırda Ctrl + tık, hücre boşluğundan kutu, seçili satır
  sürüklenince seçilen tek günlük işler aynı gün farkıyla kayar (rutinler
  kımıldamaz, H2).
- Günlük: kartta ve saat diskinde Ctrl + tık; çubuk varken "Yeni iş" çekilir.
- Yan düzeltme: günlükte başka güne geçince kart tiki `widget.date`'e
  yazılıyordu, artık gösterilen güne.
- `PageSwipe` kutu çizilirken sayfa çevirmiyor.
- Test: `test/coklu_secim_test.dart` (25).

Bilinen sınırlar: saatsiz şerit kutu çizmeye girmiyor (yalnız Ctrl + tık);
sayfa çevirerek grup taşırken öteki sayfada yalnız tutulan bloğun hayaleti
çiziliyor; dokunmatikte seçim yok.
