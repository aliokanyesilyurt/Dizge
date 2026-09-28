# Mobil Düzen Planı

**Durum:** **tamamlandı**. K5 için A seçildi; M1–M5 indi (28 Eylül 2026)
**Tarih:** 28 Eylül 2026
**Önceki:** `son-gun-ve-liste-temizligi-plani.md` (tamamlandı)

---

## 1. Amaç

Telefonda iki ekran kötü görünüyor (28 Eylül ekran görüntüleri):

1. **Aylık, dikey:** Günler dar ve uzun kutular. İşlerin adı hiç okunmuyor,
   yalnız renk çubuğu ya da ✓ görünüyor. Sığmayan iş yarım kesiliyor
   (12, 13, 28). Üstte iki başlık üst üste duruyor.
2. **Haftalık, yatay:** Saat ızgarasına ancak **bir saatlik** yer kalıyor.
   Üst çubukta hafta adı kesiliyor ("5 – 11 Ekim 2…").

---

## 2. Neden (koddan doğrulandı)

### 2.1 Yerleşim kararları yalnız genişliğe bakıyor, yüksekliğe bakmıyor

| Karar | Eşik | Yatay telefonda (~850 × 390 dp) |
|---|---|---|
| Kabuk: yan menü mü, üst çubuk + alt menü mü | `app_shell.dart:82` genişlik ≥ 900 | Üst çubuk **ve** alt menü |
| Haftada kaç gün | `week_view_screen.dart:64` genişlik ≥ 800 | 7 gün |
| Havuz: yan panel mi, alt şerit mi | `week_view_screen.dart:87` genişlik ≥ 900 | Alt şerit |
| Başlık düğmeleri yazılı mı | `week_header_bar.dart:90` genişlik ≥ 600 | Yazılı ("Tüm işler", "Normal", "Yeni") |

Yatay telefonda bunların hepsi "geniş olmayan" tarafa düşüyor, ama ekranın
yüksekliği yalnız ~390 dp. Dikeyde üst üste binen parçalar yaklaşık şöyle
(tahmin, görüntüye uyuyor):

| Parça | ≈ dp |
|---|---|
| Durum çubuğu | 24 |
| Uygulama çubuğu ("Program & Takvim") | 56 |
| Hafta başlık çubuğu | 70 |
| Gün başlıkları (ad + büyük rakam + sayaç) | 75 |
| **Saat ızgarası** | **~30** |
| Havuz şeridi | 50 |
| Alt menü | 80 |

### 2.2 Aylık hücrede adın yazılacak yeri kalmıyor

Dikey telefonda bir hücre ~50 dp genişliğinde. Bu genişlikten sırayla şunlar
düşülüyor: hücrenin dış boşluğu (`S.xs` × 2), iç boşluğu (`S.xs` × 2), iş
satırının kendi boşluğu, renk çubuğu (3 + `S.xs`) ve varsa ⚑ / sahip rozeti.
Geriye ada 15–20 dp kalıyor, bu da elips için bile yetmiyor
(`monthly_view_screen.dart:541`, `:553`, `:749–771`).

Sığmayan satırlar `NeverScrollableScrollPhysics` ile kırpılıyor, ama "+2
daha" gibi bir işaret yok (`:578`). Kesik yarım satır da bundan.

---

## 3. Kararlar

### K1: "Alçak ekran" diye ikinci bir koşul

Yükseklik **< 500 dp** olan ekrana **alçak** denir. (Uygularken genişlik
koşulu düştü: yatay telefon 900 dp'yi aşarsa yan menüye düşüyordu, oysa
dikey yer orada da yok.) Bu,
pratikte yatay tutulan telefon demek. Tek bir yardımcı fonksiyonda tanımlanır
(`core/` altında; bugün her ekran kendi eşiğini yazıyor) ve üç ekran da onu
kullanır.

### K2: Alçak ekranda kabuk solda ince bir ray kullanır

- Alt menünün yerine sol kenarda **`NavigationRail`** gelir: yalnız ikonlar,
  aynı beş hedef, "Menü" çekmeceyi açar.
- **Üst uygulama çubuğu kalkar.** Tema düğmesi rayın altına iner.
- Kazanç: dikeyde yaklaşık 136 dp. Izgara ~30 dp'den ~165 dp'ye çıkar.

### K3: Alçak ekranda haftalık görünüm sıkışır

- **Başlık çubuğu:** Düğmeler yalnız ikon olur. Bugün bu kural
  `width < 600` ile tetikleniyor, buna "veya alçak" eklenir. Hafta adı kısa
  yazılır ("5–11 Eki"). Dikey boşluk `S.md` yerine `S.xs` olur.
- **Gün başlıkları tek satır:** "PZT 5 · 3". Büyük rakam dairesi alçakta
  küçülür.
- **Havuz:** Alt şerit yerine sağda ince **`PoolRail`** kullanılır (zaten
  var, genişte kullanılıyor). Yatay ekranda eksik olan yükseklik, genişlik ise
  fazla.
- Alışkanlık şeridi (`DailyHabitStrip`) alçakta gizlenir. Aynı tikler Ajanda
  ve Alışkanlıklar ekranlarında duruyor.

Sonuç olarak ızgaraya ~390 dp'nin yaklaşık **250 dp**'si kalır. Normal
yoğunlukta bu 4–5 saat eder.

### K4: Dikey telefonda ayın başlığı tek satır

- Uygulama çubuğu dikeyde **kalır**, çünkü menüye ve temaya oradan
  ulaşılıyor. Ama ay başlığı küçülür: `headlineSmall` yerine `titleLarge`.
- "kaydırarak ayları gez" ipucu dar ekranda gösterilmez. Başka aydayken
  çıkan "Bugün" bağlantısı kalır.

### K5: Dikey telefonda ay = sıkı ızgara + seçili günün listesi ⟵ **karar gerekiyor**

İki yol var:

**A. Böl (önerim).** Izgara ekranın üst yarısına iner. Hücreler kareye yakın
olur ve iş başına yalnız ince bir renk çizgisi taşır (en fazla 3, fazlası
"+2"). Alt yarıda **seçili günün işleri** tam adlarıyla listelenir. Google /
Samsung takviminin telefondaki düzeni budur.

- Bugünkü "ilk dokunuş seçer, ikincisi günü açar" davranışı yerini korur.
  Seçmek artık alttaki listeyi de doldurur.
- İşi tamamlama, iptal etme ve sürükleme listedeki satırdan yapılır.
  Listedeki satır ızgaradaki bir güne sürüklenebilir (`LongPressDraggable`,
  aynı `Task` verisi).
- Kayan "+" düğmesi listenin üstüne biner, ızgaranın değil.

**B. Yalnız sıkılaştır.** Düzen aynı kalır. Dar ekranda hücrenin iç boşlukları
ve renk çubuğu kalkar, ad `T.micro` ile yazılır, sığmayan işler için "+N"
çıkar. Bu yolla her satırda 5–6 harf okunur ("Matem…"). Daha az iş, ama
sorunu yarım çözer.

İki yolda da ortak olan: **sığmayan iş kesilmez, "+N" gösterilir.**

---

## 4. Dilimler

Her dilim ayrı test + commit. Mevcut dar ekran düzen testleri (390 px)
bozulmadan geçmeli.

| # | Ne | Dosyalar | Test |
|---|---|---|---|
| M1 | `isShortScreen` yardımcısı + kabukta ray (K1, K2) | `core/…`, `app_shell.dart` | 850×390'da `NavigationRail` var, `NavigationBar` ve `AppBar` yok; 390×850'de eskisi gibi |
| M2 | Haftalık alçak düzen (K3) | `week_header_bar.dart`, `day_headers.dart`, `week_view_screen.dart` | 850×390'da taşma yok, havuz `PoolRail`, ızgara ≥ 200 dp |
| M3 | Ay başlığı tek satır (K4) | `monthly_view_screen.dart` | 390 px'te ipucu yok, başlık tek satır |
| M4 | "+N" taşma işareti (A ve B ortak) | `monthly_view_screen.dart` | 5 işli günde kesik satır yok, "+N" var |
| M5 | K5'te seçilen yol (A: alt liste / B: sıkı hücre) | `monthly_view_screen.dart` (liste ayrı dosya değil: hücredeki özel `_TaskBox`'ı kullanıyor) | A: gün seçilince liste doluyor, satırdan tamamlanıyor; B: 390 px'te ad görünüyor |

Masaüstü ve geniş ekran (≥ 900) hiç değişmez.

---

## 5. Açık sorular

1. ~~K5: A mı, B mi?~~ **A** (28 Eylül).
2. Yatay telefonda aylık görünüm: M1'le ray gelince aylık da ~136 dp kazanır.
   Ayrıca bir şey yapmayı düşünmüyorum. Görüp karar verelim.
