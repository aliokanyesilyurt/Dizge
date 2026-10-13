# Renk · Bölüm · Hedef · Mobil Gezinme Planı

**Durum:** M, R, H, B indi (13 Ekim 2026). Göç 09 panoda çalıştırılmayı bekliyor.
**Tarih:** 13 Ekim 2026
**Kaynak:** kullanıcının 13 Ekim isteği ve menü ekran görüntüsü (`dizgeolcek.jpeg`)

Dört istek var. Birbirinden bağımsız oldukları için dört ayrı dilim grubu olarak
yazıldı; her grup kendi başına inebilir.

| Grup | Ne | Göç | Boyut |
|---|---|---|---|
| **M** | Mobil gezinme: menü boşluğu, kaydırarak açma, sekmeler, ay/hafta | yok | küçük |
| **R** | Daha çok renk + özel renk (iş, kategori, alışkanlık, rozet, grup) | yok | orta |
| **B** | Grup içinde ekipler + ekibe toplu iş atama | 09 | orta |
| **H** | Hedefler: sıralı adımları programa yazarak dolan büyük görev | yok | büyük |

Önerilen sıra: **M → R → H → B**. M küçük ve ekran görüntüsündeki hata orada.
B ekip işi; bireysel kullanımı etkilemediği için en sona kaldı.

---

## 1. Mevcut durum (doğrulandı)

| Ne | Nerede | Durum |
|---|---|---|
| İş/kategori/alışkanlık renkleri | `kTaskColors` (`models/task.dart:858`) | 8 renk, **hex** olarak saklanıyor; özel renk için göç gerekmez |
| Rozet ve grup rengi | `kAvatarColors` (`theme/palette.dart:581`) | 8 renk, sunucuda **sıra numarası** (`smallint`); özel renk sığmaz |
| Renk seçiciler | `category_dialogs.dart`, `habits_screen.dart`, `profile_section.dart`, `group_create_sheet.dart`, `group_screen.dart` | 5 ayrı nokta dizisi, ortak bileşen yok |
| Grup rolleri | `group_members.role` | yalnızca `owner` / `member`; bölüm yok |
| İş önerme | `TaskProposal` (E3, göç 08) | tek kişiye; toplu gönderim yok |
| Alt görev | — | yok; `nodes.kind` yalnızca `task`, `note` kabul ediyor |
| Menü (dar ekran) | `app_shell.dart:230` | `Drawer` varsayılan **304 px**, içindeki `_Sidebar` **258 px** → sağda 46 px boş şerit (ekran görüntüsündeki boşluk bu) |
| Ay / hafta | `PageView` var (`monthly_view_screen.dart:247`, `week_view_screen.dart:560`) | telefonda kaydırma çalışmıyor; nedeni M4'te aranacak |

---

## M — Mobil gezinme

### M1 — Menüdeki boşluk
`Drawer(width: _Sidebar._expandedWidth)`. Çekmece ile kenar çubuğu aynı
genişlikte olunca sağdaki şerit kaybolur. Çubuğun sağ çizgisi çekmecede
gereksiz; dar ekranda kaldırılır.
**Kabul:** 360 px genişlikte çekmece açıkken içerik ile kenar arasında boşluk yok
(golden test).

### M2 — Menüyü kaydırarak açma
- Soldan kenar sürüklemesi her ekranda menüyü açar: `drawerEdgeDragWidth: 28`.
- Android'in hareketli gezinmesi soldan geri çekmeyi kendisi yakalıyor. Bu yüzden
  sürükleme alanı sistem hareket payının (`MediaQuery.systemGestureInsets.left`)
  hemen sağından başlar; aksi hâlde menü yerine "geri" çalışır.
- Ay ve hafta `PageView`'leri bu 28 px'i yutmamalı; kenardaki sürüklemeyi çekmeceye
  bırakırlar.

### M3 — Alt sekmeler arasında kaydırma
Alt menüdeki sıra: **Takvim → Ajanda → İşler → Havuz**. Bu sırada sola/sağa
kaydırınca sonraki/önceki sekmeye geçilir.

**Çakışma:** Takvim zaten yatay kaydırmayı ay/hafta değiştirmek için kullanıyor.
Önerilen çözüm:
- **Ajanda, İşler, Havuz:** sayfanın her yerinden kaydırmak sekme değiştirir.
- **Takvim:** sayfayı kaydırmak ay/hafta değiştirir (M4). Takvimden Ajanda'ya
  kaydırarak geçmek için sağ kenardan sürükleme (28 px) kullanılır.

Geçiş, `AnimatedSwitcher` yerine yatay kayan bir `PageView`'e taşınmaz. Sekme
içerikleri ağır; hepsini yan yana kurmak telefonda pahalı. Hızlı bir yatay
fırlatma (hız > 600 px/s, yatay pay > dikey pay × 2) sekmeyi değiştirir ve
mevcut solma geçişi yön bilgisiyle sağa/sola kayar.

### M4 — Ay ve hafta telefonda sırayla kaysın
İki `PageView` kodda var ama telefonda kaymıyor. Olası neden: blok sürükleme ve
uzun basma tanıyıcıları yatay jesti `PageView`'den önce kazanıyor. Yapılacaklar:
1. Widget testinde telefon boyunda (390×844) fırlatma ile hatanın yeniden üretilmesi.
2. Ay ızgarasındaki hücre ve hafta ızgarasındaki blok tanıyıcılarının yatay
   jesti bırakması (blok sürükleme uzun basmayla başladığı için kayıp yok).
3. Kaydırma bir sayfa atlar, sırayı bozmaz (`pageSnapping` açık, çok sayfa atlatan
   fırlatma yok).

**Kabul:** testte sola fırlatma bir sonraki ayı/haftayı, sağa fırlatma bir
öncekini açar; uzun basıp sürükleme hâlâ bloğu taşır.

---

## R — Renkler

### R1 — Daha çok hazır renk
- `kTaskColors` 8'den **16**'ya: mevcut sekiz sıra ve değer **aynen kalır**
  (eski kayıtlar ve `kLegacyTaskColors` eşlemesi bozulmasın), sonuna sekiz yeni ton
  eklenir: limon, çivit, fuşya, şeftali, gül, buz, zeytin, gri.
- Rozette kimlikten türeyen renk (renk seçmemiş kişi) **ilk sekizde kalır**;
  yoksa herkesin rozeti bir gecede başka tona geçerdi (`kAvatarDerivedCount`).
- `kAvatarColors` 8'den **16**'ya; aynı kural. Yeni tonların hepsi koyu mürekkeple
  AA eşiğini (4.5:1) geçmeli; `avatar_test.dart` 16'sını da ölçer.
- Eski sürümler 8'den büyük sıra numarasını görünce `% length` ile sararak
  gösterir; çökmez ama başka renk görür. Telefonların güncellenmesi önerilir.

### R2 — Ortak renk seçici + özel renk
Beş ayrı nokta dizisi tek bileşende birleşir: `ColorPickerField`
(`lib/widgets/color_picker.dart`).

```
┌───────────────────────────────┐
│ ● ● ● ● ● ● ● ●               │  hazır renkler, 2 satır
│ ● ● ● ● ● ● ● ●               │
│ Özel  ◐ ◐ ◐   [ + ]           │  son kullanılan özel renkler + ekle
└───────────────────────────────┘
          [ + ] →  alt sayfa:
┌───────────────────────────────┐
│   (renk tekerleği / ton halkası)│
│   Açıklık  ━━━━━●━━━━          │
│   #  3BA7FF                    │
│   [önizleme: rozet / iş bloğu] │
│              [Vazgeç] [Seç]   │
└───────────────────────────────┘
```

- Önizleme, rengin kullanılacağı yeri gösterir: rozet seçiliyorsa harfli daire,
  iş seçiliyorsa küçük bir iş bloğu.
- Rozet için mürekkep `inkOn` ile seçilir; kontrast 4.5:1'in altındaysa
  "Bu renkte harfler zor okunur" uyarısı çıkar, seçime engel olmaz.
- Son kullanılan 6 özel renk cihazda tutulur.

### R3 — Rozet ve grup için özel renk (göç **gerekmedi**)
Uygularken değişti: `avatar_color` ve `groups.color` zaten `smallint` ve yalnız
`>= 0` kısıtı var. Özel renk aynı sayıya gömüldü: `0x4000` biti açıksa kalan 14 bit
renk (R5 G5 B4), kapalıysa palet sırası (`encodePaletteColor` /
`decodePaletteColor`). Eski sürümler `% length` ile sarıp bir palet rengi gösterir.
Bedeli kanal başına 16–32 kademe; seçici rengi bu hassasiyete yuvarlayarak gösterir.
Hedefler de göçsüz indiği için 09 Ekipler'in.

---

## B — Ekipler (grup içinde)

> S3/S4 kararları bu bölümün veri modelini değiştirdi; bkz. **Kararlar**.

### B1 — Veri (göç 09, `09_20261013200000_ekipler.sql`) — panoda çalıştırılmalı
- `group_teams (id, group_id, name, color, position)`, `team_members (team_id, user_id)`.
  Kişi birden çok ekipte olabilir (S3).
- Yazma yalnız fonksiyonlardan: `create_team`, `update_team`, `delete_team`
  (sahip), `set_team_member` (sahip herkesi, üye kendini). Okuma `group_teams_of`.
- İşin ekibi payload'da `teamId`; `nodes_access` okuma şartına `can_see_team`
  eklendi: ekibe bağlı işi ekibin üyeleri, yazanı ve grubun sahibi görür.
  `apply_mutations`'a dokunulmadı. Silinen ekibin işi herkese açılır.
- Gruptan çıkan kişi ekiplerinden de düşer (tetikleyici).
- İstemci ekip işlemlerini ayrı `TeamGateway` arayüzünden yapıyor; hepsi `rpc`.

### B2 — Grup sayfası
- **Ekipler** bölümü: renk, ad, kişi sayısı, ilk dört rozet; "Katıl / Ayrıl".
- Sahip "Ekip kur" ile ad + renk (R2 seçicisi) verir; ekibe dokununca üye
  listesi (işaretle/kaldır), düzenle, sil.
- (Ertelendi) Üye satırında ekip çipleri, rozette ekip halkası.

### B3 — Ekibe iş önermek
- Ekip sayfasında "Ekibe iş öner": her üyeye ayrı öneri (E3 akışı), öneren
  kendine önermez, gün ve saat seçilir. Sonda "N kişiye önerildi".

### B4 — İşi ekibe bağlamak
- Düzenleyicide grup işinde **Ekip** satırı ("Herkes" ya da bir ekip); kişisel
  işte ve ekibi olmayan grupta görünmez. Kopya ekibi devralır.

---

## H — Hedefler

Fikir: büyük bir görev (ör. "YKS Fizik tekrarı") sıralı adımlara bölünür
(Vektörler → Kuvvet → Newton → …). Adım bir **onay kutusu** değildir. Adım
**programa yazılınca** hedefin doluluğu artar, o iş takvimde tamamlanınca adım
biter. Diğer uygulamalardaki alt görev listesinden farkı bu: ilerleme takvimden gelir.

Ad: **Hedefler** (tek kelime; "Proje", "Plan" kullanılmadı çünkü plan başka
yerlerde geçiyor).

### H0 — Veri (göç **gerekmedi**)
Uygularken değişti: hedef ayrı bir tür değil, **notun eki** (`Note.goal`).
`nodes.kind` kısıtına dokunulmadı; senkron, LWW ve grup bağlamı notunki. Eski
sürümler hedefi adımların madde listesi olan düz bir not olarak görür (gövde
adımlardan yeniden yazılıyor), bozuk bir iş olarak değil.
- `Goal { color, steps: [GoalStep { id, title }] }`
- `Task.goalId`, `Task.stepId` payload içinde; göç yok. Kopya bağı devralmaz.
- İlerleme **saklanmıyor**: `progressOf` her çizimde işlerden okur. Havuzdaki iş
  adımı programa yazılmış saymaz.

### H1 — Hedefler ekranı
Kenar çubuğunda **Listeler** altında, Yapılacaklar'ın üstünde.

```
┌────────────────────────────────────────┐
│ ● YKS Fizik tekrarı            6 / 14  │
│ ████████▒▒▒▒▒░░░░░░░░░░░░              │  dolu: biten · çizgili: programda
│ Sıradaki: Newton'un yasaları           │
│                      [Programa ekle →] │
└────────────────────────────────────────┘
```

Karta dokununca adımlar açılır. Sıralama ve ekleme düzenleme sayfasındaki
metin alanında (her satır bir adım); adı değişmeyen adım kimliğini, yani
takvimdeki bağını korur. Sürükleyerek sıralama ilk sürümde yok. Her adımın
yanında durumu yazar: **bekliyor** · **Çar 14:00** · **✓ 12 Eki**. Çok satırlı
yapıştırma desteklenir: konu listesi yapıştırılınca her satır bir adım olur.
YKS öğrencisinin konu listesini tek tek yazmasına gerek kalmaz.

### H2 — Programa yazmak
- **Programa ekle**, hızlı ekleme sayfasını hazır doldurur: başlık
  "Fizik · Newton'un yasaları", renk hedefin rengi, gün ve saat kullanıcıdan.
- **(Ertelendi)** Haftalık görünümde havuz panelinde ayrı bir şerit: **Sıradaki adımlar**.
  Her hedefin sıradaki adımı bir çip olarak çıkar ve havuz çipleri gibi ızgaraya
  sürüklenir.
- **Sıra korunur:** bir adım programa yazılınca o hedefin sıradaki çipi bir sonraki
  adıma geçer. Böylece adımlar sırayla dağılır. Adım atlamak istenirse hedef
  kartından elle seçilebilir.

### H3 — Doluluk ve tamamlama
- İş takvimde tamamlanınca adım biter (`doneAt`), çubuğun dolu kısmı ilerler.
- İş silinir ya da havuza düşerse adım yeniden **bekliyor** olur. Tamamlanmış adım
  geri alınırsa doluluk da geri iner.
- Bütün adımlar bitince kart "Tamamlandı" olur ve listeden **gizlenir, silinmez**
  ("Biten hedefleri göster" anahtarı var).
- Gruplarda hedef paylaşılır; adımlar B3'teki gibi bölüme önerilebilir (B'den sonra).

---

## Dilim sırası ve doğrulama

| Dilim | Bağımlılık | Test |
|---|---|---|
| M1 | — | golden: çekmece genişliği |
| M2 | M1 | widget: kenar sürüklemesi menüyü açar |
| M4 | — | widget: fırlatma ay/hafta değiştirir, uzun basma bloğu taşır |
| M3 | M4 | widget: Ajanda'da sola fırlatma İşler'i açar |
| R1 | — | avatar kontrast testi 16 renk |
| R2 | R1 | widget: özel renk seçilip kategoriye yazılır |
| R3 | R2 | birim: hex önceliği + yakın sıra yedeği |
| H0 | — | birim: Goal JSON gidiş-dönüş, senkron |
| H1–H3 | H0 | widget: ekle → doluluk artar → tamamla → adım biter → sil → geri iner |
| B1–B3 | göç 09, R2 | birim: bölüme öneri N kişiye N satır |

Her dilim: test + `flutter analyze` temiz + ayrı commit. Sürüm numarası grup
bitince artar.

---

## Kararlar (13 Ekim 2026)

- **S1:** Takvimde sayfayı kaydırmak ay/hafta değiştirir; sekme geçişi takvimde
  yalnız kenardan. Diğer sekmelerde her yerden.
- **S2:** Kullanıcıya örnekle yeniden soruldu; cevap gelene dek öneri (iki katman)
  geçerli.
- **S3:** Bir üye **birden çok ekipte** olabilir. Sahip atayabilir, üye kendisi de
  katılabilir. Discord'daki rol–kanal gibi: bir iş bir ekibe bağlanabilir ve o işi
  yalnız o ekibin üyeleri görür. Bu B1'i değiştirir: `group_members.department_id`
  yerine `team_members (team_id, user_id)` ara tablosu, `nodes.team_id` sütunu ve
  RLS'e "ekibe bağlı işi yalnız ekip üyeleri okur" kuralı.
- **S4:** Ad **Ekip** (Bölüm değil). Tablo adları `group_teams`, `team_members`.
