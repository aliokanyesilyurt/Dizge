# Kalem Modu Planı — Her Ekran Bir Defter Yaprağı

**Durum:** ✅ **K1–K5 ve §10 dışındaki her şey indi (12 Aralık)**; cihazda
deneme bekliyor. Ayrıntı §11'de.
**11 Aralık değişikliği (kullanıcı):** hedef yalnız Samsung ve S Pen değil,
**her Android cihaz**: kalemli, kalemsiz, tablet ve telefon. §4, §6 ve §8 buna
göre yeniden yazıldı (bkz. §4a). Ücretli AI yok: tanıma cihazda yapılıyor
(Android'de ML Kit, Windows'ta Windows Ink).
**Tarih:** 8 Ekim 2026
**Önceki:** `ajanda-modu-plani.md` (tanıma motorları, satır ayırma, onay şeridi)

---

## 1. İstenen

Ajanda ayrı bir sayfa olmaktan çıkıyor; **uygulamanın tamamı** yazılabilir
oluyor. Haftalık takvim, aylık görünüm, havuz ve görev düzenleyici olduğu gibi
açık durur. Kullanıcı bunların **üstüne** kalemle yazar. Yazı tanınır ve
yazıldığı yerin anlamına göre **o yere** yerleşir:

- Salı 14:00 hücresine "Diş hekimi" yazılırsa Salı 14:00'te bir görev olur.
- Aylık görünümde 12 Ekim'e "Annemi ara" yazılırsa o güne saatsiz bir iş olur.
- Görev düzenleyicinin not alanına yazılırsa yazı nota eklenir.

Samsung'un "klavye yerine el yazısı" özelliğine benzer, ama her yerde, hep
açık ve markadan bağımsız. Üstelik yazılan şey yalnız metne değil, **yere** de çevrilir.

---

## 2. Bugün ne var, ne eksik

| Var (ajanda modundan) | Nerede |
|---|---|
| İki tanıma motoru + "yok" hâli | `core/handwriting_recognizer.dart`, `mlkit_recognizer.dart`, `windows_ink_recognizer.dart` |
| Vuruşları satırlara ayırma (saf Dart) | `core/ink_lines.dart` |
| Ham işaretçiyle çizim, gecikmesiz | `widgets/ink_canvas.dart` (`Listener`) |
| Kullanım modu tercihi | `core/usage_mode_controller.dart` (`klasik / ajanda / karma`) |
| Uygulamanın tepesine katman koyma yeri | `main.dart` → `MaterialApp.builder` (toast katmanı zaten orada) |
| Görevde el yazısı eki | `models/task.dart` → `Sketch` |

| Eksik | Neden zor |
|---|---|
| Ekranların **üstünde** duran ama altını öldürmeyen bir yazı katmanı | Kalem yazmalı, parmak ise kaydırma ve dokunma işini görmeye devam etmeli |
| "Bu yazı nereye yazıldı?" sorusunun cevabı | Her ekranın kendi anlamı var: saat hücresi, gün, metin alanı |
| Yazının bittiğini anlamak | Kimse "bitti" düğmesine basmaz |

Kalemle yazmayı (`stylus`) ayıran hiçbir kod yok. Bu plan bunu ilk kez
kuruyor.

---

## 3. Karar Ka — Katman bir, ekran bilgisi hedeflerde

Tek bir `InkLayer`, `MaterialApp.builder` içinde **her şeyin üstünde** durur.
Toast katmanının hemen altındadır, böylece açılan sayfaları ve sheet'leri de
kapsar. Ekranlar çizim kodu taşımaz. Yalnız "burada yazılırsa ne olacağını"
bildiren **hedefler** koyarlar:

```dart
/// Ekranların koyduğu, "buraya yazılırsa şu olur" bildirimi.
class InkTarget extends StatefulWidget {
  final InkTargetHandler handler;   // (InkDrop) => InkProposal?
  final Widget child;
}

/// Katmanın hedefe verdiği: tanınan metin + yazının kapladığı alan
/// (hedefin kendi koordinatlarında) + vuruşlar (ek olarak saklanabilsin).
class InkDrop { final String text; final Rect localBounds; final List<InkStroke> strokes; }

/// Hedefin yanıtı: ne olacağını anlatan bir önizleme ve onaylanınca
/// çalışacak işlem. Yanıt null ise hedef bu yazıyı istemiyor demektir.
class InkProposal { final String preview; final VoidCallback commit; final Rect anchor; }
```

**Hedef seçimi saf geometridir ve test edilir.** Hedefler kayıt defterine
yazılır. Yazı öbeği bittiğinde ilk vuruşun başladığı noktayı içeren hedefler
arasından **en küçük alanlı** olan seçilir. Böylece gün hücresinin içindeki
görev bloğu, gün hücresinden önce gelir. Flutter'ın kendi `hitTest`'i
kullanılmaz: katman en üstte olduğu için oradan sonuç alınamaz.

**Hiçbir hedefe düşmeyen yazı kaybolmaz.** Bugünün ajanda yaprağına mürekkep
olarak eklenir ve bunu bildiren bir toast çıkar.

---

## 4. Karar Kb — Kalem modu bütün uygulamanın modudur (8 Ekim, kullanıcı)

Kalem modu bir düğme ya da tek bir ekranın özelliği değildir. Açıkken
**uygulamanın tamamı** başka türlü davranır:

- Yazı katmanı **her ekranda** açıktır. Ayrı bir aç/kapa düğmesi yoktur.
- Metin alanına dokunmak **klavyeyi açmaz**. Alan yazılabilir hâle gelir,
  Samsung'un "klavye yerine el yazısı" davranışında olduğu gibi. Klavye
  alanın köşesindeki küçük bir ⌨ simgesiyle açılır.
- "+" ve hızlı ekleme düğmeleri boş bir yazma alanı açar, klavyeyi
  açmaz.
- Mod, kenar çubuğunda ve Hesap → Görünüm'de seçilir. Var olan
  `UsageMode.ajanda`'nın yerine geçer ve yeni adı **Kalem** olur. Ajanda
  sekmesi bu modun yedek yaprağı olarak kalır.

**Giriş ayrımı:** §4a'ya taşındı (11 Aralık). Kısaca: aktif kalem
hangi markadan olursa olsun yazar, parmak gezer. Kalem yoksa parmak yazar.
- **Teknik yol:** Katman bir `Listener` (noktaları gecikmesiz alır, `InkCanvas`
  ile aynı gerekçe) ve `supportedDevices` ile süzülmüş, hemen kazanan bir
  `RawGestureDetector` (kalem altındaki kaydırmayı ve dokunmayı kazanır)
  birleşiminden oluşur. Parmak olayları katmandan geçip ekrana iner.

**Bu planın riski burası** (bkz. §8 K0). Windows'ta kalemin Flutter'a gerçekten
`stylus` olarak gelip gelmediği, parmakla yazmanın dokunma ve kaydırmayla
nasıl yan yana durduğu ve gesture arena'nın kaydırma listelerinde nasıl
davrandığı ancak gerçek cihazda ölçülür.

---

## 4a. Karar Kd — Her Android'de çalışır (11 Aralık, kullanıcı)

Hiçbir şey Samsung'a ya da S Pen'e bağlı değildir. Marka sorulmaz, **giriş
türüne** bakılır. Android, aktif kalemleri (S Pen, USI kalemler, Lenovo,
Xiaomi, Huawei, Pixel Tablet kalemleri) `TOOL_TYPE_STYLUS` diye bildirir ve
Flutter bunları `PointerDeviceKind.stylus` olarak verir. Pasif (lastik uçlu)
kalemler ise ekrana parmak gibi görünür.

| Cihaz | Yazan | Gezinen |
|---|---|---|
| Aktif kalemli (marka fark etmez) | Kalem | Parmak: tek parmakla kaydırır, dokunur |
| Kalemsiz ya da pasif kalemli, tablet veya telefon | Tek parmak | İki parmakla kaydırma; kısa dokunuş aşağıya geçer (düğme, blok) |

- **Kalem kendiliğinden fark edilir.** Kalem modunda ekrana ilk `stylus`
  olayı gelince cihaz "kalemli" sayılır ve bu cihazda hatırlanır. Bu bir
  tercih değil cihazın özelliği olduğundan hesaba yazılmaz (OS bildirim izni
  gibi). O ana kadar parmak düzeni geçerlidir.
- **Parmakla yazarken dokunuş ile çizgi ayrımı:** parmak kıpırdamadan
  kalkarsa (dokunma eşiği içinde ve 250 ms'den kısa) bu bir dokunuştur ve
  altındaki ekrana iletilir. Kıpırdarsa çizgidir ve yazıya gider. İkinci
  parmak değerse yazı iptal olur, olay kaydırmaya döner.
- **Telefon:** saat hücreleri küçük olduğu için yazının **nereye** düştüğüne
  ilk vuruşun başladığı nokta karar verir. Yazı hücre dışına taşabilir.
  Parmakla yazınca süre yazının boyundan değil, **varsayılan 1 saatten**
  gelir; önizlemede değiştirilir.
- **Tanıma modeli:** Türkçe ML Kit modeli ilk açılışta bir kez iner
  (yaklaşık 20 MB, internet gerekir), sonra çevrimdışı çalışır. Google
  hizmetleri olmayan cihazlarda (ör. yeni Huawei'ler) inmezse Kalem modu
  "bu cihazda tanıma yok" der ve seçilemez. Uygulama başka türlü bozulmaz.
- **Web:** tanıma olmadığı için Kalem modu webde yine yok.

---

## 5. Karar Kc — Yazının bitişi ve onay: her yazı ✓ ile (8 Ekim, kullanıcı)

Yazı öbeği şöyle kapanır: kalem **700 ms** kalkık kalırsa ya da yeni vuruş
öncekinden uzağa (başka bir hedefe) düşerse.

Öbek kapanınca mürekkep küçülerek hedefine doğru kayar ve orada **hayalet
bir önizlemeye** dönüşür: saydam bir blok, okunan metin, ✓ ve ✕. Ajanda
modunun Karar Ab'si aynen geçerlidir: *tanıma asla sessizce görev
oluşturmaz.*

- ✓ kaydeder, ✕ ya da önizlemenin üstünü karalamak iptal eder.
- Onaylanmamış önizlemeler birikebilir. Başka yere yazmaya devam etmek
  onları ne onaylar ne siler; her biri kendi ✓'sini bekler.
- Okunan metne dokunmak, onu klavyeyle düzeltme kutusunu açar.
- ✓ dokunma alanı en az 44 px olur, kalemle de parmakla da basılabilir.

---

## 6. Hedef kataloğu

| Ekran / alan | Yazılınca | Ayrıntı |
|---|---|---|
| Haftalık ızgara, gün görünümü | O gün, o saatte görev | Başlangıç **ilk vuruşun yüksekliği**, süre **yazının kapladığı dikey alan** (15 dk'ya yuvarlanır, en az 30 dk). İki saatlik alana yazmak, iki saatlik iş demek. Parmakla yazınca süre 1 saat (§4a). |
| Saatsiz şerit, gün başlığı | O güne saatsiz iş | |
| Aylık hücre, yıllık gün | O güne saatsiz iş | Yıllık görünümde özel gün sorusu sorulmaz, düz iş olur |
| Var olan görev bloğunun üstü | **Aynı saate yeni görev** (8 Ekim, kullanıcı) | Eski görev olduğu gibi kalır; blok ayrı bir hedef değildir, altındaki saat hücresi yazıyı alır |
| Havuz paneli / ekranı | Havuza iş | |
| Yapılacaklar listesi | Listeye iş | |
| Notlar ekranı | Açık nota satır, yoksa yeni not | |
| Metin alanları | Yazı imlecin yerine eklenir | Önce önemli alanlar: görev başlığı, not, hızlı ekle, arama. Ortak bir `InkField` sarmalayıcısıyla. Tüm `TextField`'ları kendiliğinden yakalamak sonraya (§10). |
| Hiçbiri | Bugünün ajanda yaprağına mürekkep | §3 |

**El yazısı saklanmaz, görünmez** (8 Ekim, kullanıcı). Yazı yalnız metne
çevrilmek için vardır. Görev normal bir görev olarak, başlığıyla o saat
kutusuna kaydolur. Yapılacaklar listesinde yeni madde satırına yazılırsa
yeni madde açılır.

---

## 7. Jestler (yazı değil, işaret)

Tanımadan **önce** saf geometriyle ayıklanırlar ve motora hiç gitmezler:

| Jest | Nasıl anlaşılır | Ne yapar |
|---|---|---|
| **Üstünü çizmek** | Tek, yataya yakın, bloğun genişliğinin ≥ %60'ını kesen çizgi | Görevi tamamlar (geri al ile) |
| **Karalamak** | Kısa alanda ≥ 4 yön değişimi | Görev bloğunu **havuza** gönderir, önizlemeyi iptal eder. Silmez (gizle, silme kuralı). |

---

## 8. Dilimler

| Dilim | Ne | Kabul |
|---|---|---|
| **K0** Kanıt | Haftalık ızgaranın üstünde çıplak bir katman, iki düzeniyle (§4a): kalem yazar/parmak gezer **ve** parmak yazar/iki parmak kaydırır. Ekranda gelen giriş türü (`stylus`/`touch`) ve modelin inip inmediği görünür. Deneme: kullanıcının tableti **ve** sıradan bir Android telefon. | Ölçüm notu bu belgeye yazılır. Kalem bir cihazda `stylus` gelmiyorsa o cihaz parmak düzeninde kalır; plan bozulmaz. |
| **K1** Katman ve mod | `InkLayer` + `MaterialApp.builder`, `UsageMode.ajanda` → **Kalem**, kalemin kendiliğinden fark edilmesi, dokunuş/çizgi ayrımı, öbekleme (700 ms / uzaklık), mürekkebin solması, modda metin alanlarının klavye açmaması | Öbekleme ve dokunuş/çizgi ayrımı saf Dart, birim testli |
| **K2** Hedef sözleşmesi | `InkTarget`, kayıt defteri, en küçük hedef seçimi, hayalet önizleme, ✓/✕ onayı, ajanda yaprağına düşen yedek | Seçim geometrisi + onay akışı testli |
| **K3** Takvim hedefleri | Haftalık, gün, aylık, yıllık, saatsiz şerit, havuz, yapılacaklar | Saat/süre eşlemesi testli (15 dk yuvarlama, gece yarısı sınırı) |
| **K4** Metin alanları | `InkField` sarmalayıcısı ve dört önemli alan | Widget testi |
| **K5** Jestler | Üstünü çiz / karala sınıflandırıcısı | Sentetik vuruşlarla testli |

K6 (bloklarda el yazısı görünümü) **çıkarıldı** (8 Ekim, kullanıcı).

Web'de tanıma olmadığı için Kalem modu orada seçilemez
(`RecognizerState.unavailable`).

---

## 9. Kararlar (hepsi yanıtlandı)

- **S1: ✅** Her yazı ✓ ile kaydedilir (§5).
- **S2: ✅** Görevin üstüne yazmak aynı saate yeni görev açar (§6).
- **S3: ✅** Kalem modu uygulamanın bütününü etkileyen bir moddur (§4).
- **S4: ✅** ~~Samsung Galaxy Tab S10 FE + S Pen~~ → **her Android cihaz**
  (11 Aralık, §4a). Tab S10 FE deneme cihazlarından biri olarak kalır.
- **S5: ✅** El yazısı görünmez, yalnız metne çevrilir (§6).

## 10. Kapsam dışı (şimdilik)

Uygulamadaki **bütün** `TextField`'ları kendiliğinden yakalamak (önce dört
alan; sonra bakılır). Ok çizerek görev taşıma, daire içine alıp seçme,
kalem baskısına göre kalınlık ve web desteği.

---

## 11. İlk hâl (12 Aralık) — ne indi, ne kaldı

Kullanıcı "planı komple tamamla, çalışan ilk hâli test edeyim" dedi. K0
cihaz ölçümü beklenmeden K1–K5 yazıldı; K0 deneme katmanı kaldırıldı.

| Dilim | İnen | Nerede |
|---|---|---|
| K1 | `InkLayer` `MaterialApp.builder` içinde, toast'ların altında. Mod `UsageMode.ajanda`, adı **Kalem** (saklanan değer aynı). Kalem ilk görülünce cihazda hatırlanır (`device.inkStylusSeen`, hesaba yazılmaz). Öbek 700 ms ya da uzağa/başka hedefe düşen vuruşla kapanır, mürekkep söner. Webde ve tanıması olmayan cihazda mod seçilemez. | `widgets/ink_layer.dart`, `core/ink_logic.dart` |
| K2 | `InkTarget` + isabet listesinden **en derin** hedef (Flutter isabet testi katmanın altındaki ağaçta elle soruluyor; açık sheet altını örter). Hayalet önizleme: okunan metin, nereye gideceği, ✓ / ✕, metne dokununca klavyeyle düzeltme. Hedefe düşmeyen yazı bugünün ajanda yaprağına. | `ink_layer.dart` |
| K3 | Haftalık ızgara (saat + süre), gün başlığı ve saatsiz şerit (saatsiz iş), aylık hücre, gün görünümü (o güne saatsiz iş), havuz paneli ve havuz ekranı, yapılacaklar. | `widgets/ink_targets.dart` |
| K4 | `InkField`: hızlı ekleme başlığı, düzenleyicide başlık ve not. Kalem modunda alana dokunmak klavyeyi açmaz, ⌨ açar; yazı imlecin yerine eklenir (onaysız: sonucu gözün önünde). | `widgets/ink_field.dart` |
| K5 | Bloğun üstünü çizmek tamamlar, karalamak "Kenara al" yolundan havuza gönderir (rutinde günü atlar). | `ink_logic.dart`, `week_time_grid.dart` |

**K0'dan sapma (12 Aralık):** öbek açık değilken kalem de 4 px kıpırdamayı
bekler; kıpırdamadan kalkan kalem dokunuştur ve düğmeye geçer. Kalemle
düğmeye basmak böylece çalışıyor. Yazı sürerken kalem değdiği anda yazar
(i'nin noktası kaybolmasın).

**Kendi tuvali olan yerler** (`InkFree`): ajanda yaprağı ve görev eskizi;
katman orada yazı almaz.

**Tamamlanan kalanlar (12 Aralık, ikinci tur):** yıllık görünüm (güne düz
iş), notlar (listeye yazınca yeni not, açık notun boş yerine yazınca sona
satır; başlık, gövde ve bağlantı arama kutusu `InkField`), gün görünümünün
saat diski (dilimin saatine 1 saatlik iş), mürekkebin önizlemenin köşesine
küçülerek kayması, önizlemenin üstünü karalayınca iptal, kenar çubuğunda ve
dar ekranın başlık çubuğunda Kalem düğmesi (kapatınca karma). Yazıyı
istemeyen hedef (ör. saat diskinin dışı) sırayı bir üst hedefe bırakır.

Kapsam dışı olanlar §10'da kalıyor (bütün metin alanlarını kendiliğinden
yakalamak, ok/daire jestleri, baskıya göre kalınlık, web).

## 12. İlk cihaz geri bildirimi (14 Aralık)

Kullanıcı: ajanda yaprağında yazı metne dönmüyor, satırlar yanlış; bilgisayarda
Kalem düğmesine basınca hiçbir yere yazılamıyor.

- **Satırlar:** `splitIntoLines` çizgili yaprakta `kAgendaRuleSpacing` (34)
  aralıklarına göre ayırıyor: gövde vuruşu noktalarının çoğunun düştüğü
  aralığa, çizginin üstüne yazılan satır birleşir, nokta/çengel yazılış
  sırasındaki komşu harfin satırına katılır. Yazı çizgiye sığmayacak kadar
  iriyse eski geometrik yol.
- **Tanıma:** ML Kit modeli bir kez inemezse `warmUp` artık sonucu
  saklamıyor; "Göreve çevir" yeniden dener.
- **Windows:** katman fareyi hiç almıyordu. Kalem görülmemiş makinede fare
  parmak gibi davranır (yalnız sol tuş, 4 px eşik).
- **Windows'ta boş tanıma (15 Aralık, kullanıcı en son sürümde, Windows):**
  iki ayrı hata. (1) Dart noktaları düz `List<double>` gönderiyordu; kanal
  bunu genel liste yapar, C++ `std::vector<double>` bulamayıp `bad_args`
  diyordu → `Float64List`, C++ iki biçimi de çözer. (2) `SetStrokeDataKind`
  kök düğümün kimliğiyle çağrılıyordu, InkAnalyzer `E_UNEXPECTED` atıyor ve
  `catch (...)` boş metne çeviriyordu → vuruş başına. Gerçek motorla geçici
  bir sondayla doğrulandı (Türkçe tanıyıcı kurulu, metin dönüyor).
- **⌨ düğmesi:** görev düzenleyicinin başlık/not alanına odak düğümü
  verilmemişti, düğme odağı taşıyamıyordu. `InkField` artık kendi düğümünü
  kurup alana veriyor. Masaüstünde ⌨ yok, alan hep klavyeyle yazılır.
