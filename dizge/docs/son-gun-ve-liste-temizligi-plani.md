# Son Gün ve Liste Temizliği Planı

**Durum:** **tamamlandı** — T1–T5 indi (27 Eylül 2026)
**Tarih:** 27 Eylül 2026
**Önceki:** `havuz-ve-surukleme-plani.md` (tamamlandı)

---

## 1. Amaç

1. Listeler geçmiş haftalarda bitmiş işlerle dolmasın. **Veri silinmez**:
   bir yıllık geçmiş raporlarda ve takvimde durur, yalnız listede gizlenir.
2. Havuzdaki iş, takvime konmadan da "yaptım" diye kapatılabilsin.
3. İşlere "en geç şu gün" yazılabilsin ve bu, bütün ekranlarda görünsün.

**Kararlar (27 Eylül, kullanıcıyla):**

| Soru | Karar |
|---|---|
| Otomatik silme | **Yok.** Silmek değil gizlemek: listede yalnız bu haftanın bitenleri |
| Havuzda "Yaptım" | Eklenir |
| Son gün biçimi | Yalnız gün (saat yok) |
| Son gün bildirimi | **Yok** — yalnız ekranda rozet ve işaret |
| Otomatik dağıtma önerisi | Yok |

---

## 2. Mevcut Durum (doğrulanmış)

| Ne | Nerede | Durum |
|---|---|---|
| Yapılacaklar listesi | `todos_screen.dart` ← `todosProvider` | Tek günlük **bütün** işler, bitenler dahil, sonsuza dek |
| Havuz satırı | `pool_screen.dart`, `pool_panel.dart` | Onay kutusu yok (bilinçli: "önce takvime dönsün") |
| İş kaydı | `models/task.dart` `toJson` | Sunucuda `payload jsonb` — **yeni alan göç istemiyor** (`inPool` gibi) |
| Raporlar | `services/productivity_report.dart` | En fazla 90 gün; gizleme onları etkilemez |

---

## 3. Kararlar

### S1 — Liste temizliği bir filtre, silme değil

`todosProvider` şu işleri **göstermez**: biten (`isDoneOn(date)`) ve günü bu
haftanın pazartesisinden önce olan tek günlük iş.

* Bitmemiş eski iş **görünmeye devam eder** — o gecikmiş bir iş, saklanırsa
  unutulur.
* Alt başlık gizleneni söyler: *"4 açık · bu hafta 3 bitti"*. Sessizce
  kaybolan satır "silindi mi?" korkusu yaratır.
* Takvim, yıllık görünüm, raporlar hiç değişmez.

### S2 — Havuzda "Yaptım" işi bugüne yazıp kapatır

Havuzdaki iş "yapıldı" diye işaretlenince havuzdan çıkar, **bugüne saatsiz**
iner ve bugün için tamamlanmış sayılır. Böylece:

* Havuzda hiçbir zaman biten iş birikmez (S1'e gerek kalmaz).
* "Ne zaman yaptım" bilgisi doğru güne düşer; raporlar sayar.
* Geri alma: havuza geri döner, tamamlanma kalkar.

Nereye gelir: panel kartı (sağ tık menüsü + kartta küçük daire), havuz
ekranının satırı (onay kutusu). Telefon şeridinde uzun basma sürüklemeye
ayrıldığı için şerit karta dokununca açılan düzenleyiciden gider.

### S3 — Son gün: `DateTime? dueDate`, yalnız tek günlük işte

* Model: `DateTime? dueDate` (gün hassasiyetinde). JSON'da `dueDate` anahtarı;
  yoksa null — eski kayıtlar bedelsiz açılır. `copy()` taşır, `duplicateTo()`
  **taşımaz** (kopya yeni bir iş, eskinin son günü onu bağlamaz).
* Rutinde yok: "her salı tekrar eden işin son günü" tanımsız. Düzenleyici
  rutin seçiliyken alanı gizler.
* Durum üç kademe (saf fonksiyon, `Task.dueState(today)`):
  * **yok** — son gün yok ya da iş bitti
  * **yakın** — bugün ya da yarın → vurgu rengi
  * **geçti** — bugünden önce, iş bitmemiş → tehlike rengi

### S4 — Son gün her ekranda görünür

| Ekran | Nasıl |
|---|---|
| Hızlı ekleme | "Son gün" hapı (tarih seçici) |
| Düzenleyici | "Son gün" satırı, temizlenebilir |
| Haftalık blok + saatsiz çip | ⚑ işareti; geçtiyse kırmızı |
| Haftalık gün başlığı | O gün son günü olan açık iş sayısı kadar ⚑ rozeti, ipucunda adları |
| Aylık hücre | O gün son günü olan açık işler ⚑ satırı olarak — **iş başka günde ya da havuzda olsa bile** |
| Havuz kartı / şerit / havuz ekranı | "3 Eki'ye kadar" · geçtiyse kırmızı |
| Yapılacaklar | Satırın sağında son gün |
| Gün görünümü kartı | ⚑ + tarih |

Aylık hücredeki ⚑ satırı asıl kazanç: havuzdaki işin günü yok ama son günü
var — takvimde **görünmesinin tek yolu** bu.

---

## 4. Dilimler

Her dilim sonunda: `flutter analyze` temiz, testler yeşil, commit.

### T1 — Liste temizliği (S1) · küçük
* `todosProvider` filtresi + alt başlık metni.
* Testler: geçen haftanın biteni yok, geçen haftanın açığı var, bu haftanın
  biteni var; raporlar değişmedi.

### T2 — Havuzda "Yaptım" (S2)
* `AppStore.completeFromPool(task)` + geri alma.
* Panel kartı ve havuz ekranı satırı.
* Testler: havuzdan çıkar, bugün tamamlanmış, saatsiz; geri alma havuza döndürür.

### T3 — Son gün modeli (S3)
* `dueDate`, JSON, `copy`, `dueState`.
* Testler: gidiş-dönüş, eski kayıt, üç durum, rutinde yok sayılma.

### T4 — Son gün girişi
* Hızlı ekleme hapı, düzenleyici satırı.
* Testler: seçilen gün kaydediliyor, temizlenebiliyor, rutinde alan yok.

### T5 — Son gün gösterimi (S4)
* Ortak `DueBadge` (⚑ + metin + renk) — bütün ekranlar aynısını kullanır.
* Haftalık blok/çip/başlık, aylık hücre satırı, havuz, listeler, gün görünümü.
* Testler: geçen son gün kırmızı, aylık hücrede havuzdaki işin ⚑ satırı.

**Sıra:** T1 → T2 → T3 → T4 → T5. T1 ve T2 bağımsız ve küçük.

---

## 5. Kapsam Dışı

* Son gün bildirimi (karar: yok). Sonra istenirse `reminders.dart`'ın
  planına tek bir kaynak olarak eklenir.
* Son güne göre otomatik yeniden planlama.
* Veri silme / arşivleme.
