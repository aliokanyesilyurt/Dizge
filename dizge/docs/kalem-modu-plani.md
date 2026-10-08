# Kalem Modu Planı — Her Ekran Bir Defter Yaprağı

**Durum:** ⏳ soruların hepsi yanıtlandı (8 Ekim); **başlama onayı bekliyor**, kod yazılmadı. Sıradaki iş bu; ekip işi
(`ekip-ozellikleri-plani.md`) bundan sonra gelecek.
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

Samsung'un "klavye yerine el yazısı" özelliğine benzer, ama her yerde ve hep
açık. Üstelik yazılan şey yalnız metne değil, **yere** de çevrilir.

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

**Giriş ayrımı:**
- **Kalem (S Pen) yazar, parmak gezer.** Parmak kaydırır ve dokunur.
  Kalem yazarken gelen avuç içi dokunuşları yok sayılır.
- Kalemsiz bir cihazda bu modda tek parmak yazar, iki parmak kaydırır.
  Bu yedek bir yoldur; asıl hedef S Pen'dir.
- **Teknik yol:** Katman bir `Listener` (noktaları gecikmesiz alır, `InkCanvas`
  ile aynı gerekçe) ve `supportedDevices` ile süzülmüş, hemen kazanan bir
  `RawGestureDetector` (kalem altındaki kaydırmayı ve dokunmayı kazanır)
  birleşiminden oluşur. Parmak olayları katmandan geçip ekrana iner.

**Bu planın riski burası** (bkz. §8 K0). Windows'ta kalemin Flutter'a gerçekten
`stylus` olarak gelip gelmediği, hangi Samsung modellerinde S Pen'in ayrıldığı
ve gesture arena'nın kaydırma listelerinde nasıl davrandığı ancak gerçek
cihazda ölçülür.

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
| Haftalık ızgara, gün görünümü | O gün, o saatte görev | Başlangıç **ilk vuruşun yüksekliği**, süre **yazının kapladığı dikey alan** (15 dk'ya yuvarlanır, en az 30 dk). İki saatlik alana yazmak, iki saatlik iş demek. |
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
| **K0** Kanıt | Haftalık ızgaranın üstünde çıplak bir katman. S Pen yazar, parmak kaydırır. Deneme cihazı **Samsung Galaxy Tab S10 FE + S Pen** (8 Ekim). | Ölçüm notu bu belgeye yazılır. S Pen `stylus` olarak gelmiyorsa §4 yeniden kurulur. |
| **K1** Katman ve mod | `InkLayer` + `MaterialApp.builder`, `UsageMode.ajanda` → **Kalem**, öbekleme (700 ms / uzaklık), mürekkebin solması, modda metin alanlarının klavye açmaması | Öbekleme saf Dart, birim testli |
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
- **S4: ✅** Samsung Galaxy Tab S10 FE + S Pen.
- **S5: ✅** El yazısı görünmez, yalnız metne çevrilir (§6).

## 10. Kapsam dışı (şimdilik)

Uygulamadaki **bütün** `TextField`'ları kendiliğinden yakalamak (önce dört
alan; sonra bakılır). Ok çizerek görev taşıma, daire içine alıp seçme,
kalem baskısına göre kalınlık ve web desteği.
