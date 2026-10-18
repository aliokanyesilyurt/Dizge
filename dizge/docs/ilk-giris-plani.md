# İlk Giriş Planı — Başlangıç akışı ve özellik seçimi

**Durum:** Onaylandı (18 Ekim 2026). Ö1 ve Ö2 indi; göç 10 panoda bekliyor. Sırada Etkinlik Bağlantısı B1–B3, sonra Ö3.

## İstek (kullanıcı, 18 Ekim)

"Yavaştan uygulamaya ilk girişe onboarding ayarlamak lazım; kullanıcı belli
özellikleri, gruba katılıp katılmayacağını seçebilsin vs."

## Bugün ne var

- Girişten (`welcome_screen.dart`, `auth_gate.dart`) sonra kullanıcı
  doğrudan takvime düşüyor. Hiçbir soru sorulmuyor.
- Menüde (`app_shell.dart`) bütün bölümler herkese açık: Yıllık, Aylık,
  Haftalık, Saatlik, Ajanda, Rutinler, Hedefler, Yapılacaklar, Notlar,
  Alışkanlıklar, Raporlar.
- Özellik kapatma diye bir şey yok. Yerel tercih deseni var:
  `HolidayPrefs` / `ReminderSettings` (StateNotifier + yerel depo).

## Arayüz adı

**Başlangıç** (tek kelime). Hesap'taki kalıcı karşılığı: **Özellikler**.

## Akış

Girişten hemen sonra, takvimden önce. Tam ekran, adım adım. Üstte ince ilerleme
çizgisi ("2/5"), altta **İleri**. Her adımda sağ üstte **Atla**. Atlanan adım
varsayılanda kalır. Her şey sonradan Hesap'tan değiştirilebilir. Adımlar:

| # | Adım | Ne seçilir | Varsayılan |
|---|---|---|---|
| 1 | **Görünüm** | Açık · Koyu · Sistem (mevcut seçici yeniden kullanılır) | Sistem |
| 2 | **Özellikler** | Anahtar listesi: Rutinler, Hedefler, Alışkanlıklar, Notlar, Raporlar (Ajanda'yı kullanım modu yönetiyor, bu adımda o seçici de durur). Her birinin altında bir satır ne işe yaradığı | Hepsi açık |
| 3 | **Grup** | Davet koduyla katıl · Grup kur · Şimdilik yok | Şimdilik yok |
| 4 | **Davetler** | "Mail davetlerini takvime al" anahtarı. Açılırsa Google linki burada yapıştırılır ya da "Sonra" denir | Kapalı |
| 5 | **Hazır** | Seçimlerin özeti + "Takvime geç" | — |

- Takvim görünümleri (Yıllık/Aylık/Haftalık/Saatlik) ve Yapılacaklar/Havuz
  **kapatılamaz**: uygulamanın omurgası.
- 4. adım, Etkinlik Bağlantısı (B1–B3) inene kadar akışta görünmez.

## Özellik kapatınca ne olur

- Bölüm menüden ve sekmelerden **gizlenir**. Veri silinmez (gizle, silme).
- Kapalı özelliğin takvimdeki izleri kalır, yalnız girişi kalkar: örneğin
  Alışkanlıklar kapalıyken haftalık ekrandaki alışkanlık şeridi gizlenir ama
  alışkanlıktan doğmuş işler takvimde durur.
- Tekrar açılınca her şey kaldığı yerden döner.

## Kime gösterilir

- **Yeni hesap:** bir kez, girişten sonra.
- **Var olan kullanıcı:** akış zorla açılmaz. Hesap → Özellikler aynı
  anahtarları sunar. Yenilikler'de bir madde: "Kullanmadığın bölümleri
  Hesap → Özellikler'den gizleyebilirsin."
- Misafir profil de görür; Grup ve Davetler adımları kilitli ("Giriş yapınca
  açılır" + giriş düğmesi). Misafirin seçimi yalnız bu cihazda kalır.

## Veri

- `FeaturePrefs { Set<Feature> off; bool onboardingDone; }` —
  `HolidayPrefs` deseniyle, StateNotifier + yerel depo.
- Cihazlar arası taşınır (giriş yapanda): ayrı tablo, göç 10 (bkz. Ö1
  notları). Yeni telefonda akış tekrar sorulmaz.

## Dilimler

| # | İş | Doğrulama |
|---|---|---|
| Ö1 | `FeaturePrefs` + menü/sekme/şerit filtreleri + Hesap → Özellikler | widget testi: kapalı bölüm menüde yok, verisi duruyor |
| Ö2 | Başlangıç akışı (adım 1, 2, 3, 5) + `onboardingDone` kapısı | widget testi: yeni hesapta açılır, ikinci girişte açılmaz, Atla varsayılanı korur |
| Ö3 | Adım 4 (Davetler), Etkinlik Bağlantısı B3'ten sonra | — |
| Ö4 | `kNextNotes`'a madde | — |

## Önerilen sıra (iki planla birlikte)

Ö1 → Ö2 → Etkinlik Bağlantısı B1–B3 → Ö3. Önce Özellikler gelir, çünkü
Başlangıç akışı o anahtarlara yazıyor. Davetler adımı en son eklenir, çünkü
arkasındaki sunucu işi ondan önce hazır olmalı.

## Kararlar (kullanıcı, 18 Ekim)

- Sıra ve özellik listesi onaylandı.
- Seçimler **cihazlar arası taşınır** — "online giriş bu yüzden var".
- **Giriş yapanla misafir arasında fark olsun:** misafirde seçim yalnız bu
  cihazda kalır; Grup ve Davetler adımları misafirde kilitli ("Giriş yapınca
  açılır" + giriş düğmesi).

## Ö1 — uygulama notları (indi, 18 Ekim)

- Ajanda listede yok: kullanım modu (`UsageMode`) zaten açıp kapatıyor; iki
  düğme aynı sekmeyi yönetirse hangisinin kazandığı belirsiz kalırdı.
- `lib/core/features.dart`: `Feature`, `FeaturePrefs`, `FeaturesController`,
  `SettingsGateway` (ekiplerdeki `TeamGateway` gibi ayrı arayüz; test
  sahteleri habersiz kalır).
- Sunucu: göç **10** `user_settings` (yalnız sahibine açık; `profiles` grup
  arkadaşlarına göründüğü için oraya konmadı). `my_settings()` /
  `save_my_settings(p)`; kayıt üstüne birleşir. Göç çalışmadan istemci
  sessizce yerelde kalır.
- Önce yerel, sonra sunucu; gidemeyen değişiklik `pending` bekler ve
  sunucudaki eski kopya onu ezmez. Misafirken yapılan seçim, hesaba geçince
  sunucuda kayıt yoksa taşınır.
- Kapatılan bölüm kenar çubuğundan kalkar; o an açıksa haftaya dönülür;
  Alışkanlıklar kapalıyken haftalık şerit de gizlenir.

## Ö2 — uygulama notları (indi, 18 Ekim)

- `HomeGate` (`auth_gate.dart`): kapı içeri aldığında takvimden önce karar
  verir. Yerelde "görüldü" ise hiç beklemez. Değilse sunucudaki tercihi en çok
  4 sn bekler, sonra: cihazda kayıt varsa sessizce "görüldü" yapar (eski
  kullanıcıya zorla açılmaz), yoksa akışı açar. Karar bir kez verilir; ilk
  senkron arkadan veri indirse de akış yarıda kesilmez.
- Adımlar Hesap'taki kartların **kendisi** (`ThemeCard`, `UsageModeCard`,
  `FeaturesCard`): iki yerde iki ayrı düğme olmasın. Seçim anında yazılır.
- Grup adımı mevcut `showAcceptInviteDialog` ve `GroupCreateSheet`'i açar.
  Misafirde kilitli: "Giriş yapınca açılır" + Giriş yap (misafirlik biter,
  akış girişten sonra yeniden sorulur).
- Testler: `pumpApp` varsayılan olarak akışı görülmüş sayar
  (`onboarded: true`); akışı sınayan `baslangic_test.dart` kapatır.
