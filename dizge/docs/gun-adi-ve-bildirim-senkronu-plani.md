# Gün Adı ve Bildirim Senkronu Planı

**Durum:** ✅ A1–A3 + B1, B3, B4 indi (13 Aralık) — göç 12 panoda **çalıştırılmadı**,
cihazda denenmedi. B2 (FCM) ve A4 (ajanda) yapılmadı.
**Tarih:** 13 Aralık 2026
**Önceki:** `ozel-gun-gorunurlugu-plani.md` (9 Ekim: "yalnız sütun tonu"),
`kenar-ve-bildirim-plani.md` (N1–N4)

---

## 1. İstenen (kullanıcı, 13 Aralık)

1. "Haftalıkta falan da gün boş görünmesin; ne bayramıysa, kimin doğum
   günüyse yazsın." Ekran görüntüsü: aylık görünüm, 19 Mart (Ramazan Bayramı
   arifesi) seçili, alt panelde **"Bu gün boş. Eklemek için +"**.
2. "Bildirimlerde senkron sorunu var: uygulamayı mobilde açmayınca
   bilgisayarda yaptığım değişiklik mobili etkilemiyor, eski programa göre
   bildirim gönderiyor."

9 Ekim'de "yalnız sütun tonu, ada gerek yok" kararı verilmişti (§4 eski
plan). Bu istek o kararı **adlar için** geri alıyor; ton kalıyor.

---

## A. Özel günün adı ekranda

### A0. Bugün ne var (koddan doğrulandı)

| Yer | Bugün | Sorun |
|---|---|---|
| Aylık alt panel (`monthly_view_screen.dart` `_DayList`) | Yalnız işler; iş yoksa "Bu gün boş. Eklemek için +" | Bayram/doğum günü hiç yazmıyor, gün "boş" diyor |
| Haftalık başlık (`week/day_headers.dart`) | Sayının yanında tek `I.xs` simge, ad yalnız ipucunda | Telefonda ipucu yok, ad görünmüyor; ikinci işaret hiç görünmüyor |
| Haftalık "Saatsiz" şeridi (`week/untimed_row.dart`) | Yalnız saatsiz işler; iş yoksa şerit hiç çizilmiyor | — |
| Günlük (`day_view_screen.dart`) | Üstte `SpecialDayStrip` (adlar var) ama altta yine **"Bu gün boş."** | Ad ile "boş" yazısı çelişiyor |
| Yıllık, ton | Var | Dokunulmuyor |

Hazır parçalar: `dayMarksOn()` (bayram + özel gün listesi, renk, simge),
`SpecialDayStrip` / `DayMarkPill` (simge + ad hapı; özel günse dokununca
düzenleyici açılır). Yeni model ya da göç yok.

### A1. Aylık alt panel

```
19 Mart, Perşembe                         Günü aç
[☾ Ramazan Bayramı arifesi]                       ← SpecialDayStrip (yeni)
─ işler ─
```
- Başlık satırının altına `SpecialDayStrip(day: day)` (yatay boşluk `S.lg`).
- Boş mesajı: işaret **varsa** "Bu gün boş" yazılmaz; hapların altında
  yalnız soluk "Eklemek için +" kalır. İşaret de iş de yoksa bugünkü metin.
- Doğum günü hapına dokununca düzenleyici (bugünkü `DayMarkPill` davranışı).

### A2. Haftalık: "Saatsiz" şeridinde tüm gün satırı

Google Takvim'deki "tüm gün" etkinliği gibi: günün işaretleri, o günün
sütununda saatsiz işlerin **üstünde**, birer çip olarak.

```
         PZT      SAL      ÇAR      PER          CUM
Saatsiz                    [🎂 Ece] [☾ Ramazan…] [☾ Ramazan…]
                  [iş]
```
- `UntimedRow`'a `marksByDay` parametresi (`week_view_screen.dart`'ta zaten
  hesaplanıyor, başlığa gidiyor — aynı liste). Şerit, **iş ya da işaret**
  varsa çizilir; satır sayısı ikisinin toplamından.
- Çip: işaret rengi %14 dolgu + %50 kenar (`DayMarkPill` dili), simge + ad,
  sığmazsa `…`. İş çipleriyle aynı yükseklik (24).
- 7 gün telefonda sütun ~45 dp: ad 3–4 harfe iner ama **simge + ilk harfler**
  görünür; dokununca küçük bir sayfa tam adları listeler (özel günse
  düzenleyiciyi açar). Ad hiçbir yerde yalnız ipucuna kalmaz.
- Çip sürüklenmez, işaretlenmez (iş değil); kalem modunda üstüne yazılan şey
  bugünkü gibi o güne saatsiz iş olur.
- Başlıktaki küçük simge kalkar (ad artık şeritte); başlığın tonu kalır.

### A3. Günlük

- `tasks.isEmpty` ve işaret varsa `EmptyState` başlığı "Bu gün boş." değil,
  **"İş yok."** (ad zaten üstteki şeritte). İşaret yoksa değişiklik yok.

### A4. Ajanda (isteğe bağlı — karar K-A)

- Yaprağın tarih başlığının yanına aynı `SpecialDayStrip`. Ajanda elle yazılan
  bir sayfa; başlığa ad koymak yazı alanını küçültmez, ama istenmezse atlanır.

### A — Test

- Aylık: 19 Mart 2026 seçiliyken panelde "Ramazan Bayramı arifesi" yazısı var,
  "Bu gün boş" yok.
- Haftalık (3 gün ve 7 gün, telefon genişliği): bayram ve doğum günü çipi
  şeritte; iş olmayan haftada da şerit çiziliyor; taşma yok (düzen testi).
- Aynı gün iki işaret: ikisi de şeritte ayrı çip.
- Günlük: işaretli boş gün "İş yok."
- Kapatılmış bayram (`HolidayPrefs`) hiçbir yerde çıkmıyor.

---

## B. Bildirimlerin telefona yetişmesi

### B0. Sorunun kaynağı (koddan doğrulandı)

Hatırlatmalar **telefonun kendisinde** kuruluyor: `ReminderScheduler`
(`core/reminders.dart`) depo değişince planı hesaplıyor, `LocalNotificationsGateway`
`zonedSchedule` ile Android'in alarmına yazıyor. Alarm çalınca bildirimi
Android gösteriyor — o an Dart kodu çalışmıyor, kimse "bu iş hâlâ geçerli mi"
diye bakmıyor.

Plan yalnız **uygulama çalışırken** yeniden hesaplanıyor (senkron, realtime,
saatlik tur). Uygulama kapalıyken bilgisayarda yapılan değişiklik telefona
ulaşmıyor; telefon en son açıldığı andaki planla çalmaya devam ediyor. Yeni
eklenen iş hiç çalmıyor, taşınan/silinen iş eski saatinde çalıyor.

Telefonu uygulama açılmadan güncellemenin iki yolu var: sunucunun telefonu
**dürtmesi** (anında) ya da telefonun ara ara **kendisinin bakması**
(gecikmeli). İkisinde de arka planda çalışan aynı küçük Dart işi planı
yeniden kuruyor.

### B1. Arka plan işi (her iki yolun ortak parçası)

`refreshRemindersInBackground()` — ayrı bir isolate'te, uygulama açık değilken:
1. Sunucudan kullanıcının işlerini ve hatırlatma ayarını alır,
2. **aynı** `planReminders()` ile planı hesaplar,
3. `replaceAll()` ile Android alarmlarını yeniden yazar.

İki bilinçli kısıt:
- **Hive'a dokunmaz.** Uygulama da açıksa aynı kutuyu iki isolate'in yazması
  veriyi bozar. Plan sunucudaki veriden hesaplanır; telefonun gönderilmemiş
  değişikliği (çevrimdışı) bu turda görünmez, uygulama açılınca düzelir.
- **Kullanıcının oturum jetonunu kullanmaz.** Arka plan jetonu yenilerse
  uygulamanın elindeki eski jeton "zaten kullanıldı" sayılır ve Supabase
  oturumu düşürür (kullanıcı çıkış yapmış olur). Bunun yerine cihaza özgü
  bir sır: cihaz ilk açılışta kendini kaydeder, sır güvenli depoda durur.

Sunucu tarafı:
- **Göç 12** `devices`: `user_id`, `id` (cihaz uuid), `platform`,
  `push_token` (B2 için, boş olabilir), `secret_hash`, `updated_at`.
  Kayıt/yenileme bir fonksiyondan (oturumlu istemci çağırır).
- **Edge Function `hatirlatma-verisi`**: cihaz kimliği + sır → servis rolüyle
  o kullanıcının silinmemiş iş düğümleri (`nodes`, `kind = 'task'`) ve
  `user_settings.payload`'daki hatırlatma ayarı. Başkasının grup işleri
  zaten `planReminders`'ta eleniyor.

### B2. Yol 1 — Sunucu dürtsün (anında) — **önerilen**

- `nodes` tablosuna deyim düzeyinde tetik: değişen satırların `user_id`'leri
  için `pg_net` → Edge Function `hatirlatma-durt` → o kullanıcının
  telefonlarına **FCM yüksek öncelikli veri mesajı** (görünür bildirim değil,
  yalnız "planın değişti"). Aynı kullanıcıya 15 sn içinde tek dürtme
  (`devices.last_poke_at`): sürükle-bırakla gelen beş güncelleme beş mesaj
  olmasın.
- Telefon: `firebase_core` + `firebase_messaging`; arka plan işleyicisi B1'i
  çağırır. Doze'dayken de yüksek öncelikli mesaj uyandırır; değişiklikten
  birkaç saniye sonra telefonun planı güncel.
- Değişikliği **kim** yaparsa yapsın (bilgisayar, web, ekip arkadaşının
  senin grup işini düzenlemesi) tetik sunucuda olduğu için hepsini yakalar.

**Kullanıcının elle yapacakları** (bir kez, ~10 dk):
1. Firebase konsolunda ücretsiz proje, Android uygulaması
   `com.aliokan.dizge`; `google-services.json` → `dizge/android/app/`.
2. Proje ayarları → Hizmet hesapları → anahtar (JSON) →
   `supabase secrets set FCM_SERVICE_ACCOUNT=...`.
3. Göç 12'yi panoda çalıştırmak (göç 11'deki gibi).
4. İki fonksiyonu deploy: `hatirlatma-verisi`, `hatirlatma-durt`.

Bedel: APK'ya Google Play Hizmetleri bağımlılığı (Samsung'da zaten var),
~1–2 MB. Mağaza gerekmiyor; yandan yüklenen APK'da da FCM çalışır.

### B3. Yol 2 — Telefon kendisi baksın (gecikmeli, kurulumsuz)

- `workmanager` paketi; Android'in izin verdiği en sık aralık **15 dk**.
  Her turda B1. Firebase yok, Google hesabı yok.
- Gecikme: telefon kullanılırken ~15 dk; ekran kapalı, Doze'dayken Android
  turları birleştirir — **saatler** sürebilir. Yani "toplantıyı 10 dk sonraya
  aldım" gibi yakın değişiklikler yine eski saatte çalabilir.
- B2 seçilse de B3 **yedek** olarak eklenebilir (FCM ulaşmazsa, telefon
  uzun süre çevrimdışı kalıp dönerse).

### B4. Uygulama içi düzeltme (her iki yolda)

- `ReminderScheduler`'in saatlik turu, uygulama **arka plandayken** çalışmaz:
  bugün elindeki eski veriyle B1'in kurduğu güncel planı geri ezebilir.
- Uygulama öne gelince sıra: önce senkron (çek), **sonra** plan. Bugün plan
  eski veriyle hemen kuruluyor, senkron bitince bir kez daha kuruluyor; arada
  eski bildirim çalabilir.

### B5. Kapsam dışı

- **Windows'ta** da aynı sorun tersinden var (telefonda değiştirip bilgisayar
  uygulaması kapalıysa Windows'un zamanlanmış bildirimi eski kalır). Windows'ta
  FCM yok; bilgisayarda uygulama genelde açık durduğu için şimdilik dokunulmuyor
  — açılınca zaten düzeliyor.
- Web hatırlatma kurmuyor; değişmiyor.

### B — Test

- Birim: `refreshRemindersInBackground` sahte sunucu verisiyle doğru planı
  `NoopReminderGateway`'e yazıyor; silinen/taşınan iş planda yok; Hive'a
  dokunulmuyor.
- Birim: `hatirlatma-durt` aynı kullanıcıya 15 sn içinde ikinci mesajı atmıyor
  (Deno testi, `etkinlik-cek/events.test.ts` gibi).
- Birim: uygulama arka plandayken saatlik tur planı yazmıyor.
- Cihaz (kullanıcı): telefonda uygulamayı kapat → bilgisayarda 10 dk sonraki
  bir işin saatini 30 dk ileri al → telefon eski saatte **çalmamalı**, yeni
  saatte çalmalı. Aynısı yeni eklenen ve silinen iş için.

---

## Kararlar (kullanıcıdan)

**13 Aralık, kullanıcı:** "1 + 2b uygula" — A (adlar) ve **K-B = b** (telefon
kendisi baksın, Firebase yok): "çok sık olmasına gerek yok, uygulamayı kendim
kullanıyorum." A4 (ajanda) istenmedi.

Uygularken değişenler:
- B1'de Edge Function yerine **Postgres fonksiyonu** (`hatirlatma_verisi`,
  göç 12): deploy gerekmiyor, yalnız göçü panoya yapıştırmak yeter. Arka plan
  turu onu oturumsuz bir `SupabaseClient` ile, anon anahtarı + cihaz sırrıyla
  çağırıyor.
- Aralık **30 dk** (`kBackgroundRefreshEvery`); ekran kapalıyken Android daha
  da seyrekleştirebilir.
- Her girişte yeni cihaz kimliği; çıkışta yerel sır silinir, WorkManager işi
  sökülür. Sunucuda kalan eski kayıtlar 30 gün sessiz kalınca `cihaz_kaydet`
  içinde temizleniyor.
- Telefonda gönderilmemiş değişiklik varken (kuyruk dolu) arka plan turu
  planı ezmiyor — bayrak güvenli depoda (`dizge_bekleyen_gonderim`).
- Başlıktaki küçük bayram simgesi kalktı; ad ve simge "Saatsiz" şeridinde.

**Kullanıcının elle yapacağı:** `supabase/migrations/12_20261213150000_cihazlar.sql`
panodaki SQL düzenleyicisine yapıştırılıp çalıştırılır (`supabase/panoya-yapistir.sh`).
Göç yokken uygulama sessizce eski davranışla (yalnız açıkken) devam eder.

### İlk kararlar (13 Aralık, onaydan önce)

- **K-B (asıl karar):** bildirim için hangi yol?
  - **a) Sunucu dürtsün (B2) + B3 yedek** — önerilen; anında, ama Firebase
    kurulumu senin elinle (§B2 dört adım).
  - b) Yalnız telefon kendisi baksın (B3) — kurulum yok, ama yakın
    değişikliklerde yine eski saat çalabilir.
- **K-A:** Ajanda yaprağına da ad (A4) — evet / hayır.

## Dilimler (onaydan sonra, sırayla)

1. **A1–A3** (yalnız istemci, göç yok) → testler → web'e yüklenebilir.
2. **B4** (uygulama içi düzeltme; tek başına da yarar).
3. **B1** sunucu (göç 12 + `hatirlatma-verisi`) + istemci arka plan işi.
4. K-B'ye göre **B2** (FCM) ve/veya **B3** (WorkManager).
5. Her dilimde `kNextNotes`'a madde; sürüm sonda (1.5.1).
