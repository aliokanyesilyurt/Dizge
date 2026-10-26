# Açılış · Ayarların Hesaba Bağlanması

**Durum:** onaylandı ve **uygulandı** (26 Ekim) — A1, A3, A4; sürüm bekliyor

**Planla farklar:**

1. **A3 — yükleme çizgisi kalktı.** Ara karede yalnız logo (kullanıcının isteği: "sadece logo gözüksün").
2. **A4 — bekleme yalnız bu cihaz hesapla daha önce eşitlendiyse** (senkron imleci var). Bu cihazdaki ilk girişi ilk senkron karşılıyor; araya girmek onun kararını öne alırdı.
3. **`syncNow()` süren turu döndürüyor:** motor açılışta kendi turunu başlatmış olabiliyor; kapı onun sonunu bekliyor.

**Ölçüm:** 1018 test; tek kırık `due_display_test` (tarihe bağlı, bu işten önce de kırık). Debug APK derlendi, kaynaklar geçerli. Gerçek cihazda açılışa henüz bakılmadı.
**Tarih:** 26 Ekim 2026

---

## 0. Şikâyet ve kök sebep

| # | Kullanıcı ne gördü | Kök sebep |
|---|---|---|
| 1 | Webde tema vb. her açılışta sıfırlanıyor | Webde depo `InMemoryStore` (W3, `bootstrap.dart:openStore`). Tema `settings.themeMode` anahtarında, yalnız yerel depoda — webde sekme kapanınca gidiyor. Masaüstü/telefonda kalıyor ama **cihaza bağlı**: başka cihazda açan hesap kendi ayarını görmüyor |
| 2 | Android açılışı beyaz/çirkin | `launch_background.xml` düz beyaz / `colorBackground`; logo yok. Android 12+ sistem açılışı (ikon + zemin) hiç ayarlanmamış. Logo zemini `#0E0E10`, uyarlanır ikon zemini `#0F0F11`, Flutter ara karesi (`_Splash`) `#050507` — üç ayrı siyah |
| 3 | Hesapla açınca eski veri bir an görünüyor | Açılışta kayıtlı oturum geri yüklenince `AppShell` hemen çiziliyor; çekim arkadan geliyor |

Sunucu tarafı hazır: `user_settings.payload` + `save_my_settings` anahtar
bazında birleştiriyor (Ö1'den). **Göç gerekmiyor.**

---

## 1. Dilimler

Sıra: **A1 → A3 → A4.** A1 asıl şikâyet; A3–A4 aynı ara kareyi paylaşıyor.

### A1 — Görünüm ayarları hesaba bağlanır

Yeni `lib/core/display_prefs.dart`: `FeaturesController`'ın aynı kalıbı
(önce yerel, sonra sunucu, `pending` bayrağı, eski kopya beklenen değişikliği
ezmez). Ayrı denetçiler kalır; bu sınıf yalnız onları sunucuyla eşitler.

**İlke (K2 cevabı):** ayar hesabın. Hesapla giren her yerde — web, telefon,
masaüstü — aynı ayarı görür. Cihazda kalan tek şey işletim sisteminin verdiği
izin, çünkü onu hesap veremez.

| Ayar | Anahtar (payload) | Hesapta mı |
|---|---|---|
| Tema | `themeMode` | ✅ |
| Izgara sıklığı | `gridDensity` | ✅ |
| Kullanım modu | `usageMode` | ✅ |
| Boşluk etiketi | `gapLabel` | ✅ |
| Bayramlar | `holidays` | ✅ |
| Havuz paneli açık | `poolPanelOpen` | ✅ |
| Bugünün enerjisi | `energyToday` | ✅ (`gün\|kademe` biçimi aynen; gün değişince yine kalkar) |
| Notlar görüldü | `notesSeen` | ✅ |
| Hatırlatma ayarları (açık mı, ne kadar önce) | `reminders` | ✅ |
| Telemetri rızası | `telemetryConsent` | ✅ |
| Bildirim izni soruldu mu | — | ❌ İzni telefonun kendisi veriyor; başka cihazda yeniden sorulmalı |

- Her denetçinin `set()`'i, mevcut yerel yazmanın ardından `displayPrefs.push(key, value)` çağırır.
- `refresh()` sunucudan okur, tanınan anahtarları ilgili denetçiye uygular; sunucuda hiç yoksa yereldekini yukarı taşır (misafirken seçilmiş tema hesaba geçer).
- Misafir: `LocalOnlySettingsGateway` — bugünkü gibi yerelde kalır.

**Testler:** sahte kapıyla: değiştir → patch gitti; sunucu farklı → yerel güncellendi; bekleyen değişiklik varken eski sunucu kopyası ezmiyor; tanınmayan değer açılışı düşürmüyor.

### ~~A2~~ — düştü (K1)

Ayar hesapta durduğu için tarayıcıya ayrıca yazmaya gerek yok. Webde hesaplı
açılışta ayarlar A4'teki açılış beklemesinde hesaptan gelir, ilk kare doğru
temayla çizilir. Hesapsız (misafir) webde ayar sekme kapanınca gider —
misafirin hesabı yok, bu beklenen.

### A3 — Android açılışı: tek siyah, yalnız logo

- **Tek renk:** `#0E0E10` (logonun kendi zemini). `ic_launcher_background` da buna çekilir.
- **Android 12+** (`values-v31/styles.xml`, gece/gündüz aynı): `windowSplashScreenBackground` = `#0E0E10`, `windowSplashScreenAnimatedIcon` = `ic_launcher_foreground`. Sistemin kendi giriş animasyonu (ikonun büyüyüp oturması) kullanılır; ek kütüphane yok. Logo dairesel maskeye sığıyor (ölçüldü: en uç nokta merkezden ~%31, maske yarıçapı %33).
- **Android 11 ve altı:** `launch_background.xml` → `#0E0E10` zemin + ortada logo.
- **Flutter ara karesi (`_Splash`):** zemini temadan değil **aynı `#0E0E10`**'dan, logosu aynı boyda/yerde. Böylece sistem açılışından Flutter'a geçişte renk sıçraması olmaz; ince yükleme çizgisi kalır (A4 beklerken). Uygulamaya geçiş mevcut `AnimatedSwitcher` sönmesiyle.
- Windows ve web açılışına dokunulmuyor (istek Android).

### A4 — Hesapla açılışta önce güncelle

`HomeGate` bugün yalnız Başlangıç kararı için bekliyor. Genişletilir:

- **Kayıtlı oturum geri yüklendiyse (misafir değil) ve çevrimiçiyse:** `_Splash`
  açıkken birlikte beklenir → `engine.syncNow()` (artımlı çekim + kuyruk)
  + `featuresProvider.refresh()` + `displayPrefs.refresh()`.
- **Üst sınır 3 sn** (bugünkü `settingsWait` 4 sn'nin yerine tek sınır). Ağ yavaşsa
  yerel veriyle açılır, çekim arkada sürer — hiçbir zaman açılışı kilitlemez.
- **Çevrimdışı ya da misafir:** beklemeden açılır (bugünkü gibi).
- Tam çekim **yapılmaz**: `_listenForLogin`'deki B4 uyarısı geçerli, yalnız artımlı.

**Testler:** hesaplı + çevrimiçi → çekim bitmeden `AppShell` yok; çekim 3 sn'yi
aşarsa yine açılıyor; misafir/çevrimdışı → `_Splash`'ta beklenmiyor.

### Kapanış

- `kNextNotes`'a iki madde: "Tema ve görünüm ayarların hesabınla her cihazda", "Yeni açılış ekranı; açılırken planların güncellenir".
- `flutter analyze` + tüm testler; Android'de gerçek cihazda açılış bakılır (12+ ve mümkünse 11-).

---

## 2. Kararlar (26 Ekim)

- **K1:** Tarayıcıya yazılmaz; ayar hesapta durur. A2 düştü.
- **K2:** Bütün ayarlar hesapta; yalnız işletim sisteminin bildirim izni cihazda.
