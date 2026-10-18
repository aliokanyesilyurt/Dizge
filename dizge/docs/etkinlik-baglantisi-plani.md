# Etkinlik Bağlantısı Planı

**Durum:** B1–B3 ve Ö3 indi (18 Ekim 2026). Sunucuda bekleyen: göç 11'i yapıştırmak, `etkinlik-cek`'i dağıtmak, zamanlayıcı sırları.

## İstek (kullanıcı, 18 Ekim)

"Mailden ve Luma'dan katılacağın etkinlikleri doğrudan takvime yazdıracak bir
online bağlantı geliştir."

## Sorun

Luma'ya kayıt olunca ya da mailde bir davet gelince etkinlik Dizge'ye elle
yazılıyor. İstenen: uygulama açık olmasa da **sunucuda** çalışan bir bağlantı,
etkinliği takvime iş olarak düşürsün; cihazlar realtime ile görsün.

## Nereden gelir — iki kaynak, tek biçim

İkisi de sonunda aynı şeyi taşır: **iCalendar (`VEVENT`)**. Bu yüzden tek
ayrıştırıcı, tek yazıcı; yalnız giriş kapısı ikiye ayrılır.

| Kaynak | Nasıl gelir | Not |
|---|---|---|
| **Luma** | Luma'nın kişisel takvim aboneliği (`https://api.lu.ma/ics/get?...`) — yalnız kayıt olunan etkinlikler | Kullanıcı linki bir kez yapıştırır |
| **Gmail davetleri** | Gmail davetleri zaten Google Takvim'e düşüyor → Google Takvim'in "iCal biçiminde gizli adres"i | Kullanıcı linki bir kez yapıştırır |
| **Diğer mailler** (Outlook, kurumsal, `.ics` ekli her şey) | Kişiye özel adrese yönlendirme: `takvim+<jeton>@<alan-adı>` | Alan adı + gelen posta servisi gerekir (bkz. Açık sorular) |

Gmail API'ye OAuth ile bağlanmak **reddedildi**: `gmail.readonly` kısıtlı kapsam,
Google güvenlik denetimi ister; mağazasız dağıtımda (bkz. dağıtım hedefi) değmez.

## Karar önerisi (kullanıcı cevabından sonra, 18 Ekim)

Kullanıcı: "E-postadan event daveti geliyorsa takvime eklensin; tek Luma
göndermiyor ki." → Asıl kaynak **mail**, Luma yalnız örnek.

Gmail bunu zaten yapıyor: `.ics` taşıyan her davet maili (Luma, Eventbrite,
Meetup, Zoom, Teams, kurumsal…) Google Takvim'e kendiliğinden düşer. Dolayısıyla
**tek bir link** — Google Takvim'in "iCal biçiminde gizli adres"i — bütün mail
davetlerini Dizge'ye taşır. Alan adı, posta sunucusu, Gmail izni gerekmez.

1. **B1–B3:** Google Takvim gizli adresi (+ isteğe bağlı başka `.ics` linkleri).
2. **Katılım durumu:** kabul edilen (`ACCEPTED`/`TENTATIVE`) ve organizatörü
   kullanıcı olan → takvime. Henüz cevaplanmamış (`NEEDS-ACTION`) → **havuza**
   (`inPool: true`), kullanıcı isterse takvime sürükler. Reddedilen → hiç gelmez.
3. **B4 (posta adresi) rafa kalktı:** yalnız Gmail dışı bir posta kutusu
   bağlanmak istenirse açılır.
4. **Renk:** kaynak başına (kullanıcı kararı).

Kullanıcıya bir kez gösterilecek ayar: Google Takvim → Ayarlar → Etkinlik
ayarları → "Davetiyeleri takvimime ekle: Herkesten" ve Gmail'den etkinlikler
açık.

## Veri

### Migration 11 — `11_<damga>_etkinlik_kaynaklari.sql`

```sql
create table public.event_sources (
  user_id      uuid not null references auth.users (id) on delete cascade,
  id           text not null,
  kind         text not null check (kind in ('ics', 'mail')),
  label        text not null default '',     -- "Luma", "Google"
  url          text,                          -- ics: abonelik linki (gizli)
  token        text unique,                   -- mail: adresteki jeton (128 bit)
  tz           text not null,                 -- eklendiği cihazın saat dilimi
  color_hex    text,                          -- içe alınan işlerin rengi
  last_sync_at timestamptz,
  last_error   text,
  hidden_at    timestamptz,                   -- gizle, silme
  primary key (user_id, id)
);
```

- RLS: kullanıcı yalnız kendi satırını görür/yazar. `url` gizli bir sır —
  istemciye geri okunurken maskelenir (`…/ics/get?…a1b2`), tam hali yalnız
  Edge Function'ın servis rolüyle okunur.
- `tz` şart: `Task.startHour` yerel saat (double), `date` yerel gün. UTC
  `DTSTART` sunucuda bu dilime çevrilir.

### İçe alınan iş (`nodes`, kind = task)

Yeni tablo yok; mevcut senkron hattı aynen kullanılır.

- **id:** `uuid v5(kaynak.id + VEVENT.UID)` → aynı etkinlik iki kez gelirse aynı
  satıra yazılır, çift kayıt olmaz.
- **payload:** `title` ← SUMMARY, `place` ← LOCATION, `body` ← URL + DESCRIPTION
  ilk satırları, `date`/`startHour`/`durationHours` ← DTSTART/DTEND (tz'ye
  çevrilmiş), `isFixed: true`, `colorHex`/`categoryName` ← kaynağın rengi.
  Tam gün etkinlik → saatsiz iş.
- Payload'a isteğe bağlı iki anahtar: `sourceId`, `sourceRev` (SEQUENCE /
  LAST-MODIFIED). Eski sürüm tanımaz, işi normal iş görür → **istemci göçü yok**.
- **Kullanıcının düzenlemesi kazanır:** sunucu yalnız şu durumda üstüne yazar:
  satır yok, ya da satırın `updated_at`'i son içe alma damgasına eşit (yani
  kullanıcı dokunmamış). Kullanıcı saati kaydırdıysa kaynak değişse de ezilmez.
- **Katılmadığın etkinlik gelmez:** ATTENDEE içinde kullanıcının satırı
  `PARTSTAT=DECLINED` ise atlanır. Luma beslemesi zaten yalnız kayıtlıları verir.
- **İptal:** `STATUS:CANCELLED` ya da beslemeden düşen gelecekteki etkinlik →
  iş silinmez, **gizlenir** (mezar taşı değil; `tags`'e `iptal` + havuz dışı).
  Geçmiş etkinliklere hiç dokunulmaz.
- Pencere: bugünden −1 gün … +180 gün. Tekrarlayan VEVENT (RRULE) bu pencerede
  tek tek açılır; Dizge rutinine çevrilmez (kural eşlemesi kırılgan).

## Sunucu

### B2 — Edge Function `etkinlik-cek` (Deno)

- Girdi yok → bütün görünür `ics` kaynaklarını sırayla çeker; girdi
  `{source_id}` → yalnız onu (uygulamadaki "Şimdi çek" düğmesi, kullanıcı JWT'si
  ile; başkasının kaynağını çekemez).
- `pg_cron` her 15 dakikada bir çağırır.
- Ayrıştırma: küçük, test edilmiş kendi `VEVENT` okuyucusu (satır katlama,
  TZID, VALUE=DATE, RRULE açılımı için `rrule` paketi). Hata → `last_error`'a
  yazılır, diğer kaynaklar etkilenmez.
- Güvenlik: yalnız `https://`; özel IP/localhost'a istek reddedilir (SSRF);
  yanıt 2 MB ve 10 sn ile sınırlı.
- Yazım `nodes`'a servis rolüyle; realtime yayını cihazlara kendiliğinden ulaşır.

### B4 — Edge Function `posta-al` (alan adı varsa)

- Gelen posta servisi (Cloudflare Email Routing → Worker, ya da Postmark
  Inbound) mesajı imzalı webhook ile POST eder.
- Alıcı adresteki `<jeton>` → `event_sources` satırı → kullanıcı.
- `text/calendar` parçası ya da `.ics` eki aynı ayrıştırıcıdan geçer. METHOD
  REQUEST/PUBLISH → yaz, CANCEL → gizle.
- Gmail yönlendirme doğrulama maili de bu adrese gelir: içindeki doğrulama
  linki kaynağın `last_error` alanına "Gmail onayı bekliyor: <link>" olarak
  düşer, uygulama gösterir.
- Jeton yenilenebilir (eski adres ölür).

## Arayüz — Hesap → **Bağlantı**

Ad tek kelime: **Bağlantı**. Mevcut `account_tiles` bileşenleriyle:

```
Bağlantı
 ├─ StatusTile  "Luma"     · 5 dk önce çekildi · 3 etkinlik     [⋯]
 ├─ StatusTile  "Google"   · Hata: 404 — link yenilenmiş olabilir [⋯]
 └─ ActionTile  "Takvim linki ekle"  → sayfa: ad, link, renk; "Nasıl bulunur?"
                                       altında Google için 3 adımlık yol
                                       (gizli adres + davet ayarı)
[⋯] menüsü: Şimdi çek · Rengi değiştir · Gizle
```

- Takvimde içe alınan işin bloğunda küçük kaynak işareti yok (taste: tek
  vurgu); ayrım rengiyle ve önizleme kartındaki "Luma'dan" satırıyla.
- Bildirim varsayılan değil.

## Dilimler

| # | İş | Doğrulama |
|---|---|---|
| B1 | Migration 11 + RLS + maskeli okuma görünümü | `dogrulama-10` SQL betiği |
| B2 | `etkinlik-cek` + VEVENT ayrıştırıcı + pg_cron | Deno testleri: Luma örneği, Google örneği, tam gün, TZID, RRULE, DECLINED, CANCELLED, kullanıcı düzenlemesi ezilmiyor |
| B3 | Hesap → Bağlantı (liste, ekle, şimdi çek, gizle) | widget testleri; uçtan uca: gerçek Luma linkiyle iş takvime düşüyor |
| B4 | `posta-al` + posta adresi kutusu | yalnız alan adı kararından sonra |
| B5 | `kNextNotes`'a madde | — |

## İsteğe bağlı (kullanıcı, 18 Ekim)

"Bu online mod benim isteğime bağlı olsun."

- Özellik **varsayılan kapalı**. Açmanın iki yolu: ilk girişteki Başlangıç
  akışında "Mail davetleri" adımı (bkz. `ilk-giris-plani.md`) ya da Hesap →
  Bağlantı'daki anahtar.
- Kapalıyken Hesap → Bağlantı yalnız anahtarı ve bir satır açıklama gösterir;
  link alanları görünmez.
- Anahtar kapatılınca: `event_sources` satırları `hidden_at` alır, sunucu çekmeyi
  durdurur. Daha önce gelen işler takvimde **kalır** (gizle, silme). Tekrar
  açılınca eski linkler geri gelir, yeniden yapıştırmak gerekmez.
- Sunucu tarafında kapı: `etkinlik-cek` yalnız `hidden_at is null` kaynakları
  çeker; istemcinin anahtarı tek başına yetmez, karar satırda.

## Kapanan sorular

- Cevaplanmamış davet → **havuza** (kullanıcı onayı, 18 Ekim).
- Renk kaynak başına; posta adresi (B4) rafta.

## Uygulama notları (indi, 18 Ekim)

- **Göç 11** `event_sources` + `event_imports`. Sahibi okur, yazma yalnız
  fonksiyonlardan. İstemci: `my_event_sources` (maskeli), `add_event_source`,
  `update_event_source`, `hide_event_source`. Servis rolü:
  `event_sources_due`, `import_events`, `mark_event_source`. Zamanlayıcı
  `pg_cron` + `pg_net`, sırlar Vault'ta.
- Sunucu kapısı `user_settings.payload.invitesOn` (Ö1'in tablosu): istemcideki
  anahtar `FeaturePrefs.invitesOn`, bütün cihazlara taşınır.
- **`supabase/functions/etkinlik-cek/`**: `ics.ts` (okuyucu, saat dilimi
  `Intl` ile), `events.ts` (tekrar açılımı, katılım, işe çevirme), `index.ts`
  (Deno; cron sırrı ya da kullanıcı JWT'si). Bağımlılıksız okuyucu Node ile
  sınanıyor: `node --test supabase/functions/etkinlik-cek/events.test.ts`.
  `index.ts` `npx deno@2.1.4 check` ile tür denetiminden geçti.
- Takvim sahibi: Google'ın `X-WR-CALNAME`'i (birincil takvimde e-posta) ya da
  oturum e-postası. Hiçbiri katılımcı listesinde yoksa kendi etkinliği sayılır.
- Kullanıcının düzenlemesi kazanır: `event_imports.written_at` satırın
  `updated_at`'ine eşit değilse sunucu dokunmaz. Kullanıcı sildiyse de.
- Hiç yazılmamış iptal/ret havuza boş yere düşmez.
- Uygulama: Hesap → **Bağlantı** (`invites_section.dart`), Başlangıç'ta
  **Davetler** adımı (Ö3). Misafirde ikisi de kilitli.
- Saat dilimi: Flutter IANA adı vermiyor; UTC+3 → `Europe/Istanbul`, öteki
  tam saatler `Etc/GMT±N` (yaz saati uygulayan ülkede yarım yıl bir saat
  kayar; gerekirse `flutter_timezone`).

## Dağıtım (bir kez)

1. Panoya göç 10 ve 11'i yapıştır (`supabase/panoya-yapistir.sh`).
2. `supabase functions deploy etkinlik-cek --no-verify-jwt`
3. Uzun rastgele bir dize üret; ikisine de aynısını yaz:
   - `supabase secrets set ETKINLIK_CRON_SECRET=<dize>`
   - panoda: `select vault.create_secret('https://<ref>.supabase.co', 'project_url');`
     `select vault.create_secret('<dize>', 'etkinlik_cron_secret');`
4. Uygulamada Hesap → Bağlantı → anahtarı aç → Google linkini ekle.
