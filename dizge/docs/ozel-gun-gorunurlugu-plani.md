# Özel Gün Görünürlüğü Planı

**Durum:** ✅ indi (9 Ekim) — kapsam kullanıcı kararıyla yalnız sütun tonuna indi (§4)
**Tarih:** 9 Ekim 2026
**Önceki:** `ozel-gunler-ve-etiketler-plani.md` (G2 özel gün, G3 hazır bayramlar)
**Önkoşul:** yok — yalnız istemci, sunucuda göç yok.

---

## 1. İstenen

"Doğum günleri ve milli bayramlar haftalık ve aylık görünümde pek belli
olmuyor." (kullanıcı, 9 Ekim)

## 2. Bugün ne var (koddan doğrulandı)

| Görünüm | Bugün | Sorun |
|---|---|---|
| Haftalık | `day_headers.dart:249` — tarihin yanında **tek bir `I.xs` simge**, adı yalnız ipucunda (fareyle üstüne gelince) | Telefonda ipucu yok; simge küçük, başlıktaki ⚑ ve sayılarla karışıyor. Aynı gün iki işaret varsa ikincisi hiç görünmüyor. |
| Aylık | `monthly_view_screen.dart` `dayMarksOn`'u **hiç çağırmıyor** | Bayram da doğum günü de aylık görünümde yok. |
| Yıllık | Gün sayısı işaret renginde ve kalın | Yeterli, dokunulmuyor. |
| Günlük | `SpecialDayStrip` şeridi | Yeterli; aşağıdaki şeridin örneği. |

Ayrıca: pasta simgesi yalnız **doğum yılı girilmişse** çıkıyor
(`special_days.dart`). Yılı girilmemiş doğum günleri ★ ile görünüyor, bayramdan
ve yıldönümünden ayırt edilmiyor.

## 3. Dilimler

### O1 — Haftalık: başlıkta ad şeridi
- Gün başlığının altına, işaret rengiyle hafif dolgulu tek satırlık bir şerit:
  simge + ad (`Cemre'nin doğum günü`), sığmazsa `…`; birden fazla işaret varsa
  `+1`.
- Sütunun zemini işaret renginin çok açık tonuyla (≈ %6) boyanır: gün,
  ızgaranın tamamında "özel" okunur. Bayram kırmızı, doğum günü kendi rengi.
- Şeride dokununca: özel günse düzenleyici açılır, bayramsa adlar listelenir
  (telefonda ipucunun yerini tutar).
- Sütun daralınca (7 gün, telefon) şerit yalnız simgeye iner ama zemin kalır.

### O2 — Aylık: hücrede işaret satırı
- Hücrenin en üstünde, işlerden önce: simge + ad, işaret renginde dolgulu
  (işlerin satırıyla aynı yükseklik, ayırt etmek için hap biçiminde).
- Gün sayısı işaret renginde ve kalın (yıllık görünümdeki gibi).
- Sıkışık hücrede (telefon) yalnız sayının yanında simge.

### O3 — Doğum günü simgesi yıla bağlı olmasın
Seçenekler (karar K1):
- **a)** Özel güne `tur` alanı: doğum günü / yıldönümü / diğer. Düzenleyicide
  üç seçenek; payload'a `specialKind` yazılır, göç gerekmez. Eski kayıtlar
  `diğer`, doğum yılı olanlar `doğum günü` sayılır.
- **b)** Başlıkta "doğum günü" geçiyorsa pasta. Kod küçük ama kuralı gizli.

## 4. Kararlar (9 Ekim, kullanıcı)

- **Yalnız sütun tonu.** O1'in şeridi, O2 (aylık) ve O3 (simge türü)
  yapılmıyor: "günün sütunu renklensin, başka bir şeye gerek yok."
- **Üç renk:** milli bayram kırmızı (`kHolidayColor`), diğer resmî tatiller
  — yılbaşı, 1 Mayıs, 15 Temmuz, dini bayramlar — kehribar
  (`kOfficialHolidayColor`), kullanıcının özel günleri gül
  (`kPersonalDayColor`). Milli olanlar `kNationalHolidays`'te: 23 Nisan,
  19 Mayıs, 30 Ağustos, 29 Ekim.
- Aynı güne iki tür düşerse öncelik milli > resmî > özel gün (`dayTintOf`).
- Ton hem başlık hücresinde hem ızgarada aynı (`kDayTintAlpha` = %10).

## 5. Test

- Haftalık ve aylık görünümde bayram ve özel gün adı ekranda (ipucu değil).
- Aynı gün iki işaret: ikisi de erişilebilir (`+1`, dokununca liste).
- Telefon genişliğinde taşma yok (mevcut düzen testlerine eklenir).
- Pasta simgesi: yılı olmayan doğum günü (K1'e göre).

---

## 6. O4 — Özel günün türü (9 Ekim, kullanıcı onayladı)

"Özel gün yerinde 3'lüyü alt alta ekleme olabilir, tek buton üçe bölünür."

- Düzenleyicinin **Tür** satırında "Özel Gün" kutusu alt alta üç ince düğmeye
  bölünür: **Doğum günü · Milli bayram · Resmî tatil**. Kutunun yüksekliği
  ötekilerle aynı kalır.
- Model: `SpecialKind` (`birthday`, `national`, `official`), payload anahtarı
  `specialKind`. Anahtar yoksa (eski kayıtlar, bugün eklenen doğum günleri)
  `birthday` — bugünkü gül rengi değişmez. Göç gerekmez.
- Haftalık sütun tonu türü izler: milli kırmızı, resmî kehribar, doğum günü
  gül — hazır bayramlarla aynı üç renk. Böylece başka ülkenin bayramı da
  kendi rengiyle eklenebilir.
- Simge türü izler: doğum günü pasta (yıl girilmese de), milli bayram bayrak,
  resmî tatil takvim. Doğum yılı satırı yalnız doğum gününde görünür.

## 7. Bütün görünümlerde ton (9 Ekim, kullanıcı)

"Rengi niye tüm ekranlarda yapmıyorsun… aylıkta da değişsin."

- Aylık: hücre zemini tona çalar (seçili gün yine baskın).
- Günlük: bütün sayfa zemini o günün tonunda.
- Yıllık: gün kutusu tonlu (küçük kutuda iki kat koyu).
- Ton %10'dan %14'e çıktı: koyu temada fark edilmiyordu.
- Sürüm numarası değişmedi (1.3.2), kullanıcı henüz indirmemişti.
