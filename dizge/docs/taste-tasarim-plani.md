# Taste Tasarım Planı: Kalan İzleri Silmek

**Durum:** ✅ **T1–T7, T9–T12 indi (11 Ekim).** T8 (Karşılama) gözden geçirildi, değişiklik gerekmedi. Kapsam kullanıcı isteğiyle genişledi (§6).
**Tarih:** 11 Ekim 2026
**Önceki:** `neon-tema-plani.md` (renk), `gorunum-cilasi-plani.md` (ritim), `ozel-gun-gorunurlugu-plani.md`
**Araç:** `design-taste-frontend` (Taste skill v2)

---

## 1. Okuma

> Bunu şöyle okuyorum: **yoğun bir planlama uygulamasının korumalı yenilenmesi**
> (tek kullanıcı + küçük ekip), neon-koyu bir dille, **mevcut token sistemine**
> (`T` / `S` / `R` / `Motion` + shadcn köprüsü) yaslanarak.

**Dürüst not:** Taste paketi açılış sayfaları ve portfolyolar için yazılmış.
Kendi §13'ü "yoğun ürün arayüzü ve yerel mobil" işleri kapsam dışı sayıyor.
Bu yüzden paketin **tamamı değil, ürüne taşınabilen kuralları** uygulanıyor:
renk disiplini, köşe kilidi, durumlar (yükleme / boş / hata), dokunsal geri
bildirim, kısa çizgi yasağı, azaltılmış hareket. "Hero", "bento", "logo
duvarı" gibi pazarlama kuralları yalnız **Karşılama** ekranına ve ileride
yapılacak bir tanıtım sayfasına uygulanır.

**Kadranlar** (korumalı yenileme = mevcudu eşle):
`DESIGN_VARIANCE 3` · `MOTION_INTENSITY 4` · `VISUAL_DENSITY 6`

---

## 2. Ölçüm (11 Ekim, tahmin değil)

Önceki cilalar iyi iş çıkarmış. Taste'in en çok kızdığı şeylerin çoğu zaten yok:

| Ölçü | Sonuç | Hüküm |
|---|---|---|
| Satır içi `fontSize` | 280'in **280'i** `T.` token'ı | ✅ korunur |
| Boşluk | 590 `S.` kullanımı, yalnız 16 elle `EdgeInsets` | ✅ korunur |
| İkon ailesi | Tek aile (Material `Icons.`), Lucide yok | ✅ korunur |
| Satır içi renk | Ekranlarda `Color(0x…)` yok; yalnız palet ve kategori verisi | ✅ |
| **Köşe** | 21 elle `Radius.circular(n)`, `R` dışında (2, 3, 4, 5, 6, 20, 1.5) | ❌ kilit kırık |
| **Kısa çizgi (— / –)** | 49 dize; ~20'si ekranda görünen cümle | ❌ |
| **Saf siyah** | `sidebar: 0xFF000000` | ❌ |
| **Neon parıltı** | 27 `boxShadow`, 5 dosyada `glow` | ⚠ bir kısmı süs |
| **Yükleme** | 9 `CircularProgressIndicator`; 3'ü tam ekran / liste | ⚠ |
| **Basma geri bildirimi** | Hiçbir düğmede basılınca küçülme yok | ❌ |
| **Rakamlar** | `tabularFigures` hiç yok; saatler ızgarada kayıyor | ❌ |
| **Azaltılmış hareket** | Yalnız 1 dosya `disableAnimations`'a bakıyor | ⚠ |
| **Font** | Inter | ✅ (aşağıda S2) |

---

## 3. Dilimler

Her dilim tek başına iner, testleri koşar, ayrı commit olur. Akışlara,
adlara ve özelliklere dokunulmaz.

| Dilim | Ne | Kabul |
|---|---|---|
| **T1** Köşe kilidi | `R`'ye `hair = 2` eklenir; 21 elle köşe `R.hair / R.xs / R.sm / R.lg`'ye bağlanır. Kural belgeye yazılır: *hap = etkileşimli seçici, `md` = kart / sheet, `sm` = alan ve blok, `hair` = çubuk.* | `grep "Radius.circular([0-9]"` → 0 |
| **T2** Kısa çizgi temizliği | Ekranda görünen cümlelerdeki "—" ikiye bölünür ya da virgül/iki nokta olur. Örn. *"Çevrimdışı — değişiklikler cihazda saklanıyor"* → *"Çevrimdışı. Değişiklikler cihazda saklanıyor."* Log/hata ayıklama dizgileri dokunulmaz. Saat aralıkları için bkz. S1. | Görünür dizelerde `—` sayısı 0; kopya tek tek okunup yazılır |
| **T3** Rakam hizası | `T` stiline `tabular` varyantı: saat etiketleri, süreler, ay günleri, rapor sayıları `FontFeature.tabularFigures()` ile. | Haftalık ızgarada "10:00 / 11:00" sütunu titremez (golden test) |
| **T4** Siyah ve parıltı | `sidebar` saf siyahtan `0xFF040406`'ya. 27 gölge tek tek sınıflanır: **anlamlı** (şimdi çizgisi, seçili blok, sürükleme) kalır; **süs** olan dış parıltı → 1 px iç kenar (`line` rengi) + bağlam gölgesi. | Kontrast testleri geçer; parıltı yalnız durum gösterir |
| **T5** Basma hissi | Ortak `Pressable` sarmalayıcı: basılınca `scale 0.98`, `Motion.fast`. `BigChoice`, `SplitChoice`, FAB, sekme düğmeleri, görev bloğu. | Widget testi; azaltılmış harekette ölçek yok |
| **T6** Yükleme ve boş durumlar | Tam ekran / liste döngüleri (üye haftası, grup ekranı, giriş kapısı) yerine **iskelet**: son düzenin şeklinde soluk bloklar. Düğme içindeki küçük döngüler kalır. Boş listeler ortak `EmptyState`'e bağlanır: ikon + tek cümle + tek eylem. | 3 iskelet + 14 boş durum tek bileşende |
| **T7** Azaltılmış hareket | `Motion`'a `of(context)` eklenir: sistem "animasyonları azalt" diyorsa süre 0. Bütün `AnimatedX` çağrıları bundan geçer. | Testte `disableAnimations: true` iken süreler 0 |
| **T8** Karşılama ekranı | Uygulamanın tek "vitrin" yüzeyi. Taste'in hero kuralları: en çok 4 metin öğesi (marka, başlık ≤ 2 satır, alt metin ≤ 20 kelime, bir ana bir ikincil düğme), aynı niyetli iki düğme yok, tek vurgu rengi. | Telefon ve masaüstü ekran görüntüsü bu belgeye eklenir |

**Sıra önerisi:** T1 → T2 → T3 (mekanik, risksiz) → T5 → T7 (hareket) →
T4 → T6 → T8 (görsel karar isteyenler).

---

## 4. Sorular

- **S1 Saat aralıkları:** `14:00 – 15:00` Türkçe dizgide doğru kullanım
  (aralık çizgisi). Taste aralıkta da kısa tire istiyor (`14:00-15:00`).
  **Önerim:** aralıkları olduğu gibi bırakmak, yalnız cümle içi "—"yı silmek.
- **S2 Font:** Taste Inter'i varsayılan olarak sevmiyor, ama "nötr, yoğun
  arayüz" için istisna tanıyor. Inter'in Türkçe karakterleri ve tablo
  rakamları sağlam. **Önerim:** Inter kalsın, yalnız T3'teki rakam hizası
  eklensin. Alternatif: başlıklarda Geist (yeni font dosyası, APK +~300 KB).
- **S3 İkinci vurgu:** Tema camgöbeği (`accent`) + pembe (`secondary`, 11
  kullanım). Taste "tek vurgu" diyor. **Önerim:** pembe yalnız *şimdi çizgisi*
  ve özel günlerde kalsın, süs olan yerler camgöbeğine dönsün. Neon kimliği
  bozulmaz.

---

## 5. Kapsam dışı

Yeni ekran, yeni gezinme, renk paletinin değişmesi, kategori renkleri,
Material ikonlarının başka aileye taşınması (Taste Phosphor öneriyor; 251
ikon değişimi bu planın getirisine değmez).

---

## 6. Onay ve genişleyen kapsam (11 Ekim, kullanıcı)

> "Gerçekten tasarımda iyileşme ve farklılık istiyorum, AI created havasından
> uzaklaşalım. Geçişler, akışlar, yüklenmeler belli olsun ya da tuşa basınca
> belli olsun. İkonlar daha düzgün olsun. Geçişler hafiften olsun."

- **S1 ✅** Saat aralıkları olduğu gibi; yalnız cümle içi uzun çizgi gider.
- **S2 ✅ Alternatif uygulanır:** **Geist** (gövde) + **Geist Mono** (saat, tarih,
  sayaç). Türkçe harflerin hepsi dosyada doğrulandı; yalnız ₺ yok, sistem
  yedeğinden gelir.
- **S3 ✅** Tek vurgu: camgöbeği. Pembe süs olarak kalkar.

**Önce/sonra ölçümü (ekran görüntüsünden):** AI havasını veren dört şey:
1. Her yerde neon **dış parıltı** (seçili menü, bugün dairesi).
2. **Her şey hap**: menü öğesi, düğme, seçici, hepsi aynı yuvarlak.
3. Material'ın yuvarlatılmış **genel ikonları**.
4. Havuz kenarındaki **dikey döndürülmüş** "KENARDA BEKLEYENLER" yazısı.

**Eklenen dilimler:**

| Dilim | Ne |
|---|---|
| **T9** Biçim dili | Köşe kilidi yeniden: düğme ve alan `8`, kart ve sheet `12`, takvim bloğu `4`; hap yalnız sayaç, avatar ve anahtar. Seçili menü parıltısız: düz yüzey + sol kenarda 2 px camgöbeği çizgi. |
| **T10** İkonlar | Material `Icons.*` → **Phosphor** (tek aile, ince çizgili "regular"; seçili hâlde "fill"). |
| **T11** Geçişler | Sayfa, sheet ve iletişim kutusu için tek, hafif geçiş: 8 px kayma + solma, 220 ms. Masaüstünde fareyle üstüne gelince yüzey tonu. |
| **T12** Havuz kenarı | Döndürülmüş yazı yerine ikon + sayaç. |

## 7. Ne indi (11 Ekim)

| Dilim | Sonuç |
|---|---|
| S2 font | Geist + Geist Mono; ızgara saatleri, blok saatleri ve sürükleme etiketi mono |
| T1 / T9 köşe | `R` 2/4/8/12/16 + hap; 21 elle köşe ve ~30 hap ölçeğe bağlandı. Bugün işareti (hafta, ay) köşeli kare |
| T2 kopya | Görünen 17 cümlede uzun çizgi kalmadı |
| T3 rakam | `labelMedium/Small` tablo rakamlı; saatler mono |
| T4 parıltı | `glow`, `glowOf`, `glowAccent` silindi; kenar çubuğu saf siyah değil |
| T5 basma | `Pressable`: FAB'lar, shadcn düğmeleri, seçim kutuları, takvim blokları, menü satırları |
| T6 yükleme / boş | `SkeletonList`, `SkeletonWeek`; açılışta ince çizgi; `EmptyState` köşeli simge + "Ekle" + yumuşak giriş |
| T7 hareket | `Motion.of` / `Motion.reduced`; sekme geçişi, sayfa geçişi, iskelet, basma bu ayara uyuyor |
| T10 ikon | 121 Material ikonu → Phosphor (`lib/theme/icons.dart`); sistem menü/geri/kapat düğmeleri de |
| T11 geçiş | `SoftPageTransitionsBuilder`: 8 px kayma + solma, her platformda aynı |
| T12 havuz | Döndürülmüş yazı kalktı |
| Ek | Liste satırları kart değil, ince çizgiyle ayrılan düz satır; Hesap'ta kart içinde kart kalmadı; telefon alt menüsü köşeli seçim |

## 8. Denetim (16 Ekim)

11 Ekim'den sonra eklenen Renk, Hedef, Ekip, İşi böl ve Yenilikler kodu
kabul ölçütlerine göre yeniden tarandı.

- Elle köşe: `color_picker` kaydırıcı tutamağı `R.radiusHair`.
- Hap: ara etiketi ve Yenilikler tür etiketi `R.radiusXs`. Hap yalnız sayaç,
  avatar ve anahtarda kalıyor.
- Tek vurgu: Yenilikler'deki pembe "İyi" etiketi `inkDim`.
- T6: ekip listesi döngü yerine `SkeletonList`; grup kaydet düğmesindeki
  tam boy döngü düğme içi küçük döngüye indi.

Material ikonu ve süs parıltısı kalmadı; `free_band` parıltısı ortak boş
saati gösteren bir durum, kalıyor. **Plan kapandı.**
