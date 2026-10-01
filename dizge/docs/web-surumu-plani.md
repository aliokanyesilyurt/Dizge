# Web Sürümü Planı

**Durum:** W2–W4 tamamlandı. W1'in elle denenecek kısmı ve W5 yayını kullanıcıyı bekliyor (30 Eylül)
**Tarih:** 30 Eylül 2026
**Önceki:** `mobil-duzen-plani.md` (tamamlandı)

---

## 1. Amaç

Dizge'ye kurulum yapılmamış **her bilgisayardan** tarayıcıyla girilebilsin.
Aynı hesapla girildiğinde Windows ve Android'deki veriler görünsün.

Kapsam dışı (şimdilik): webde hatırlatma bildirimleri, webde el yazısı
(tablet için ileride ayrı plan yazılabilir, bkz. §7).

---

## 2. Bugünkü durum (koddan doğrulandı)

| Konu | Durum |
|---|---|
| Derleme | `flutter build web --release` hatasız bitiyor (30 Eylül, `env.json` **olmadan** denendi, yani sunucusuz bir derlemeydi) |
| Platform kodu | `Platform.*` çağrılarının hepsi `kIsWeb` ile korunuyor (`main.dart:20`, `bootstrap.dart:160/169/218`, `local_notifications_gateway.dart`) |
| El yazısı | Webde `UnavailableRecognizer` (`bootstrap.dart:160`) |
| Hatırlatma | Webde `NoopReminderGateway` (`bootstrap.dart:169`) |
| Google girişi | Webde dönüş adresi `null`, yani sayfanın kendi adresi (`supabase_auth_service.dart:143`). Yerel dinleyici (`oauth_loopback.dart`) webde hiç başlatılmıyor |
| Yerel depo | Hive CE webde IndexedDB kullanır. Anahtarı `flutter_secure_storage` tutuyor, webde tarayıcı deposunda (WebCrypto ile sarılı) duruyor. Windows DPAPI kadar güçlü değil |
| Yerel veriyi silme | Var: Hesap → Gizlilik → "Cihazdaki verileri sil" (`privacy_section.dart:101`, `local_store.dart:161`) |
| Sunucu anahtarı | `SUPABASE_PUBLISHABLE_KEY` herkese açık olacak şekilde tasarlanmış. Güvenlik RLS'e dayanıyor (göçlerde var) |
| Supabase yönlendirme listesi | `config.toml:154-158` yalnız `127.0.0.1:3000`. Canlı projede web adresi **yok** |

Kısacası kodun büyük kısmı hazır. İş çoğunlukla **denemek, barındırmak
ve ortak bilgisayar güvenliği**.

---

## 3. Dilimler

### W1: Yerelde gerçek deneme (sunucuyla)

- `flutter run -d chrome --web-port 8080 --dart-define-from-file=env.json`
- Supabase panelinde yönlendirme listesine `http://localhost:8080/**` eklenir.
- Kontrol listesi:
  - E-posta + parolayla giriş, kayıt kodu
  - Google girişi (sayfa Google'a gidip geri dönüyor, oturum açık)
  - Eşitleme: webde eklenen iş Windows'ta görünüyor, tersi de
  - Sayfa yenilenince oturum ve yerel veri duruyor
  - Hafta / ay / liste / havuz görünümleri, sürükle-bırak, klavye kısayolları
  - Dar tarayıcı penceresi (telefon düzeni devreye giriyor mu)
  - Bağlantı kesilince çevrimdışı çalışma, geri gelince gönderim
- Çıkan hatalar bu dilimde düzeltilir. Her birine test yazılır (mümkünse).

**Bitti sayılır:** listedeki her madde tarayıcıda elle doğrulandı.

**İlerleme (30 Eylül):**

- ✅ `env.json` ile web derlemesi yerelde (`127.0.0.1:8080`) açılıyor,
  konsolda hata yok. Misafir modunda haftalık ve aylık görünüm doğru çiziliyor.
- ✅ **Düzeltildi:** webde Google dönüş adresi `null` gidiyordu. Supabase bu
  durumda panelindeki "Site URL"e yönlendiriyor, kullanıcı uygulamaya
  dönemiyordu. Artık sayfanın kendi adresi gidiyor (`webOAuthRedirectOf`,
  `test/web_oauth_redirect_test.dart`).
- ⏳ **Kullanıcıda:** e-posta girişi, Google girişi, eşitleme, çevrimdışı.
  Google için önce Supabase paneline `http://127.0.0.1:8080/**` eklenmeli.
- 📝 Görülenler, sonraki dilimlere:
  - Karşılama metni "Planların bu cihazda şifreli durur" diyor. Webde doğru
    değil → W3.
  - Sekme başlığı "Program & Takvim" → W2'de "Dizge".

### W2: Web kabuğu

- `web/index.html`: `lang="tr"`, gerçek açıklama ("A new Flutter project."
  yerine), tema rengi.
- Açılış: Flutter webin ilk yüklemesi birkaç saniye boş ekran gösteriyor.
  `index.html` içine sade bir "Dizge yükleniyor" göstergesi konur, uygulama
  açılınca kalkar.
- `manifest.json`: renkler ve simgeler Dizge'nin kimliğine uyar. Böylece
  tarayıcıdan "Uygulama olarak yükle" (PWA) denince düzgün görünür.

**İlerleme (30 Eylül):** ✅ tamamlandı. Sekme başlığı "Dizge"
(`MaterialApp.title`), `lang="tr"`, Türkçe açıklama, `theme-color`, açılış
göstergesi (`#yukleniyor`, `flutter-first-frame` ile kalkıyor, tarayıcıda
doğrulandı). Manifest koyu zemin renginde, yön `any` (önceden
`portrait-primary` idi, masaüstünde yanlış). Simgeler zaten Dizge'ninkiydi.
"Yeni sürüm var" iletisi eklenmedi: Flutter 3.41 hizmet çalışanı
kullanmıyor, önbellek sorunu yayında görülürse W5'te ele alınır.
Test: `test/web_shell_test.dart`.

### W3: Webde yerel veri yok, hesap zorunlu (K2)

Web tarayıcıya **hiçbir şey yazmaz**. Her açılışta veri sunucudan gelir.

- **Depo:** webde `_openStore()` (`bootstrap.dart:265`) Hive yerine doğrudan
  `InMemoryStore` döndürür. `flutter_secure_storage` webde hiç çağrılmaz.
  Böylece IndexedDB'ye ve tarayıcı deposuna anahtar/kutu yazılmaz.
- `storageDegraded` bayrağı (`bootstrap.dart:56`) webde `false` sayılır. Bu
  bilerek seçilmiş bir durum, "verilerin korunamıyor" uyarısı çıkmamalı.
- **Misafir yok:** `welcome_screen.dart:683` "Misafir olarak devam et"
  webde gösterilmez. Giriş kapısı (`auth_gate.dart`) oturum olmadan
  uygulamayı açmaz.
- **Oturum:** Supabase oturum belirtecini de tarayıcı deposuna yazıyor.
  "Yerel veri yok" kuralına uymak için webde oturum da **bellekte** tutulur
  (Supabase `localStorage` yerine bellek deposu). Sonuç: sayfa yenilenince
  ya da sekme kapanınca tekrar giriş gerekir. Bkz. K4.
- **Google girişi ve PKCE (W1'de fark edildi):** Google girişi aynı sekmede
  sayfadan çıkıp geri geliyor (`webOnlyWindowName: '_self'`). Dönüşte kodu
  oturuma çevirmek için gereken PKCE doğrulayıcısı bellekte tutulursa bu
  gidip gelişte kaybolur ve giriş hiç tamamlanmaz. Doğrulayıcı
  **`sessionStorage`**'da tutulur. Yalnız o sekmeye ait, sekme kapanınca
  silinir, oturuma çevrildikten sonra da hemen silinir. Oturum belirteci
  yine bellekte kalır.
- Karşılama metni webde "Planların hesabında saklanır, bu tarayıcıda iz
  kalmaz" gibi bir şey olur.
- **Gönderilmemiş değişiklik:** bekleyen kuyruk da bellekte. Sekme
  kapatılırken ya da sayfa yenilenirken gönderilmemiş değişiklik varsa
  tarayıcının "Sayfadan ayrılmak istiyor musun?" uyarısı çıkar
  (`beforeunload`).
- **Çevrimdışı:** webde bağlantı koparsa çalışmaya devam eder, gelince
  gönderir. Ama sekme kapanırsa gönderilmemiş olan gider (yukarıdaki uyarı).
- Masaüstü ve Android bugünkü gibi kalır.

**Testler:** webde depo seçiminin `InMemoryStore` olması, misafir
düğmesinin gizli olması (depo seçimi `kIsWeb` yerine enjekte edilebilir bir
bayrakla yapılır ki testte denenebilsin).

**İlerleme (30 Eylül):** ✅ tamamlandı.

- `webModeProvider` (`core/web_mode.dart`): testler web davranışını bununla
  deniyor.
- Depo: `openStore(web:)` webde `InMemoryStore` döndürüyor.
- Oturum: `webAuthOptions()` → `persistSession: false` ve
  `TabPkceStorage` (`data/tab_storage.dart`, `sessionStorage`).
- Tarayıcıya dokunan kısım `core/browser.dart` (koşullu dışa aktarım:
  `browser_web.dart` / `browser_stub.dart`). Yeni bağımlılık: `web`.
- Misafir: `GuestModeNotifier(allowed: false)` webde. Hem düğme hem kapı.
- Karşılama: webde "bu tarayıcıda iz kalmaz" ve "sayfa yenilenince yeniden
  giriş" metinleri, "çevrimdışı da açılır" yok.
- Hesap ekranı: webde "Bu tarayıcıda iz kalmaz" satırı ("Şifreleme
  kullanılamıyor" uyarısı yerine). "Cihazdaki verileri sil" ve Bildirimler
  gizli.
- `installLeaveGuard` (`core/leave_guard.dart`): kuyruk boş değilse
  `beforeunload` uyarısı.
- Tarayıcıda doğrulandı: açılıştan sonra IndexedDB, localStorage ve
  sessionStorage **boş**.
- Test: `test/web_mode_test.dart` (8 test).

### W4: Sürüm betiği

- `tools/surum_cikar.ps1` için yeni hedef: `-Target web` (`both` de istenirse
  `all`). `flutter build web --release --dart-define-from-file=env.json`
  çalışır, `build\web` klasörü `Dizge-<sürüm>-web.zip` olarak paketlenir.
- `env.json` unutulursa betik bugünkü gibi durur.

**İlerleme (30 Eylül):** ✅ tamamlandı. Hedefler: `windows`, `android`,
`both` (varsayılan, eskisi gibi), `web`, `all`. Web çıktısı
`build\surum\Dizge-<sürüm>-web` + `.zip` (≈15 MB). `-Yayinla` (ve
`-Proje`, varsayılan `dizge`) web çıktısını `wrangler pages deploy` ile
yükler, yalnız `web`/`all` ile kabul edilir. `-Target web -SkipTests` ile
denendi.

### W5: Yayın

- **Cloudflare Pages**, doğrudan yükleme (`wrangler pages deploy build\web`).
  Ücretsiz bir Cloudflare hesabı gerekiyor (kullanıcı açar, `wrangler login`
  ile bağlanır). Adres `https://<ad>.pages.dev` olur.
- Canlı adres Supabase'de `site_url` ve yönlendirme listesine eklenir
  (panelden, `config.toml` yalnız yerel geliştirme için).
- Google Cloud Console'da değişiklik gerekmez. Google dönüşü Supabase'in
  kendi adresine yapıyor, Supabase de oradan uygulamaya yönlendiriyor.
- Canlı adreste W1 kontrol listesi bir kez daha yapılır.
- README'ye "Web sürümü nasıl yayınlanır" bölümü eklenir.

**İlerleme (30 Eylül):** ⏳ hazırlık bitti, yayın kullanıcıyı bekliyor.

- ✅ `web/_headers`: çerçeveye gömme kapalı (`X-Frame-Options`,
  `frame-ancestors`), `nosniff`, `Referrer-Policy: no-referrer` (dönüşteki
  `?code=` sızmasın). Tam CSP bilerek yok (CanvasKit gstatic'ten geliyor).
- ✅ README: "Web sürümü" bölümü (ilk kurulum ve yerel deneme).
- Flutter varsayılan olarak `#` adresleri kullanıyor, yani Pages'te
  yönlendirme kuralı (`_redirects`) gerekmiyor.
- ⏳ **Kullanıcıda:** Vercel hesabı + `npx vercel login`, Supabase
  yönlendirme listesine `https://dizge.vercel.app/**`. Sonra
  `surum_cikar.ps1 -Target web -Yayinla` ve canlı adreste W1 listesi.

**Değişiklik (1 Ekim):** Cloudflare Pages'ten Vercel'e geçildi; `pages.dev`
Türkiye'den açılmıyor. `web/_headers` yerine `web/vercel.json` (aynı
başlıklar). Betik `vercel deploy --prod` ile, her seferinde aynı
`build\yayin\<Proje>` klasöründen yüklüyor: Vercel projeyi oradaki
`.vercel` bağıyla tanıyor, sürüm adlı klasörden yüklense her sürüm yeni
proje açardı.

**Yayın (1 Ekim):** ✅ `https://dizge.vercel.app` canlı, herkese açık
(200), beş başlık da yanıtta geliyor. Kalan: Supabase yönlendirme listesi
ve canlı adreste W1 listesi.

---

## 4. Riskler

| Risk | Olasılık | Önlem |
|---|---|---|
| Google dönüşü webde oturum açmıyor | Orta | W1'de ilk denenen şey. Olmazsa e-posta girişi yine çalışıyor |
| Sekme kapanınca gönderilmemiş değişiklik kaybı | Düşük | `beforeunload` uyarısı (W3). Normalde değişiklik saniyeler içinde gönderiliyor |
| Her açılışta tüm veri sunucudan iniyor | Kesin | Tek kişilik veri küçük. Yavaşlık görülürse ayrı ele alınır |
| İlk yükleme yavaş (birkaç MB) | Kesin | W2'deki açılış göstergesi. Sonraki açılışlar önbellekten gelir |
| Yeni sürüm yayınlanınca tarayıcı eskisini gösteriyor | Orta | Flutter'ın hizmet çalışanı önbelleği. Gerekirse sayfada "Yeni sürüm var, yenile" iletisi (W2'ye eklenir) |
| PostHog webde çalışmıyor | Düşük | Anahtar yoksa zaten kapalı. Sorun çıkarsa webde kapatılır |

---

## 5. Açık kararlar

| # | Soru | Seçenekler | Öneri |
|---|---|---|---|
| K1 | Nerede barınsın? | — | ✅ **Vercel** (1 Ekim). İlk seçim Cloudflare Pages'ti; `pages.dev` Türkiye'de erişime kapatıldı |
| K2 | Webde yerel veri | — | ✅ **Hiç yok, hesapla giriş zorunlu, misafir yok** (30 Eylül) |
| K3 | Adres | — | ✅ **Ücretsiz `<ad>.vercel.app`**. Alan adı satın alınmıyor (1 Ekim) |
| K4 | Webde oturum da bellekte mi? | — | ~~A: evet, yenileyince yeniden giriş~~ (30 Eylül) → ✅ **B: tarayıcıda süreli**, "Beni hatırla" ile 72, onsuz 12 saat (1 Ekim, `beni-hatirla-plani.md`) |

---

## 6. Sıra

W1 → W2 → W3 → W4 → W5. W1 bitmeden diğerlerine geçilmez; asıl
sürprizler orada çıkar.

## 7. Sonraya kalan

- **Tablette webden el yazısı.** ML Kit webde yok. Seçenekler: tarayıcının
  kendi el yazısı API'si (yalnız Chrome, deneysel) ya da çizimi sunucuya
  gönderip tanıtmak. Ayrı plan.
- Webde hatırlatma (Web Push + hizmet çalışanı). Ayrı plan.
