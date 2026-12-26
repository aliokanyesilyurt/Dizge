# Asistan Planı: Anlat ya da Göster, Dizge Kursun

**Durum:** API'siz sürüm indi (26 Aralık 2026, §8). API'li dilimler (A0–A6)
ertelendi, soruları bekliyor.
**Tarih:** 11 Ekim 2026
**İlgili:** `kalem-modu-plani.md` (hayalet önizleme + ✓/✕ ortak), `ekip-ozellikleri-plani.md`,
`taste-tasarim-plani.md` (önce o iner)

---

## 1. İstenen

Kullanıcı programını **anlatır** ("hafta içi 7'de kalkıyorum, 9–17 iş, salı
perşembe 19'da spor, pazar annemleri arıyorum") ya da **gösterir** (ders
programının, vardiya çizelgesinin, bir Excel tablosunun ekran görüntüsü).
Dizge bunu doğrudan bir programa çevirir: tekrar eden işler, rutinler,
alışkanlıklar, özel günler, havuz.

Bu özellik Dizge'yi kişisel bir araçtan **satılabilir bir ürüne** taşıyan
şey: boş bir takvimle başlamak yerine ilk dakikada dolu bir hafta.

---

## 2. Kararlar (önerilen)

### Aa: Asistan asla sessizce yazmaz

Kalem modunun kuralı burada da geçerli: çıktı önce bir **taslak** olur.
Taslak haftalık ızgarada **hayalet bloklar** olarak görünür, her biri ✓ / ✕
taşır, en üstte "Hepsini ekle" vardır. Taslağı onaylamadan hiçbir görev
oluşmaz. Silme yoktur ("gizle, silme"): asistan var olan bir işi kaldırmak
isterse onu **havuza** önerir.

> **Ortak parça:** Kalem K2'deki hayalet önizleme ile asistan taslağı aynı
> bileşendir (`DraftLayer`). Bir kez yapılır, iki özellik kullanır.

### Ab: Anahtar uygulamada değil, sunucuda

APK ve Windows zip'i açılabilir; API anahtarı içlerine konamaz. Akış:

```
Dizge (Flutter)
  └─ POST  supabase/functions/asistan   (kullanıcının oturum JWT'si ile)
        ├─ JWT doğrula, kotayı düş (assistant_usage tablosu)
        ├─ Claude Messages API  ← metin + görsel + küçük bağlam
        │     yapılandırılmış çıktı (JSON şema) → işlem listesi
        └─ JSON'u şemaya karşı doğrula, istemciye dön
Dizge: işlemleri Task / Habit modeline çevirir → DraftLayer
```

Supabase zaten arka uç; Edge Function (Deno, TypeScript, resmî
`@anthropic-ai/sdk`) yeni bir sunucu açmadan bu işi görür. Anahtar
`supabase secrets` içinde durur. Web sürümü de aynı uç noktayı kullanır.

### Ac: Çıktı serbest metin değil, işlem listesi

Model yalnız şemaya uyan bir JSON döner (`output_config.format`):

```jsonc
{
  "ops": [
    { "op": "task",    "title": "Spor", "weekdays": [2,4], "start": "19:00",
      "end": "20:30", "repeat": "weekly", "category": "Spor", "energy": "high" },
    { "op": "habit",   "title": "Su iç", "perDay": 8 },
    { "op": "special", "title": "Annemin doğum günü", "date": "03-14", "kind": "birthday" },
    { "op": "pool",    "title": "Pasaport yenile" }
  ],
  "question": null,          // belirsizse TEK soru, ops boş kalabilir
  "conflicts": ["Salı 19:00 mevcut 'Diş hekimi' ile çakışıyor"]
}
```

İstemci her `op`'u var olan modele eşler (`Task`, `Repeat`, `Habit`,
`SpecialKind`). Model veritabanına hiç dokunmaz.

### Ad: Modele giden bağlam küçük ve anonim

Bugünün tarihi, saat dilimi, kullanıcının kategori adları ve **bu haftanın
dolu aralıkları** (başlıksız, yalnız `gün + başlangıç–bitiş`). Çakışma
bulmak için bu yeter. Görsel sunucuda saklanmaz, istek bitince atılır.

### Ae: Model

Varsayılan **Claude Opus 5.5** (`claude-opus-5-5`, $4 / $20 milyon jeton),
`effort: low`, sunucu tarafı yedek (`fallbacks: "default"`) açık.
Kaba maliyet: bir anlatım ya da bir ekran görüntüsü ≈ 4–6 bin girdi + 1–2
bin çıktı jetonu → **istek başına ~3–6 sent**. Daha ucuz bir model (ör.
Haiku 5.5, ~50 kat ucuz) S3'te senin kararın; bunu ölçmek için §5'teki
deneme seti kullanılır.

---

## 3. Arayüz

- **Ad:** **Asistan** (tek kelime). Kenar çubuğunda ✦ ikonu, telefonda
  alt çubukta "+" düğmesine uzun basınca.
- **Giriş:** tek bir alt sheet: metin kutusu, 📎 görsel ekle (galeri /
  kamera / pano), örnek cümleler (boşken). Mikrofon ilk sürümde yok; telefon
  klavyesinin kendi dikte tuşu zaten çalışıyor.
- **Bekleme:** sheet kapanmaz, iskelet bloklar haftada belirir (Taste T6).
- **Sonuç:** haftaya geçilir, taslak hayalet olarak üstte. Alt şeritte
  "12 iş · 2 çakışma · Hepsini ekle". Çakışan bloklar kırmızı kenarlı.
- **Düzeltme:** şerit aynı zamanda sohbet kutusu: *"spor 20'de olsun"*,
  *"pazartesiyi boş bırak"*. Her mesaj taslağı yeniden üretir (A3).
- **Kalem modunda:** sheet'teki metin kutusu el yazısı alır (Kalem K4
  inince kendiliğinden).

---

## 4. Dilimler

| Dilim | Ne | Kabul |
|---|---|---|
| **A0** Kanıt | Edge Function + şema, istemcisiz. 20 Türkçe örnekle (10 anlatım, 10 ekran görüntüsü: ders programı, vardiya, Excel, el yazısı ajanda fotoğrafı) dene. | Deneme sonuçları bu belgeye yazılır; doğru alan oranı ölçülür |
| **A1** Taslak katmanı | `DraftLayer`: hayalet blok, ✓/✕, "Hepsini ekle", çakışma işareti. **Kalem K2 ile ortak.** | Onay akışı widget testli; onaysız görev oluşmaz testi |
| **A2** Metinden program | Sheet + işlem → model eşlemesi (`op` → `Task`/`Habit`/özel gün/havuz) | Eşleme saf Dart, birim testli (tekrar, gece yarısı, hafta sonu) |
| **A3** Görselden program | Görsel ekleme (galeri, kamera, pano, Windows'ta yapıştır), küçültme (uzun kenar ≤ 1568 px) | Deneme setindeki görsellerle |
| **A4** Düzeltme sohbeti | Taslak üzerinde çok turlu düzeltme | |
| **A5** Kota ve hesap | Migration **09** `assistant_usage` (kullanıcı, gün, istek, jeton). Ücretsiz kota + "Pro" kapısı | RLS testi; kota bitince açık mesaj |
| **A6** Var olan planı değiştirmek | "Bu hafta her şeyi 1 saat ileri al", "cuma öğleden sonrayı boşalt": taşıma ve havuza gönderme işlemleri, geri al ile | Silme işlemi şemada **yok** |

---

## 5. Ürün tarafı (pazar için)

- **İlk açılış:** Karşılama sonrası "Haftanı anlat" adımı. Boş takvim yerine
  dolu bir taslak. Satış argümanı bu.
- **Gizlilik:** KVKK metni: görseller saklanmaz, metin yalnız işlenir,
  model sağlayıcısı adı açıkça yazılır.
- **Fiyat:** kota başına maliyet A0'da ölçülmeden fiyat konmaz.
- **Dağıtım:** pazar ürünü olmak, bugünkü "zip + yandan APK" kararını
  sorgular. Play'e çıkış ayrı bir karardır (imza, gizlilik formu,
  `applicationId` zaten uyumlu). Bu plan onu beklemez; asistan her iki
  dağıtımda da çalışır.

---

## 6. Sorular

- **S1** Taslak kuralı (Aa) uygun mu? Yoksa güvenilir bir kullanıcı için
  "doğrudan ekle" ayarı da olsun mu?
- **S2** İlk sürümde neler: yalnız **yeni** program kurmak (A0–A5) mı,
  var olanı değiştirmek de (A6) mi?
- **S3** Model: Opus 5.5 (en iyi doğruluk, ~5 sent) mi, A0'da Haiku 5.5 ile
  karşılaştırıp maliyete göre mi seçelim?
- **S4** Kota: ücretsiz kullanıcıya ayda kaç istek? (Sen ve ekip için sınırsız.)
- **S5** Anthropic API anahtarı: hesabın var mı, yoksa kurulum adımı da plana
  girsin mi?

## 7. Kapsam dışı (şimdilik)

Sesli giriş, PDF yükleme, Google Takvim'den içe aktarma, asistanın kendi
kendine öneri vermesi (bildirim), ekip üyelerine görev dağıtma.

---

## 8. API'siz sürüm (26 Aralık 2026)

Sunucu, anahtar ve kota yok; dil modelini kullanıcının kendi sohbeti çalıştırır.

1. **Komut:** Kenar çubuğunda ✦ Asistan. Kullanıcı isteğini yazar, "Komutu
   kopyala" biçimi, kuralları, kategori adlarını ve 7 günün dolu aralıklarını
   (başlıksız, §Ad) ekler. Görsel sohbette eklenir.
2. **Cevap:** JSON panodan ya da elle yapıştırılır. Çevresindeki cümle ve kod
   çiti sorun değil. Okunamayan kayıt nedeniyle birlikte listelenir.
3. **Taslak:** Liste + haftada hayalet bloklar + haftanın altında şerit. Seçim
   listede kutuyla yapılır; hayalete dokunmak listeyi açar.
4. **Onay:** Seçililer eklenir, tek "Geri al" hepsini kaldırıp taslağı geri açar.

**§2 ve §4'ten farkları**

- Çakışmayı model değil Dizge hesaplar (28 gün ileri, aralar ve öteki
  taslaklar dahil). Zaten var olan kayıt seçimsiz gelir.
- `habit` alanı `perDay` değil `perWeek`: alışkanlık modeli haftalık.
- Gece yarısını aşan iş iki parça yazılır; takvimde iş günün dışına taşamıyor.
- Günü belli olmayan iş havuza düşer.
- Düzeltme sohbette yapılır; yeni cevap taslağın yerine geçer (A4 karşılığı).
- Taslak yalnız bellekte: uygulama kapanınca ya da hesap değişince düşer.

Kod: `core/assistant.dart` (saf okuma + çakışma), `core/assistant_controller.dart`,
`widgets/assistant_sheet.dart`, `widgets/assistant_draft_tile.dart`.
A2 inerse aynı okuyucu ve taslak katmanı kullanılır.
