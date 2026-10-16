# İşi Böl Planı — Tek İşi Arada Boşlukla Bölmek

**Durum:** M0–M5 indi (16 Ekim 2026); sürüm bekliyor
**Tarih:** 16 Ekim 2026
**Önceki:** `zaman-araliklari-ve-adlandirma-plani.md` (çoklu saat, süresiz iş),
`havuz-ve-surukleme-plani.md` (uzun basma = taşıma)

---

## 1. İstenen

Bir işin zaman bloğunun arasına uzun bir mola konabilsin. Aynı işten iki kopya
açmak yerine **tek iş, iki parça**: arada boşluk, toplam çalışma süresi yine
işin süresi. Bölmek pratik olsun — **uzun basarak** yapılabilsin.

Örnek: "Rapor yaz", 3 saat. 09:00'da başlıyor, 10:30'da 1 saat öğle molası →
takvimde **09:00–10:30** ve **11:30–13:00** iki blok, aralarında kesik çizgili
boşluk ("Ara · 1 sa" yazısı ayardan açılır, varsayılan kapalı). İş tek; tik, renk, not, kategori ortak. Rapor 3 saat
sayar, 4 değil.

---

## 2. Bugün ne var (doğrulandı)

| Ne | Nerede | Durum |
|---|---|---|
| Süre | `models/task.dart` `durationHours` | Tek parça; `endHour = start + süre` |
| Çoklu saat | `timesOfDay` | Aynı işin *tekrarı* (ilaç dozu) — mola değil, her tekrar ayrı tiklenir |
| Uzun basma | `week_time_grid.dart:227` `_onDragStart` | Bloğu taşır. **Yerinde bırakılınca hiçbir şey yapmıyor** (`_onDragEnd`: "yerinde bırakıldı → return") |
| Tık | `event_block.dart` `_preview.toggle` | Önizleme kartı (Düzenle, Yaptım, Kenara al) |
| Sağ tık | `ShadContextMenuRegion` | Yaptım / Düzenle / Kopyala / Kenara al / Sil |
| Süre çekme | `_onResizeStart` | Bloğun alt tutamacı |
| Rapor | `productivity_report.dart:129` | `durationHours` toplar → net çalışma süresi doğru kalır |
| Pasta | `day_pie_chart.dart:144` | `endHour − startHour` kullanıyor → molayı sayardı, düzeltilecek |
| Ekip takvimi | `member_calendar.dart:264` | Meşgul aralık = tek parça → molada "boş" görünmeli |

**Kritik bulgu:** "Uzun bas → kımıldatmadan bırak" hareketi bugün boşta. Taşıma
ile çakışmadan bölmeyi buraya oturtabiliyoruz.

---

## 3. Model (M0) — göç yok

```dart
class TaskGap {
  final double after;   // kaç saat çalıştıktan sonra (net süre içinde)
  final double length;  // mola uzunluğu (saat)
}
List<TaskGap> gaps;   // Task'ta; boş => tek parça (bugünkü davranış)
```

- **`durationHours` net çalışma süresi olarak kalıyor.** Rapor, hedef, Pomodoro
  hiç değişmeden doğru sayar — kullanıcının dediği "toplam çalışma saati".
- Mola **başlangıca göre değil, çalışma süresine göre** tutuluyor (`after`):
  blok taşındığında parçalar birlikte kayar, ayrıca hesap gerekmez.
- Yeni getter'lar:
  - `spanHours` = süre + molalar (takvimde kapladığı yer)
  - `endHour` → `start + spanHours` (duvar saati bitişi)
  - `segments` → `[(09.0, 10.5), (11.5, 13.0)]` — çizim, pasta, ekip
    takvimi, çakışma hepsi buradan okur. Tek kapı.
- JSON'a `gaps` anahtarı (payload) — **sunucu göçü gerekmiyor**. Eski sürüm
  anahtarı tanımaz, işi tek parça görür (zararsız).
- Kısıtlar: çoklu saatli (`hasManyTimes`) ve süresiz işte mola yok; mola
  parçanın kenarına yapışamaz (her parça en az 15 dk). **Mola sayısı sınırsız**
  (16 Ekim kararı) — tüm gün tek iş yapan biri istediği kadar bölebilir.
- **İki bölme biçimi** (16 Ekim isteği — "9–15 dersim var, yalnız öğle arasını
  bölmek istiyorum"):
  - **Bitiş kaysın:** çalışma süresi korunur, iş molası kadar uzar
    (3 sa rapor + 1 sa ara → 13:00'te biter).
  - **Bitiş kalsın:** ara bloğun içinden oyulur, bitiş yerinde durur, çalışma
    süresi kısalır (09–15 ders + 12–13 öğle → 09–12 · 13–15, 5 sa).
  - Modelde ikisi aynı kayıt; fark yalnız bölme anında `durationHours`'a
    dokunulup dokunulmaması. Varsayılan: işaretli **Kımıldatılamaz** (`isFixed`)
    işte "kalsın", esnek işte "kaysın"; kartta tek dokunuşla değişir.

---

## 4. Etkileşim

### 4a. Uzun bas → seçenekler → İşi böl (ana yol, 16 Ekim kararı)

1. Bloğa uzun bas → bugünkü gibi titreşim.
2. **Parmağı oynatmadan bırakırsan** bloğun yanında **seçenek menüsü** açılır
   (sağ tık menüsünün aynısı, en üstte yeni satır):
   **İşi böl** · Yaptım · Düzenle · Kopyala · Kenara al · Sil
3. **Oynatırsan** → bugünkü taşıma; menü açılmaz.
4. "İşi böl" → basılan noktada (15 dk'ya yuvarlanmış) **Böl kartı**:

```
┌──────────────────────────────────┐
│  12:00'den böl                   │
│  Ara: [15 dk] [30 dk] [45 dk] [1 sa] [Özel…]
│  Bitiş: (•) 15:00'te kalsın      │
│         ( ) 15:30'a kaysın       │
│                 [Vazgeç] [Böl]   │
└──────────────────────────────────┘
```

   Varsayılan **30 dk** seçili. Kart açıkken blokta basılan yerde kesik bir
   çizgi önizleme olarak durur.

### 4b. Diğer kapılar (keşfedilebilirlik)
- Önizleme kartına ve sağ tık menüsüne **"İşi böl"** satırı → ortadan böler,
  aynı kart açılır.
- Düzenleyicide (Süre satırının altında) **Aralar** listesi:
  "10:30 · 1 sa  ✕". Saat ve uzunluk buradan da değişir.

### 4c. Molayı kaldırmak / değiştirmek
- Aradaki boşluğa dokun → küçük kart: **Uzat/Kısalt** (±15 dk) ve
  **Birleştir** (molayı kaldırır, iş yeniden tek parça).
- Birleştir'den sonra geri alma bildirimi (`undo_toast`), diğer işlemler gibi.

---

## 5. Görünüm (widget ağacı)

```
WeekTimeGrid._blocks
 └─ her occurrence için task.segments
     ├─ Positioned(segment 1) → EventBlock(part: first)   ← başlık + "09:00–10:30"
     ├─ Positioned(boşluk)    → GapTile                  ← yeni, week_grid/gap_tile.dart
     │     kesik dikey çizgi işin renginde; "Ara · 1 sa" hapı yalnız ayar açıksa
     └─ Positioned(segment 2) → EventBlock(part: rest)    ← başlık soluk + "devam"
```

- **Boşluktaki yazı ayarlanabilir** (16 Ekim isteği): Hesap → Görünüm'de
  **"Arayı yaz"** anahtarı (`appearance_section.dart`, bugünkü yoğunluk
  anahtarının yanında). **Varsayılan kapalı** — ilk kurulumda boşluk yalnız
  kesik çizgiyle görünür, yazı yok. Açılınca ortada "Ara · 1 sa" hapı çıkar.
  Tercih `GridDensityController` deseniyle yerel kutuda (`settings.gapLabel`)
  tutulur; ilk karede doğru çizilir, cihaza özeldir. Yazı kapalıyken de boşluğa
  dokunma (§4c) çalışır.
- Tik ikisinde de aynı: birini işaretlemek işi işaretler (iki parça birlikte
  üstü çizilir).
- **Taşıma**: hangi parçadan tutulursa tutulsun bütün iş kayar; hayalet de
  parçalı çizilir.
- **Süre çekme**: tutamaç yalnız **son** parçada; son parçayı uzatır/kısaltır.
- **Çakışma**: her parça kendi aralığıyla yerleşir → molaya başka bir iş
  konabilir ve sıkıştırılmaz (molanın asıl amacı bu).
- Gün görünümü kartı: `09:00–10:30 · 11:30–13:00` (3 sa).
- Pasta: iki dilim, aralık boş.
- Ekip takvimi: mola saatleri boş görünür.

---

## 6. Dilimler

| # | İş | Dosyalar | Kabul |
|---|---|---|---|
| **M0** | `TaskGap`, `gaps`, `segments`, `spanHours`, JSON; `endHour` düzeltmesi | `models/task.dart` | Birim testi: 3 sa + 1 sa mola → iki parça, `durationHours` 3, `endHour` 13:00; JSON gidiş-dönüş |
| **M1** | Mağaza işlemleri: `addBreak`, `updateBreak`, `removeBreak` (geri almalı) | `data/app_store.dart` | Kısıtlar (min parça, çoklu saat) testli |
| **M2** | Izgarada parçalı çizim + `GapTile`; taşıma/hayalet/süre çekme parçalara uyar | `week_time_grid.dart`, `week_grid/event_block.dart`, `week_grid/gap_tile.dart` | Widget testi: iki blok + boşluk görünür, taşıma ikisini kaydırır |
| **M2b** | "Arayı yaz" ayarı (varsayılan kapalı) | `core/gap_label_controller.dart`, `account/appearance_section.dart`, `gap_tile.dart` | Test: ilk açılışta yazı yok; anahtar açılınca hap görünür, yeniden açılışta hatırlanır |
| **M3** | Uzun bas-bırak → seçenek menüsü → "İşi böl" → Böl kartı (ara uzunluğu + bitiş kalsın/kaysın); önizleme + sağ tık "İşi böl" | `week_time_grid.dart` `_onDragEnd`, `week_grid/split_sheet.dart` | Widget testi: oynatmadan bırak → menü; oynatınca menü yok, taşıma var |
| **M4** | Boşluğa dokun → Uzat/Kısalt/Birleştir; düzenleyicide Molalar | `gap_tile.dart`, `task_editor_sheet.dart` | Birleştir sonrası tek parça + geri al |
| **M5** | Gün kartı, pasta, ekip takvimi, Günü Kurtar parçalara geçer | `day_view_screen.dart`, `day_pie_chart.dart`, `member_calendar.dart`, `day_rescue.dart` | İlgili testler + tüm takım yeşil |

Sürüm: M5 sonunda tek sürüm (APK + Windows zip).

---

## 7. Kararlar (16 Ekim 2026)

1. **Ad:** eylem **"İşi böl"**; aradaki boşluğun adı **"Ara"** ("mola" her
   durumu anlatmıyor — dersin öğle arası bir mola değil). Ayar: **"Arayı yaz"**,
   varsayılan kapalı.
2. **Ana yol:** uzun bas → (oynatmadan bırak) seçenek menüsü → **İşi böl**.
   Oynatınca taşıma, bugünkü gibi.
3. **Varsayılan ara:** ilk bölmede 30 dk.
4. **Ara sayısı sınırsız**; tek kural her parçanın en az 15 dk olması.
5. **Bitiş kalsın / kaysın** seçimi kartta; varsayılan Kımıldatılamaz işte
   "kalsın", esnek işte "kaysın".
