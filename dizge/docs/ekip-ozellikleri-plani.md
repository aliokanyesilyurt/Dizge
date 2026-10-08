# Ekip Özellikleri Planı — Görünürlük · Ortak Boş Saat · Görev Önerme

**Durum:** E1 (§11) ve E2 (§12) indi, 8 Ekim; migration 07 panoda çalıştı. E3 (§13) indi, 9 Ekim; migration 08 panoya yapıştırılmayı bekliyor. Kalem modu (`kalem-modu-plani.md`) kullanıcı isteğiyle beklemede.
**Tarih:** 8 Ekim 2026
**Önceki:** `ekip-plani-notlari.md` (dört soru), `gruplar-*.md` (grup temeli),
`ajanda-modu-plani.md`, `havuz-ve-surukleme-plani.md`

---

## 1. İstenen

Dört özellik içeren bir spek geldi:

1. Izgara ↔ ajanda geçişi + cihaz içi el yazısı tanıma
2. Başkasının takvimine sürükleyerek görev atama, sahibin onayıyla
3. Gruptakilerin ortak boş saatlerini istemcide hesaplayıp vurgulama
4. Takvim görünürlük katmanları: `busy_only` / `titles_only` / `full_transparency`

---

## 2. Bugün ne var (doğrulandı)

| Ne | Durum |
|---|---|
| **Özellik 1** | **Var.** `ajanda-modu-plani.md` dokuz dilimin dokuzu indi (16 Ağu). `mlkit_recognizer.dart` + `windows_ink_recognizer.dart`, `ink_canvas.dart`, `agenda_review_sheet.dart` (tanınan metin onaylanmadan görev olmaz, Karar Ab). `app_shell.dart` mod geçişinde zaten `AnimatedSwitcher` kullanıyor. |
| Grup modeli | Grup = **ortak takvim**. `nodes.group_id` dolu satırları tüm üyeler görür. **Kişisel** satırları (`group_id is null`) yalnız sahibi görür (migration 03 RLS). |
| Görev verisi | `nodes.payload` **jsonb**. Başlık, not, çizim ve saatler bu JSON'un içinde, ayrı sütunlarda değil. |
| `TaskStatus` | `todo / doing / done`: tamamlanma ekseni. Onay kavramı yok. |
| Roller | `group_members.role`: `owner / member` |
| Sürükleme | Havuzdan ızgaraya `DragTarget` var (`week_time_grid.dart`), ancak yalnız kendi takvimine. |

**Sonuç:** Özellik 1 için yeni iş yok. 2, 3 ve 4 numaralı özellikler,
`ekip-plani-notlari.md`'de bekleyen ekip işinin ta kendisi. Bu plan o notun dört
sorusunu da yanıtlıyor (§8).

---

## 3. Spekte düzeltilmesi gereken üç nokta

**D1 — RLS sütun boşaltamaz.** Row Level Security satır süzer; bir satırı
gösterip `title`'ı `null` döndüremez. Üstelik başlık bir sütun değil,
`payload` JSON'unun içinde. Doğrusu: başkalarının kişisel satırlarına RLS ile
**hiç** erişim verilmez. Erişim yalnız `security definer` bir fonksiyondan
geçer. Fonksiyon payload'ı görünürlük düzeyine göre SQL içinde **budayarak**
döndürür (§4). Gizli alanlar sunucudan hiç çıkmaz. Bu, spekin asıl istediği
güvenceyi (veri istemciye gelmesin) karşılar.

**D2 — Onay, `status` enum'una girmez.** `TaskStatus` "yapıldı mı" sorusunu
yanıtlıyor. "Kabul edildi mi" ayrı bir eksen. Aynı enum'a `pending_approval`
eklenirse "bekleyen ama yarısı yapılmış iş" gibi anlamsız durumlar doğar ve
mevcut üç `TaskStatus` kullanımı bozulur. Öneri ayrı bir **öneri tablosu**
(§6). Sahibin takvimine görev, ancak kabul edilince girer.

**D3 — Web'de bit işlemleri 32 bit.** Uygulamanın web sürümü var. Dart'ın `int`
türü web'de JS sayısı olarak çalışır, bit operatörleri de 32 bitle sınırlıdır.
Bir günün 15 dakikalık 96 dilimi tek `int`e sığmaz. Bu yüzden `Uint32List`
kullanılır: gün başına üç kelime. Ayrıca web'de `Isolate` yok. `compute()`
orada ana iş parçacığında çalışır. Hesap küçük olduğu için bu sorun değil
(§5).

---

## 4. Dilim E1 — Görünürlük katmanları (önce bu, ötekiler buna dayanıyor)

**Karar E1a — Düzey grup başına, varsayılan `busy_only`.** Sütun
`group_members.visibility_level`'a eklenir, `profiles`'a değil. Aynı kişi
ailesine her şeyini, iş grubuna yalnız dolu/boş bilgisini göstermek
isteyebilir. Varsayılan en kapalı düzeydir: kimse yanlışlıkla açılmaz.

**Migration 07** (`07_<damga>_gorunurluk_ve_oneriler.sql`):

```sql
create type public.visibility_level as enum ('busy_only','titles_only','full_transparency');
alter table public.group_members
  add column if not exists visibility_level public.visibility_level not null default 'busy_only';

-- Kendi düzeyini yalnız kendisi değiştirir.
create function public.set_my_visibility(gid uuid, lvl public.visibility_level) ...

-- Ortak grubun üyelerinin kişisel bloklarını, her birinin O GRUPTAKİ düzeyine
-- göre budayarak döndürür. Çağıran o grubun üyesi değilse boş döner.
create function public.member_calendar(gid uuid, range_from date, range_to date)
returns table (user_id uuid, id text, level public.visibility_level, payload jsonb)
language sql security definer stable set search_path = public as $$ ... $$;
```

Budama tek bir `case` ile yapılır:

| Düzey | Döndürülen payload anahtarları |
|---|---|
| `busy_only` | yalnız zaman alanları: başlangıç saati, süre, gün, tekrar kuralı, son tarih, `completedOn/skippedOn` |
| `titles_only` | yukarıdakiler + `title` (`notes`, `sketch`, `tags`, `place` yok) |
| `full_transparency` | payload'ın tamamı |

Tekrar kuralı her düzeyde gönderilir, çünkü haftalık tekrarlanan bir dersin
dolu saatleri ancak kural açılarak bulunur. Tarih aralığı süzgeci de
bu yüzden "tekrarı aralığa değebilecek satırlar" diye kurulur.

**İstemci:**
- Başkalarının blokları `AppStore`'a **girmez**. Store'a girerse senkron
  motoru onları kendi satırı sanıp göndermeye çalışabilir. Ayrı, salt okunur
  bir `memberCalendarProvider(groupId, range)` (`FutureProvider.family`) ve
  ayrı bir Hive kutusu (`member_cache`) kullanılır. Çevrimdışıyken son bilinen
  hâl gösterilir ve üzerine "son güncelleme: …" yazılır.
- Realtime bu veriyi taşıyamaz: dinleyenin satırı okuma izni yok. Tazeleme
  ekran açılınca, aşağı çekince ve 5 dakikada bir yapılır.
- **Meşgul bloğu:** `title == null` ise `IgnorePointer` + gri, çizgili blok ve
  üzerinde "Meşgul" yazısı. Sahibin avatarı köşede durur (`owner_avatar.dart`).
- Hesap → Gizlilik bölümüne (`privacy_section.dart`) "Gruplarda görünürlüğüm"
  satırı eklenir. Her grup için üç seçenekli bir `ShadSelect`.

**Testler:** Budama fonksiyonu için SQL doğrulama betiği (üç düzey × üç
üye), payload → `Task` dönüşümünde `title` yokken çökmeme ve meşgul bloğu
widget testi.

---

## 5. Dilim E2 — Ortak boş saat motoru

**Karar E2a — 15 dakikalık dilim, `Uint32List`.** Izgaranın en ince adımı
15 dakika. Gün başına 96 bit = 3 × 32 bit.

```dart
// core/overlap.dart: saf Dart, Flutter içe aktarmaz (isolate'e gönderilebilsin).
class BusyMask { final Uint32List words; ... }        // gün × 3 kelime
BusyMask maskFor(List<TaskLite> tasks, DateRange r);  // tekrarı açar
BusyMask freeForAll(List<BusyMask> members, {required DayWindow window});
List<FreeSlot> slots(BusyMask free, {Duration minLength = 30.min});
```

- Hesap: üyelerin maskeleri `OR` ile birleştirilir, ardından `NOT` alınır ve
  günün çalışma penceresiyle `AND` yapılır. Gece 03:00'ü "herkes boş" diye
  önermemek için pencere varsayılan 09:00–22:00'dir.
- **Isolate dürüstlüğü:** 8 kişi × 14 gün × 3 kelime yaklaşık 340 tamsayı
  işlemi eder. Bu, isolate açma maliyetinden küçük. `compute()` yalnız aralık
  31 günü aşarsa kullanılır, altında doğrudan hesaplanır. Bunun da testi
  olur.
- Onay bekleyen öneriler (E3) maskeye **girmez**. Spekteki "kapasiteye dahil
  edilmez" kuralı budur.
- **UI:** Grup takviminin haftalık görünümüne "Ortak boş" anahtarı eklenir
  (`week_header_bar.dart`). Açıkken ortak boş dilimler, ızgaranın arkasında
  hafif nefes alan (`AnimationController`, 2 sn döngü, düşük opaklık) yeşil
  bantlar olarak görünür. `MediaQuery.disableAnimations` açıksa bantlar
  durağan kalır. Banda dokunulunca "Buraya toplantı koy" kısayolu çıkar ve
  E3'ün öneri akışını hazır saatle açar.

**Testler:** Maske birim testleri (tekrar, gece yarısını aşan blok, 32 bit
sınırındaki dilimler 31/32/63/64) ve web derlemesinde aynı sonuç (`flutter test
--platform chrome` ile bir test).

---

## 6. Dilim E3 — Görev önerme ve onay

**Karar E3a — Öneri ayrı tabloda yaşar, kabul edilince takvime girer.**

```sql
create table public.task_proposals (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null references public.groups on delete cascade,
  from_user uuid not null references auth.users,
  to_user   uuid not null references auth.users,
  payload   jsonb not null,             -- önerilen görev (saat dahil)
  state     text not null default 'pending'
            check (state in ('pending','accepted','declined','moved')),
  decided_at timestamptz, created_at timestamptz not null default now()
);
-- RLS: from_user ya da to_user okur; yalnız grup üyesi, yalnız aynı gruptaki
-- birine ekler; durumu yalnız to_user değiştirir (accept/decline RPC'si).
alter publication supabase_realtime add table public.task_proposals;
```

- **Kabul:** `accept_proposal(id, new_payload default null)` RPC'si.
  Hedefin `nodes` tablosuna satırı **sahibin kendi adına** yazar ve `state`'i
  günceller. Bunu tek işlemde yapar. "Farklı saate kaydır" seçeneği aynı
  RPC'ye yeni saatle gönderilir (`state = 'moved'`).
- **Ret:** satır silinmez, `declined` olur. Listede gizlenir (gizle, silme
  kuralı).
- **Bildirim:** iki taraf da `task_proposals`'ı Realtime ile dinler. Öneren,
  kararı saniyeler içinde toast olarak görür (`undo_toast.dart` idiomu).
  Push bildirimi yok, uygulama açıkken çalışır.

**UI:**
- Grup ekranında bir üyenin avatarına dokununca onun **takvimi** açılır:
  E1'in budanmış blokları salt okunurdur. Kendi havuz panelinden
  (`pool_panel.dart`) ya da kendi bloğundan buraya sürükle-bırak yapılır. Bu,
  mevcut `DragTarget` idiomunun genişletilmiş hâlidir.
- Dolu saate bırakmak serbesttir. Çakışan bloklar, ızgaranın mevcut yan yana
  yerleşimiyle (`Stack` + `Positioned`) gösterilir. Öneri bloğu %55 opak ve
  kesik kenarlıdır, üzerinde önerenin avatarı durur.
- **Sahip tarafı:** bekleyen öneriler kendi haftalık ızgarasında aynı
  saydam stille görünür ve kapasite/pasta grafiğine (`day_pie_chart.dart`)
  girmez. Dokununca bir `ShadSheet` açılır: **Kabul et**, **Reddet**,
  **Başka saate**. Sonuncusu saat seçiciyi (`time_rows.dart`) açar.
- Üst çubukta bekleyen öneri sayısını gösteren küçük bir rozet bulunur.

**Testler:** RLS betiği (üye olmayan öneremez, alıcı dışında kimse karar
veremez), kabul RPC'sinin nodes satırını sahibin `user_id`'siyle yazdığının
doğrulanması, öneri bloğunun kapasite dışı kaldığını gösteren birim testi ve
onay sayfası widget testi.

---

## 7. Sıra ve büyüklük

| Dilim | Ne | Bağımlılık | Kaba boyut |
|---|---|---|---|
| E1 | Görünürlük: migration 07a, `member_calendar`, meşgul bloğu, ayar | — | büyük |
| E2 | Ortak boş motoru + parlayan bantlar | E1 | orta |
| E3 | Öneri tablosu, sürükle-bırak, onay sayfası, Realtime | E1 (E2 yalnız kısayol için) | büyük |

Her dilim kendi başına yayınlanabilir. E1 tek başına bile "ekibimin ne zaman
dolu olduğunu görüyorum" değerini taşır.

Migration'ların panoda elle çalıştırılması gerekecek (önceki gruplar
migration'larındaki gibi).

---

## 8. `ekip-plani-notlari.md`'nin dört sorusu: önerilen yanıtlar

1. **Toplantı vakti:** ortak boş saat önerilir (E2). Oylama yok, gerekirse
   sonra eklenir.
2. **Görevlendirme:** kabul/ret var. Doğrudan takvime girmez (E3).
3. **Görünürlük:** kişi kendisi seçer, grup başına ayrı, varsayılan
   yalnız dolu/boş (E1).
4. **Roller:** mevcut `owner/member` yeterli. Herkes öneri yapabilir, çünkü
   son söz her zaman takvim sahibinde.

Hatırlatma: ekip bunu şirket adına kullanırsa Vercel Pro gerekir.

---

## 9. Onaydan önce kararını beklediğim noktalar

- **K1: ✅ grup başına** (8 Ekim).
- **K2: ✅ varsayılan yalnız dolu/boş (`busy_only`)** (8 Ekim).
- **K3: ✅ 09:00–22:00, en kısa boşluk 30 dk** (8 Ekim).
- **K4: ✅ fark etmez**; önce kalem modu gelecek.
- **K5: ✅ özellik 1 ayrı ve büyük bir iş** → `kalem-modu-plani.md`.

## 10. Kapsam dışı

Push bildirimi (uygulama kapalıyken), toplantı oylaması, öneriye yorum
yazma, başkasının görevini düzenleme ve rol bazlı izinler.

---

## 11. Kapanış notu — E1 (8 Ekim)

İndi: migration `07_20261008210000_gorunurluk.sql` (`visibility_level`,
`set_my_visibility`, `member_calendar`), `GroupMember.visibility`,
`MemberTask`, `core/member_calendar.dart` (sağlayıcı, önbellek, şerit
yerleşimi) ve `screens/member_week_screen.dart`. Grup sayfasında bir
üyeye dokununca onun haftası salt okunur açılıyor. Aynı sayfadaki
**Görünürlük** bölümünde üç seçenek var: Gizli / Başlık / Açık.
Toplam 823 test geçiyor, 21'i yeni; analiz temiz.

**Plandan bilinçli sapmalar:**
- Ayar Hesap → Gizlilik'te değil, **grup sayfasında**. Düzey grup başına
  ayarlandığı için ayarın yeri de o grubun sayfası.
- Ayrı bir Hive kutusu açılmadı. Önbellek, profil önbelleğiyle aynı idiomla
  `LocalStore`'da grup başına tek bir anahtarda tutuluyor ve yalnız son
  çekilen haftayı saklıyor. Başka bir haftayı o haftaymış gibi göstermek,
  tek seferlik işleri sessizce kaybettirirdi.
- Migration 07 yalnız E1'i içeriyor. Öneri tablosu (E3) kendi
  migration'ında gelecek.
- Üye listesi `select('*')` ile çekiliyor. Göç çalışmadan sütun adıyla
  istenseydi liste kırılırdı; gelen yeni istemci sütunu bulamazsa düzeyi
  "Gizli" sayıyor.
- Haftalık ızgara (`WeekTimeGrid`) yeniden kullanılmadı. O bileşen, on bir
  geri çağırması olan bir düzenleme yüzeyi; salt okunur görünüm için ayrı,
  küçük bir ızgara yazıldı.

**Elle tur (göçten sonra):** iki hesap aynı grupta olmalı. B, A'nın haftasını
açar ve blokları "Meşgul" olarak görür. A, düzeyini "Başlık" yapar; B ekranı
tazeleyince başlıklar görünür. A "Açık" seçince B bloğa dokunup notu görür.

---

## 12. Kapanış notu — E2 (8 Ekim)

İndi: `core/overlap.dart` (saf Dart motor; `BusyMask` gün başına üç
`Uint32List` kelimesi), `groupFreeTimeProvider` ve `busySpansFor`
(`core/member_calendar.dart`), `widgets/week_grid/free_band.dart` ve haftalık
başlıktaki **Boş** anahtarı. Anahtar yalnız gerçek bir grup bağlamında
görünüyor; açılınca 09:00–22:00 arasında herkesin en az 30 dakika boş olduğu
aralıklar ızgarada nefes alan bantlarla çiziliyor. Sistem animasyonları
kapalıysa bantlar durağan. Toplam 843 test geçiyor, 20'si yeni; analiz temiz.

**Hesap:** Diğer üyelerin budanmış takvimi (E1), benim kişisel işlerim ve bu
grubun ortak işleri meşgul sayılıyor. Başka grupların işleri sayılmıyor:
onları diğer üyeler de görmüyor, hesap iki yöne eşit kalmalı. Süresiz ve
saatsiz işler kimseyi meşgul etmiyor. Kısmen dolu 15 dakikalık dilim dolu
sayılıyor.

**Plandan sapmalar:**
- "Buraya toplantı koy" kısayolu yazılmadı. Bant dokunuş almıyor; banda
  dokunmak altındaki boş alana dokunmak demek ve o saatte iş açıyor. Ayrı bir
  kısayola gerek kalmadı.
- Bant rengi yeşil değil, temanın vurgu rengi. Palette yeşil bir belirteç yok.
- 1200 px'ten dar ekranda grup bağlamında **yoğunluk seçicisi gizleniyor** ve
  "Boş" yalnız simgeyle görünüyor. Altıncı denetim başka türlü sığmadı
  (900 px'te 46 px taşma ölçüldü).
- Isolate eşiği 31 gün. Haftalık görünüm her zaman doğrudan hesaplıyor; uzun
  aralık yolu testle doğrulandı.

**Bu işten önce de var olan bir sorun:** haftalık başlık, kişisel bağlamda da
700 px genişlikte test yazı tipiyle 102 px taşıyor. Bu iş onu
kötüleştirmiyor ama ayrıca bakılmalı.

---

## 13. Kapanış notu — E3 (9 Ekim)

İndi: migration `08_20261009090000_gorev_onerileri.sql` (`task_proposals`,
`propose_task`, `accept_proposal`, `decline_proposal`, `my_proposals`,
Realtime), `models/task_proposal.dart`, `core/proposals.dart` (sağlayıcı,
gelen/giden ayrımı, karar bildirimi) ve `widgets/proposal_sheets.dart`
(saydam öneri bloğu, karar sayfası, öneri sayfası, bekleyenler listesi).
Toplam 873 test geçiyor, 30'u yeni; analiz temiz.

**Akış:** Grup sayfasında bir üyeye dokununca açılan haftasında boş bir
saate dokunmak ya da alttaki havuz şeridinden bir işi bir saate sürüklemek
"Öner" sayfasını açar. Öneri alıcının ekranında iki yerde görünür: üstteki
"N görev önerisi yanıt bekliyor" şeridinde ve kişisel haftalık ızgarada %55
opak, kesik kenarlı, önerenin rozetini taşıyan blok olarak. Dokununca
**Kabul et / Başka saate / Reddet**. Kabulde satırı sunucu alıcının adına
yazar, artımlı çekim onu takvime getirir. Öneren, karar Realtime ile
geldiğinde bir bildirim görür.

**Plandan sapmalar:**
- Öneri açmak için doğrudan `insert` politikası yok; yazma yolu yalnız
  `propose_task`. Üyelik denetimi, payload beyaz listesi ve sınırlar (başlık
  200 karakter, saat gün içinde, kişi çifti başına 50 bekleyen) bir `with
  check`e sığmazdı. `group_members`'taki kuralın aynısı.
- Öneri gövdesi beyaz listeden geçiyor: başlık, not, yer, renk, gün, saat,
  süre. Tekrar, grup, sahip ve tamamlanma bilgisi öneriden gelmiyor.
  Takvim satırının kimliğini sunucu üretiyor.
- "Başka saate" yeni bir payload değil, yeni gün ve saat alıyor
  (`accept_proposal(pid, new_date, new_start)`). Alıcı başlığı değiştirmek
  isterse kabulden sonra kendi işi gibi düzenler.
- Rozet üst çubukta değil, çevrimdışı şeridinin altındaki ince bir şeritte.
  Dar ekranda üst çubuk yok, haftalık başlıkta da yer kalmadı (§12).
- Öneriler yalnız kişisel ve "Tüm İşler" bağlamında ızgarada görünüyor.
  Kabul edilen iş kişisel takvime girdiği için grup takviminde durması
  yanıltıcı olurdu. Şerit her bağlamda görünüyor.
- Sürükleme kaynağı haftalık ekranın havuz paneli değil, üye haftasının
  altındaki havuz şeridi. Üye haftası ayrı bir sayfa; panel orada yok.
  Havuzdaki iş yerinde kalıyor, öneri bir kopya.
- Ret sayfası gerekçe sormuyor (yorum yazma §10'da kapsam dışı).

**Elle tur (göçten sonra):** A ve B aynı grupta. A, B'nin haftasını açar,
boş bir saate dokunup "Sunum" önerir. B'nin ekranında birkaç saniye içinde
şerit ve saydam blok belirir. B "Başka saate" ile ertesi güne alır; iş
B'nin takvimine girer, A "başka saate aldı" bildirimini görür. A'nın ikinci
önerisini B reddeder; blok kalkar, A bildirimi görür.
