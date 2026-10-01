# Dizge

Haftalık planlama ve zaman yönetimi uygulaması. Takvim, rutinler, alışkanlıklar
ve bağlantılı notlar tek yerde.

**Önce çevrimdışı, sonra paylaşımlı.** Her yazma önce cihaza iner ve orada
AES-256 ile şifreli durur; ağ varsa Supabase'e senkronlanır, yoksa outbox'ta
bekler. Hesapsız da tam çalışır — giriş, veriyi cihazlar ve grup arkadaşları
arasında paylaşmak isteyince gerekir.

---

## Çalıştırma

```bash
flutter pub get
flutter run
```

Telemetri ve ortam ayarları derleme sırasında verilir (bkz. [Yapılandırma](#yapılandırma)):

```bash
flutter run --dart-define=APP_ENV=dev
```

Doğrulama:

```bash
flutter analyze   # uyarı bile çıkmamalı
flutter test      # 508 test
```

---

## Mimari

Katmanlı yapı; her katman yalnızca altındakini tanır.

```
lib/
├─ main.dart              Uygulama girişi (MaterialApp, tema, yerelleştirme)
├─ bootstrap.dart         Açılış sırası: telemetri → şifreli depo → hidrasyon → senkron
│
├─ theme.dart             AppPalette (tek renk kaynağı), inkOn, kategori paleti
│
├─ core/                  Altyapı. UI ve modelden bağımsız, saf.
│  ├─ app_config.dart     Derleme zamanı yapılandırma (--dart-define)
│  ├─ auth_service.dart   Oturum sözleşmesi (Noop + Supabase uygulaması var)
│  ├─ group_context.dart  Etkin bağlam: kişisel mi, hangi grup mu
│  ├─ profile_directory.dart  Ad/fotoğraf dizini (grup üyeleri için)
│  ├─ telemetry.dart      Telemetri sözleşmesi + PostHog + rıza kapısı
│  ├─ secure_key_store.dart  AES anahtarı (Keystore / Keychain / DPAPI)
│  ├─ connectivity.dart   Çevrimiçi/çevrimdışı durumu
│  ├─ time_grid.dart      Izgara geometrisi + çakışma yerleşim algoritması
│  ├─ day_rescue.dart     "Günü kurtar" — sığmayan işi kenara alma
│  └─ *_controller.dart   Tema kipi, ızgara yoğunluğu, enerji süzgeci, havuz
│
├─ models/                Veri modelleri. JSON serileştirme burada.
│  ├─ node.dart           Task + Note ortak sözleşmesi, renk hex çevrimi + göçü
│  ├─ task.dart           Görev, tekrar kuralı, çizim, kategori paleti
│  ├─ habit.dart          Alışkanlık, seri (streak), ısı haritası verisi
│  ├─ group.dart          Grup ve üyelik
│  └─ profile.dart        Kullanıcı adı, fotoğraf, baş harf
│
├─ data/                  Durum ve kalıcılık.
│  ├─ app_store.dart      Merkezi reaktif store + Riverpod provider'ları
│  ├─ local_store.dart    Şifreli Hive kutusu / bellek düşüşü + şema göçü
│  ├─ supabase_auth_service.dart  E-posta/parola + Google ile giriş
│  └─ sync/               Offline-first senkron
│     ├─ mutation.dart    Tek bir değişiklik kaydı (idempotency key'li)
│     ├─ outbox.dart      Kalıcı gönderim kuyruğu (daraltmalı)
│     ├─ remote_gateway.dart  Backend arayüzü (Noop + Supabase)
│     ├─ supabase_api.dart    RLS'e dayanan ince istemci sarmalayıcı
│     ├─ supabase_gateway.dart  Artımlı çekim, mezar taşları, realtime sinyali
│     ├─ first_sync.dart  İlk girişte "birleştir mi, sunucuyu al mı" kapısı
│     └─ sync_engine.dart Üstel geri çekilmeli boşaltma
│
├─ screens/               Ekranlar (sunum katmanı)
│  ├─ welcome_screen.dart / auth_gate.dart   Karşılama ve oturum kapısı
│  ├─ week_view_screen.dart + week/          Ana ekran ve parçaları
│  └─ …                   Gün, ay, yıl, notlar, alışkanlıklar, raporlar, hesap
├─ widgets/               Yeniden kullanılan bileşenler
│  ├─ week_time_grid.dart Haftalık ızgaranın kendisi
│  ├─ group_*.dart        Grup kur / davet et / katıl, bağlam değiştirici
│  └─ user_avatar.dart, owner_avatar.dart   Kim yazdı rozeti
└─ services/              Türetilmiş veri (üretkenlik raporu, bağlantı indeksi)
```

### State management — Riverpod

`AppStore` bir `ChangeNotifier`; ekranlar `ref.watch(appStoreProvider)` ile
izler. Görevlerin fiziksel deposu hâlâ `TaskRepository.all` listesidir, store
onun üzerine reaktif katman koyar.

**Kural:** her mutasyon store üzerinden yapılır. Store bir mutasyonda üç şey
yapar: dinleyicileri uyarır, değişikliği diske yazar (debounce'lu), senkron
kuyruğuna kayıt düşer. `TaskRepository`'ye doğrudan yazmak bu üçünü de atlar.

### Offline-first

```
kullanıcı → AppStore → bellek (anında UI)
                     → şifreli depo (400 ms debounce)
                     → Outbox → SyncEngine → RemoteGateway
```

Yerel yazma hiçbir zaman ağı beklemez. Bağlantı yoksa mutasyonlar outbox'ta
birikir ve uygulama kapansa bile kalıcıdır. Çakışmada **son yazan kazanır**;
her mutasyon zaman damgası ve idempotency anahtarı taşır.

---

## Veri güvenliği

| Ne | Nerede |
|---|---|
| Planlar, notlar, alışkanlıklar | Hive kutusu, **AES-256 şifreli** |
| Şifreleme anahtarı | Android Keystore / iOS Keychain / Windows DPAPI |
| Telemetri | Yalnızca sayı ve enum — içerik **asla** |

Anahtar veriyle aynı yerde durmaz: kutu dosyasını kopyalayan biri içeriği
açamaz. Hesap ekranındaki "Cihazdaki verileri sil" anahtarı yok eder
(kriptografik silme) — işlem geri alınamaz.

Güvenli kasa açılamazsa uygulama kilitlenmez: bellek deposuna düşer ve Hesap
ekranında "Şifreleme kullanılamıyor" uyarısı gösterir.

### Telemetri gizliliği

`SafeProps` serbest metni yakalayıp reddeder — 32 karakterden uzun ya da boşluk
içeren string'ler kullanıcı içeriği sayılır ve debug derlemede `assert` ile
patlar. Böylece bir görev başlığını kazara panoya göndermek mümkün değil.

Telemetri **varsayılan olarak kapalıdır** (`ConsentGate`); kullanıcı Hesap
ekranından açana kadar tek olay gitmez. Kapatılırsa geçmiş olaylar
biriktirilmez — sessiz izleme yok.

---

## Yapılandırma

Sırlar kaynak koda gömülmez; `--dart-define` ile verilir. Verilmezse ilgili
özellik sessizce kapanır ve uygulama yine çalışır.

| Anahtar | Varsayılan | Açıklama |
|---|---|---|
| `SUPABASE_URL` | *(boş)* | Boşsa backend hiç kurulmaz, uygulama yerel çalışır |
| `SUPABASE_PUBLISHABLE_KEY` | *(boş)* | Yayımlanabilir anahtar; koruma RLS'te, anahtarda değil |
| `APP_ENV` | release'de `prod`, aksi `dev` | Olaylara ortam etiketi ekler |
| `POSTHOG_API_KEY` | *(boş)* | Boşsa PostHog hiç başlatılmaz |
| `POSTHOG_HOST` | `https://eu.i.posthog.com` | Veri ikametgâhı |

Beşi tek dosyadan verilir. `env.example.json` kopyalanıp `env.json` yapılır
(git'te değil) ve derlemeye şöyle girer:

```bash
flutter run   --dart-define-from-file=env.json
flutter build apk --release --dart-define-from-file=env.json
```

Dosyayı unutmak sessiz bir kusur üretir: derleme başarılı olur, uygulama açılır,
ama hiçbir hesaba bağlanamaz. `tools/surum_cikar.ps1` tam da bu yüzden var.

---

## Sürüm çıkarma

```powershell
powershell -ExecutionPolicy Bypass -File tools\surum_cikar.ps1
```

Testleri koşar, iki hedefi de derler ve `build/surum/` altına koyar:

| Çıktı | Ne |
|---|---|
| `Dizge-<sürüm>-windows.zip` | Uygulama klasörü + `dizge_scheme.ps1` + `OKU-BENI.txt` |
| `Dizge-<sürüm>-<yapı>-<abi>.apk` | Yandan yüklenebilir tek APK (ABI'ye bölünmemiş) |
| `Dizge-<sürüm>-web.zip` | Web sürümü (`-Target web` ya da `all`) |

`-Target windows` / `-Target android` / `-Target web` ile tek hedef, `-Target
all` ile üçü, `-SkipTests` ile testsiz.

### Web sürümü

Web sürümü tarayıcıya **hiçbir şey yazmaz** ve hesap ister (misafir yok).
Veri her açılışta sunucudan gelir, oturum da yalnız sekmenin belleğinde
durur: sayfa yenilenince yeniden giriş gerekir. Hatırlatma ve el yazısı
webde yok. Ayrıntı: `docs/web-surumu-plani.md`.

Yayın Vercel'de, ücretsiz `https://dizge.vercel.app` adresinde
(Cloudflare Pages'in `pages.dev` adresleri Türkiye'den erişime kapalı):

```powershell
powershell -ExecutionPolicy Bypass -File tools\surum_cikar.ps1 -Target web -Yayinla
```

İlk seferde bir kez:

1. Ücretsiz Vercel hesabı aç (GitHub ile girilebilir), sonra `npx vercel login`.
2. Betiği çalıştır. İlk yükleme `dizge` adlı projeyi kendisi açar. Ad
   alınmışsa Vercel adrese ek koyar; gerçek adres yükleme çıktısında yazar.
3. Supabase paneli › Authentication › URL Configuration › **Redirect URLs**:
   `https://dizge.vercel.app/**` (ya da 2. adımdaki gerçek adres) ekle. Yoksa
   Google girişi dönüşte reddedilir. Yerelde denemek için
   `http://127.0.0.1:8080/**` da eklenebilir.

Yanıt başlıkları (çerçeveye gömme kapalı vb.) `web/vercel.json`'da.

Yerelde denemek için:

```powershell
flutter build web --release --dart-define-from-file=env.json
python -m http.server 8080 --bind 127.0.0.1 --directory build\web
```

### APK hangi mimarileri taşıyor

Tek APK kararı duruyor — yandan yükleme için tek dosya göndermek, karşı tarafa
"telefonun hangi işlemciyi kullanıyor" diye sormaktan iyi. Değişen, o tek
dosyanın **neyi taşıdığı**.

Üç mimarili APK 80,6 MiB'dı ve bunun 76'sı yerel kitaplıktı. En büyük dilim
x86_64'tü (28,9 MiB): yalnız emülatörlerin kullandığı, yandan yüklenen hiçbir
telefonda çalışmayan mimari. ML Kit'in tanıma kitaplığı da bedeli üçe
katlıyordu (8,4 + 6,6 + 4,3 MiB).

| `-Abi` | APK | Kimi kapsar |
|---|---|---|
| `arm64` *(varsayılan)* | **31,1 MiB** | 2015 sonrası her telefon |
| `arm64+arm` | 53,1 MiB | 32-bit eski/ucuz cihazlar da |
| `hepsi` | 80,6 MiB | Emülatörler dâhil; eski davranış |

Elde 32-bit bir cihaz varsa varsayılan APK **kurulmaz** ve Android nedenini
söylemez, yalnız "uygulama yüklenmedi" der. Karşılığı tek bayrak:
`-Abi arm64+arm`.

Süzgecin iki yeri var ve ikisi de gerekli. Flutter'ın `--target-platform`
bayrağı yalnız kendi kitaplıklarını (`libflutter.so`, `libapp.so`) kırpıyor;
eklentilerden gelen yerel kitaplıklar üç ABI için de paketlenmeye devam
ediyor — tek başına bayrakla ölçülen 43,9 MiB'ın 12,7'si hiç çalıştırılmayacak
`libdigitalink.so` kopyalarıydı. Asıl süzgeç bu yüzden `android/app/build.gradle.kts`
içinde `abiFilters` ile ve **yalnız `release`** için kuruluyor: hata ayıklama
derlemesi x86_64 emülatörde açılabilmeli. İkisi de aynı bayraktan besleniyor,
gradle tarafı `target-platform` özelliğini okuyor.

Betiğin elle `flutter build` çalıştırmaktan farkı, **`env.json`'u unutmaması**.
Unutulduğunda derleme başarılı olur ama uygulama sunucusuz açılır: hatasız
çalışan, hiçbir hesaba bağlanamayan bir sürüm. Fark edilmesi en zor kusur bu.

### Android imzası

Yayın APK'sı `android/key.properties`ten okunan anahtarla imzalanır. Dosya
yoksa derleme durmaz, hata ayıklama anahtarına düşer ve **sesli uyarır** —
öyle bir APK kurulur ve çalışır ama gerçek anahtarlı bir sürüme sonradan
güncellenemez.

Anahtar deposu bir kez üretilir (parolayı sen seçersin):

```powershell
keytool -genkey -v -keystore $env:USERPROFILE\dizge-release.jks `
  -storetype JKS -keyalg RSA -keysize 2048 -validity 10000 -alias dizge
```

Sonra `android/key.properties.example` kopyalanıp doldurulur. `.jks` dosyası
ve `key.properties` git'te değil ve olmamalı: parola sızarsa başkası senin
adına güncelleme yayımlayabilir, `.jks` kaybolursa uygulamayı bir daha
güncelleyemezsin. Yedeğini repo dışında tut.

### Windows'ta `dizge://`

Google ile giriş, tarayıcıdan uygulamaya `dizge://login-callback` ile dönüyor.
Windows bu adresi ancak registry'de bir kayıt varsa uygulamaya bağlar:

```powershell
powershell -ExecutionPolicy Bypass -File tools\dizge_scheme.ps1
```

Kayıt **çalıştırılabilir dosyanın tam yolunu** taşıyor; exe taşınırsa ya da
adı değişirse betik yeniden koşturulmalı.

---

## Backend — Supabase

Uygulama kodunun hiçbir yeri backend paketini tanımaz; her şey `RemoteGateway`
ve `AuthService` arayüzlerinden geçer. Bugün ikisinin de iki uygulaması var:
anahtar verilmediğinde `Noop*` (uygulama %100 yerel çalışır, outbox şişmez),
verildiğinde `SupabaseGateway` / `SupabaseAuthService`.

Anahtarlar `--dart-define-from-file=env.json` ile geliyor (bkz.
[Yapılandırma](#yapılandırma)); `SUPABASE_URL` ve `SUPABASE_PUBLISHABLE_KEY`
dolduğu anda `AppConfig.backendAvailable` true olur ve `SyncEngine` kendiliğinden
başlar.

Sunucu tarafı `supabase/migrations/` altında, sıra numaralı ve damgalı:

| Göç | Ne getirdi |
|---|---|
| `01_…_initial_schema` | Hibrit tablolar, RLS, `apply_mutations` |
| `02_…_realtime_publication` | Realtime yayını |
| `03_…_groups` | Gruplar, üyelik, davet; özyinelemesiz politikalar |
| `04_…_profiles` | Ad/fotoğraf, ortak-grup şartlı okuma, `updated_at` trigger'ı |

Politikaların gerçekten tuttuğu `supabase/dogrulama-*.sql` betikleriyle
sunucuda sınanıyor — RLS'i istemciden doğrulamak, kilidi kapının kendisine
sorarak denemektir.

Birkaç tasarım kararı, ayrıntısı `docs/` altındaki planlarda:

- **Çekim artımlı**, imleç sunucu saati; silme mezar taşıyla gelir.
- **Realtime bir sinyal**, veri yolu değil: "değişti" der, veriyi çekim getirir.
- **Çakışmada son yazan kazanır**, hakem `updatedAt`.
- **İlk girişte** yerelde veri varsa kapı sorar: birleştir mi, sunucuyu al mı.

Başka bir backend takmak isteyen için arayüz hâlâ yerinde duruyor:

```dart
class BaskaGateway implements RemoteGateway {
  @override
  bool get isConfigured => true;

  @override
  Future<PushResult> push(List<Mutation> mutations) async { /* … */ }

  @override
  Future<Map<String, dynamic>?> pull({DateTime? since}) async { /* … */ }

  @override
  Future<PushResult> pushSnapshot(Map<String, dynamic> snapshot) async { /* … */ }
}

// main.dart
final container = await bootstrap(gateway: BaskaGateway(client));
```

`pull`'un döndürdüğü harita `AppStore.toJson()` ile aynı şemadadır.

---

## Haftalık ızgara

Ana ekran. Google Takvim'in hafta görünümündeki modeli izler — dikeyde saatler,
yatayda günler — ama kromu atılmış, koyu ve sakin.

| Etkileşim | Sonuç |
|---|---|
| Boş alana dokun | O gün/saat için hızlı ekleme (30 dk'ya oturur) |
| Bloğa dokun | Tam editör |
| Bloğu basılı tut + sürükle | Başka gün/saate taşı (15 dk'ya oturur) |
| Bloğun alt kenarından çek | Süreyi değiştir |
| Sağa/sola kaydır | Hafta değiştir |
| Başlıktaki yoğunluk düğmesi | Sıkışık / Normal / Geniş |

Sürüklerken: hedef sütun aydınlanır, canlı saat rozeti görünür, ekran kenarına
yaklaşınca ızgara kendiliğinden kayar, her adımda dokunsal geri bildirim verilir.

**Rutin sürükleme semantiği** (bkz. `AppStore.moveTask`):
- Saat değişikliği rutinin **tüm** tekrarlarına uygulanır.
- Gün değişikliği yalnızca haftalık rutinde anlamlıdır: sürüklenen tekrarın
  haftagünü hedefe taşınır, diğerleri korunur.
- Günlük/aylık rutinde gün taşıması yok sayılır.

Çakışan işler sütunlara paylaştırılır (`core/time_grid.dart`); ayrı zaman
kümeleri birbirinin genişliğini etkilemez — akşamki dörtlü çakışma sabahki tek
işi daraltmaz.

### Izgaranın çevresi

Plan tutmadığında suçluluk üretmeyen çıkışlar, ana ekranın parçası:

| Ne | Nerede | Ne işe yarar |
|---|---|---|
| **Kenarda Bekleyenler** | Sağdaki havuz paneli | Takvimden çekilen iş silinmez, kenarda bekler; sonra geri sürüklenir |
| **Günü kurtar** | Başlık çubuğu | Sığmayan işleri havuza alır — günü "başarısız" ilan etmeden boşaltır |
| **Bugün enerjim** | Başlık çubuğu | Efor eksenine göre süzer; yetmeyecek işler soluklaşır, silinmez |
| **Günlük tikler** | Izgaranın üstündeki şerit | Alışkanlıklar takvimin içinde, ayrı ekrana gitmeden |

---

## Ajanda modu ve el yazısı

Kullanım modu üç değerli (`klasik` · `ajanda` · `karma`, varsayılan `karma`) ve
hesap ekranından seçiliyor. Ajanda modunda görev yazma kapıları önce güne ait
bir **yaprak** açıyor: çizgili kâğıt, kalem, silgi, geri al.

Yapraktan göreve giden yol:

```
yazı → satırlara ayır → tanı → onay şeridi → görev
```

- **Satırlara ayırma bizim işimiz** (`core/ink_lines.dart`, saf Dart). Sayfanın
  tamamı tek yığın olarak motora gitseydi geriye beş görev değil tek bir uzun
  cümle dönerdi.
- **Tanıma asla sessizce görev oluşturmaz.** Okunan metin düzenlenebilir bir
  öneri olarak onay şeridine düşer; kullanıcı düzeltir, kapatır ya da vazgeçer.
  **Mürekkep her hâlükârda sayfada kalır** — ajanda önce bir defterdir.
- Okuma sürerken şerit **beklemez**: satırlar ilk karede açılır, okunan metin
  geldiğinde yalnız **boş kalan** alanlara düşer, kullanıcının yazdığının
  üstüne geçmez.

### İki motor, tek arayüz

Windows'u ve Android'i birden kapsayan tek bir yol yok, o yüzden ayrışma
kabul edildi ama `core/handwriting_recognizer.dart` arayüzünün altına
hapsedildi — uygulamanın geri kalanı hangi motorun konuştuğunu bilmez.

| Platform | Motor | Nerede |
|---|---|---|
| Windows | WinRT `InkAnalyzer` | `core/windows_ink_recognizer.dart` + `windows/runner/ink_recognizer.cpp` |
| Android | ML Kit Digital Ink | `core/mlkit_recognizer.dart` |
| Diğer | `UnavailableRecognizer` | Aynı dosyada |

Motorun hâli üç değerli: `ready` · `preparing` · `unavailable`. Ortadaki hâl
Android için var — Türkçe model ilk kullanımda iniyor (~20 MB), sonrası
tamamen çevrimdışı. Onay şeridi bunu "kapalı" diye göstermiyor, "indiriliyor"
diyor. `unavailable` bir hata değil **birinci sınıf bir durum**: dil paketi
olmayan bir makinede de ajanda çalışır, yalnız başlıkları kullanıcı yazar.

Mürekkep hiçbir zaman sunucuya gitmiyor; iki motor da cihazda çalışıyor.

## Gruplar ve kimlik

Bir grup, takvimi paylaşan insanlar demek. Etkin bağlam kişisel ya da bir grup
(`core/group_context.dart`); kişisel bağlamda yazılan iş kimseye görünmez.

- **Kurma ve katılma**: grup kurulur, davet kodu paylaşılır, kod ile katılınır.
  Davet adrese yazılıysa başka bir hesapta reddedilir.
- **Kim yazdı**: grup bağlamındaki her iş sahibinin rozetini taşır — fotoğrafı,
  yoksa baş harfi. Kişisel bağlamda rozet **hiç** yok; tek kişilik bir takvimde
  her bloğa aynı yüzü basmak gürültüden başka bir şey değil.
- **Rozet rengi kimlikten türer, addan değil.** Biri adını değiştirince baş
  harfi değişir, rengi değişmez: ad değişti, kişi değişmedi.
- **Adlar ortak grup şartıyla okunur.** `profiles` tablosunda e-posta yok;
  yalnız ad ve fotoğraf adresi var ve onları da ancak seninle bir grubu
  paylaşan biri okuyabilir.

---

## Testler

508 test, 48 dosya. Konuya göre:

| Alan | Dosyalar |
|---|---|
| **Model ve veri** | `time_grid_test`, `data_layer_test`, `store_actions_test`, `persistence_test`, `energy_test`, `pool_test`, `day_rescue_test` |
| **Senkron** | `supabase_gateway_test`, `incremental_sync_test`, `first_sync_test`, `backend_schema_test` |
| **Oturum ve kimlik** | `auth_test`, `auth_gate_test`, `google_sign_in_test`, `display_name_test`, `profile_directory_test` |
| **Gruplar** | `group_context_test`, `group_switcher_test`, `owner_avatar_test`, `owner_details_test`, `user_avatar_test` |
| **Ana ekran** | `week_grid_test`, `week_header_bar_test`, `week_undo_test`, `daily_habit_strip_test`, `pool_panel_test`, `energy_filter_test`, `day_header_test` |
| **Tema ve erişilebilirlik** | `theme_test`, `grid_tokens_test`, `category_colors_test`, `accessibility_test` |
| **Akış ve kabuk** | `task_flow_test`, `quick_add_test`, `features_test`, `features_widget_test`, `app_shell_test`, `shell_navigation_test`, `telemetry_test` |
| **Düzen ve ölçekler** | `layout_test`, `usage_mode_test` |
| **Ajanda ve el yazısı** | `ink_lines_test`, `agenda_page_test`, `agenda_screen_test`, `agenda_review_test`, `windows_ink_test`, `mlkit_ink_test` |

`helpers.dart` ortak `ProviderScope` kabuğunu kurar. Testler provider'ları
override etmediği için otomatik olarak güvenli koşar: telemetri no-op, depolama
bellekte, senkron motoru kapalı, backend `Noop`.

Renk ve kontrast testleri paleti **tek tek değil tarayarak** ölçüyor
(`for (final color in kTaskColors)`): kurala uymayan bir renk ileride
eklenirse test onu yakalar, gözden kaçmaz.

---

## Bilinen sınırlar

- **Bildirim/hatırlatma** henüz yok.
- **Kendi fotoğrafını yükleme** yok; avatar Google hesabından gelir, yoksa baş
  harf rozetine düşer. Fotoğraf ağdan geldiği için çevrimdışıyken de baş harf
  görünür.
- **Grup içi rol yok**: bir gruptaki herkes aynı yetkide. Grup üyelerini
  listeleyen bir ekran da yok.
- **Serbest renk seçici yok**; kategori rengi sekiz neon tondan seçilir. Eski
  pastel kayıtlar okunurken karşılıklarına taşınır (bkz.
  `docs/neon-kategori-renkleri-plani.md`).
- **Telefon düzeni bir varsayım, karar değil**: 390 px'te yedi sütun korunuyor,
  yalnız sayaç rozeti düşüyor. Telefon ciddiye alınacaksa ana ekran planına
  dönmek gerekir.
- Izgarada **sıkıştırarak yakınlaştırma (pinch)** yok; yoğunluk başlıktaki
  düğmeyle üç kademeli değişiyor. Sıkıştırma jesti dikey kaydırmayla aynı
  arenada yarışıyor ve güvenilir çalışmıyordu.
- **Yayın APK'sı yalnız `arm64-v8a` taşıyor** (31,1 MiB). 32-bit bir cihazda
  kurulmaz; o cihaz için `-Abi arm64+arm` ile ayrı bir APK çıkmak gerekir
  (bkz. Sürüm çıkarma › APK hangi mimarileri taşıyor).
- **El yazısı tanımanın doğruluğu gerçek donanımda ölçülmedi.** Sözleşme
  tarafı test altında (kanaldan ne gidiyor, ne dönüyor, hata hâlinde ne oluyor)
  ama Windows'un Türkçe dil paketi ve ML Kit'in Türkçe modeli ancak elde
  kalemle sınanır. Tanıma tutmasa da ajanda çalışır.
- Senkron çakışması **son yazan kazanır**; alan bazlı birleştirme yok.
