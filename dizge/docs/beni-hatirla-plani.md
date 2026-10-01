# Beni Hatırla Planı

**Durum:** Tamamlandı, dizge.vercel.app'te yayında (1 Ekim)
**Tarih:** 1 Ekim 2026
**Önceki:** `web-surumu-plani.md` (K4'ü değiştiriyor)

---

## 1. Amaç

Webde her yenilemede ve her açılışta parola sorulmasın.

- **"Beni hatırla" işaretli:** Sayfa **72 saat** (3 gün) kapalı kalmadıkça
  oturum açık kalır.
- **İşaretsiz:** Oturum hemen düşmez, sayfa yenilenince sürer. Sayfa **12 saat**
  kapalı kalırsa sonraki açılışta yeniden giriş istenir.
- Kutu son seçimi hatırlar. Süre dolup oturum düşünce kutu da boşalır.
  "Çıkış"a basmak kutuya dokunmaz.

Ortak bilgisayar için gizli sekme yeterli: gizli pencere kapanınca tarayıcı
kayıtlı oturumu zaten siliyor (kullanıcının notu, 1 Ekim).

K4 böylece "A: bellekte" yerine **"B: tarayıcıda, süreli"** olur. İş
verisi (görevler, planlar) webde yine **bellekte** kalır. Saklanan tek şey
oturum jetonu.

---

## 2. Bugünkü durum (koddan doğrulandı)

| Konu | Durum |
|---|---|
| Oturum ayarı | `bootstrap.dart:228` `webAuthOptions()`: `persistSession: false` |
| PKCE | `tab_storage.dart` `TabPkceStorage` → `sessionStorage` (değişmiyor) |
| Tarayıcı katmanı | `core/browser.dart` → `browser_web.dart` / `browser_stub.dart`, şimdilik yalnız `sessionStorage` |
| Paket | `supabase_flutter` `FlutterAuthClientOptions.localStorage` kendi depomuzu kabul ediyor, verilince `persistSession` bayrağının önüne geçiyor |
| Giriş formu | `welcome_screen.dart:476-524` e-posta, parola alanları; Google düğmesi `:653` |

---

## 3. Tasarım

### 3.1 Depo: `RememberedSessionStorage` (yeni, `data/remembered_session.dart`)

Supabase'in `LocalStorage` arayüzünü uygular, `localStorage`'a tek bir
anahtar yazar (`dizge.oturum`):

```json
{ "session": "<supabase jetonu>", "seenAt": 1759320000000 }
```

- `persistSession(s)`: zarfı yazar, `seenAt` = şimdi. Sekme açıkken Supabase jetonu saatte bir yeniliyor ve
  bu yazmayı tetikliyor; ayrıca sayfa kapanırken (`pagehide`) `seenAt`
  güncellenir. Yani **12 saat, sayfanın kapalı kaldığı süre** olarak sayılır.
- `accessToken()` / `hasAccessToken()`: zarf yoksa ya da
  `şimdi − seenAt` süreyi (kutu işaretliyse 72, değilse 12 saat) aşmışsa
  zarfı ve kutu seçimini siler, `null` döner.
- `removePersistedSession()`: zarfı siler ("Çıkış" bunu çağırıyor).
- Saat sağlayıcı dışarıdan verilir, testte sahte saat kullanılır.

### 3.2 Seçim nerede tutulur

Kutunun değeri `localStorage`'da (`dizge.hatirla`), kutuya basınca yazılır.
Depo süreyi buna bakarak seçer. Google'a gidip dönünce de yerinde durduğu
için ayrı bir aktarma gerekmez. Süre dolup zarf silinince bu anahtar da
silinir; "Çıkış" silmez.

### 3.3 Arayüz (`welcome_screen.dart`)

Parola alanının altında, yalnız webde (`webModeProvider`) ve yalnız giriş
kipinde (kayıtta değil):

```
[ E-posta              ]
[ Parola               ]
☐ Beni hatırla
[        Giriş         ]
──────── ya da ────────
[  Google ile giriş    ]
```

- `CheckboxListTile` değil, sola yaslı `Checkbox` + metin (`InkWell` ile
  metne basınca da değişir). İlk açılışta **boş**, sonra son seçim.
- Masaüstü / Android'de görünmez, oralarda oturum zaten kalıcı.

### 3.4 Tarayıcı katmanı

`browser.dart`'a `localGet/localSet/localRemove` ve `onPageHide(callback)`
eklenir. Stub'ta bellekte sözlük, `onPageHide` boş.

---

## 4. Dilimler

### H1: Depo ve süre mantığı
- `RememberedSessionStorage` + tarayıcı katmanı eklemeleri.
- Testler: işaretli → 71 saat sonra var, 73 saat sonra yok ve kutu boş; işaretsiz → 11 saat
  sonra var, 13 saat sonra yok ve zarf silinmiş; çıkış zarfı siliyor;
  bozuk JSON → `null`, çökme yok.
- `webAuthOptions()` bu depoyu kullanır, `web_mode_test.dart:42` güncellenir.

**Bitti sayılır:** testler geçiyor, `flutter analyze` temiz.

### H2: Kutu ve Google dönüşü
- Giriş formunda kutu, seçimin depoya ve `sessionStorage`'a aktarılması.
- Widget testleri: kutu yalnız web + giriş kipinde; ilk açılışta boş, son seçimi gösteriyor.

**Bitti sayılır:** testler geçiyor.

### H3: Tarayıcıda doğrulama ve yayın
- Yerelde: işaretsiz giriş → yenile → oturum açık. İşaretli giriş →
  sekmeyi kapat-aç → oturum açık. Gizli sekme kapat-aç → giriş istiyor.
  Google ile işaretli giriş → kapat-aç → oturum açık.
- `web-surumu-plani.md` K4 satırı güncellenir, Vercel'e yayın.

---

## 5. Karar bekleyenler

| # | Soru | Önerim |
|---|---|---|
| B1 | Süreler | ✅ İşaretli **72 saat**, işaretsiz **12 saat** (sayfa kapalıyken sayılır) |
| B2 | Kutu son seçimi hatırlasın mı? | ✅ **Evet**; süre dolunca boş gelir |
