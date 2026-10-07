# Özel Günler ve Etiketler Planı

**Durum:** Tamamlandı, 1.1.0+2 olarak yayında (7 Ekim)
**Tarih:** 7 Ekim 2026
**Önceki:** `web-surumu-plani.md`, `beni-hatirla-plani.md` (tamamlandı)

---

## 1. Amaç

1. **Etiketler:** Hazır kategoriler hiç kaybolmasın. Kullanıcının kendi
   etiketleri hazırların yanında dursun; özel etiketler yeniden
   adlandırılıp renklendirilebilsin ve silinebilsin.
2. **Özel günler:** Milli bayramlar, dini bayramlar, doğum günleri,
   yıldönümleri takvimde görünsün. İster ayrı bir gün işareti olarak
   (bağımsız), ister bir iş olarak (dahil).
3. **Web:** W1/W5'te kalan son adımlar.

---

## 2. Bugünkü durum (koddan doğrulandı)

| Konu | Durum |
|---|---|
| Hazırların kaybolması | **Hata.** `app_store.dart:942` ve `:984` sunucudan gelen kategori listesini **olduğu gibi** yerine koyuyor. Hazırlar sunucuya hiç yazılmamışsa (yalnız `addCategory` yazıyor), sunucuda yalnız özel etiket var, liste ona iniyor, hazırlar gidiyor. "Özel açınca eskiler gitti" bu |
| Özel etiket ekleme | Var: iş düzenleyicide "+ Özel" (`task_editor_sheet.dart:755`) |
| Ad/renk değiştirme | Var: Hesap → Görünüm → Kategoriler (`appearance_section.dart:211`). Hazır ile özel ayrımı yok |
| Etiket silme | **Yok** |
| Yıllık tekrar | **Yok.** `RepeatType`: once, daily, weekly, monthly (`task.dart:82`) |
| Bayram / doğum günü | **Yok** |
| İşlerin kategorisi | İş, kategori adını ve rengini **kendisi** taşıyor (`categoryName`, `color`). Etiket listeden kalksa da iş adını ve rengini korur |

---

## 3. Dilimler

### E1: Hazırlar her zaman listede (hata düzeltmesi)
- `mergeWithPresets(gelen)` yardımcısı: önce yedi hazır (sunucuda ad/renk
  değişikliği varsa o uygulanır), ardından gelen sıradaki özel etiketler.
- `applyIncremental` ve `loadJson` bunu kullanır.
- Kaybolan hazırlar ilk açılışta kendiliğinden geri gelir. Özeller sunucuda
  duruyor, onlar da kalır.
- **Test:** sunucu yalnız `[{name:'Spor'}]` döndürünce liste 7 hazır + Spor.

### E2: Özel etiket silme ve düzenleme (veri)
- `TaskCategory.isPreset` (adı hazır listesinde mi).
- `AppStore.removeCategory(name)`: yalnız özelde çalışır, hazırda hiçbir
  şey yapmaz. Listeden çıkarır, `replace_categories` ile sunucuya gider.
- O etiketi kullanan **işlere dokunulmaz** (adları ve renkleri kendilerinde).
  Raporlarda da aynı adla görünmeye devam ederler.
- Hazır etiket: ad ve renk değişir (bugünkü gibi), **silinmez**, "Varsayılana
  dön" eklenir.
- **Test:** hazır silinmiyor, özel siliniyor, işi duruyor.

### E3: Etiket arayüzü
İş düzenleyicide Kategori satırı:

```
Kategori                                   [Sosyal]
  Hazır  ● Kalıcı ● Günlük ● Haftalık ● Önemli ● Hobi ● Sosyal ● Diğer
  ─────────────────────────────────────────
  Özel   ● Spor ● Okul ● İş          [+ Ekle]
```
- Özel bir etikete **uzun basınca** (masaüstünde sağ tık): Düzenle / Sil.
- Hesap → Görünüm → Kategoriler sayfası iki bölüm: **Hazır** (kilit simgesi,
  düzenle, varsayılana dön) ve **Özel** (düzenle, sil, + Ekle).
- Sil'de onay: "Spor silinsin mi? Bu etiketli 12 iş adını ve rengini korur."
- **Test:** widget testi, ekle → listede, sil → listeden kalktı.

### G1: Yıllık tekrar (dahil yolu)
- `RepeatType.yearly`: tarihi her yıl aynı gün ve ay. 29 Şubat, artık
  olmayan yıllarda 28 Şubat'ta görünür.
- Düzenleyicide tekrar seçeneklerine "Yıllık" eklenir. Özet: "Her yıl 14 Mart".
- Sunucu göçü gerekmez (tekrar `payload` içinde). Eski sürümdeki cihaz
  bilmediği türü "tek günlük" okur, işi yalnız ilk tarihte gösterir, bozulmaz.
- **Test:** `occursOn`, 29 Şubat, `until`.

### G2: Özel gün (bağımsız yolu)
- İş düzenleyicide **"Gün"** anahtarı (K2). Açılınca iş bir özel gün olur:
  saatsiz, yıllık, tamamlanma kutusu yok, yapılacaklar listesine, havuza,
  "Günü kurtar"a ve raporlara girmez.
- Gün, hafta ve yıl görünümünde günün başlığında küçük bir şerit:
  `🎂 Ayşe'nin doğum günü` · `🇹🇷 Cumhuriyet Bayramı`.
- Doğum yılı girilmişse "Ayşe 30 yaşında" yazar.
- Hatırlatma varsayılan **kapalı**; istenirse bir gün önce (mevcut hatırlatma
  altyapısı, webde yok).
- Veri: iş kaydı + `special: true`. Göç yok.

### G3: Hazır milli ve dini bayramlar
- Sabit tarihliler kodda: 1 Ocak, 23 Nisan, 1 Mayıs, 19 Mayıs, 15 Temmuz,
  30 Ağustos, 29 Ekim.
- Ramazan ve Kurban Bayramı her yıl kayıyor: 2026–2035 tarihleri elle
  yazılmış bir tabloda (Diyanet takvimi). Tablo bitince eklenmesi gerekir.
- Kayıt olarak saklanmaz, hesaplanır. Ayar: Hesap → Görünüm → **"Bayramlar"**
  anahtarı (varsayılan açık). Tek tek gizlenebilir.
- **Test:** 29 Ekim 2026 ve Ramazan Bayramı 2027 doğru günde.

### W: Web'de kalanlar
- ⏳ **Sende:** Supabase panelinde Authentication → URL Configuration'a
  `https://dizge.vercel.app/**` eklenmesi. Bu olmadan Google girişi webde
  ana sayfaya değil yerel adrese döner.
- Ardından canlı adreste W1 listesi: e-posta girişi, Google girişi, yenileme,
  Beni hatırla, gizli sekme. Tarayıcıdan ben yürütebilirim, giriş adımını sen
  yaparsın.
- Çalışma alanındaki 11 dosyalık değişiklik yalnız biçimlendirme
  (`dart format`). Ayrı bir "biçim" işlemesi olarak işlenir.
- Bitince `surum_cikar.ps1 -Target web -Yayinla` ile E ve G de yayına çıkar.

---

## 4. Açık kararlar

| # | Soru | Seçenekler | Öneri |
|---|---|---|---|
| K1 | Özel etiket silinince o etiketli işler? | — | ✅ **A: dokunma, ad/renk kalır** (7 Ekim) |
| K2 | Özel gün nasıl girilir? | — | ✅ Aynı düzenleyici, **Tür** satırında üçüncü seçenek: Tek Günlük · Rutin · **Özel Gün** (7 Ekim) |
| K3 | Hazır bayramlar varsayılan açık mı? | — | ✅ **Açık** (7 Ekim) |
| K4 | Arife günü gösterilsin mi? | — | ✅ **Evet**, bayramın parçası olarak: "Ramazan Bayramı · Arife" (7 Ekim) |

**K2 önerisi:** Özel gün görev gibi aynı "+" düğmesinden, aynı düzenleyiciyle
girilir. Düzenleyicinin en üstünde `[ İş | Gün ]` seçici var. "Gün" seçilince
saat, süre, efor, sabit, son gün satırları gizlenir; yalnız **ad, tarih,
etiket, doğum yılı (isteğe bağlı), hatırlatma** kalır. Tekrar kendiliğinden
yıllık olur. Ayrıca Yıllık görünümde bir güne uzun basınca doğrudan "Gün"
seçili açılır.

---

## 5. Sıra

E1 → E2 → E3 → G1 → G2 → G3 → W. E1 tek başına acil (veri kaybı gibi
görünüyor), ilk o çıkar ve yayına gider.

---

## 6. İlerleme (7 Ekim)

- ✅ E1–E2 (`35a8653`): hazırlar birleştirilerek yükleniyor, `removeCategory`.
- ✅ E3 (`b898b89`): seçicide Hazır/Özel, uzun bas/sağ tık ile düzenle-sil,
  "Varsayılana dön". Yeniden adlandırma artık işlerin üstünde de görünüyor
  (`categoryLabel` kullanıcının adını okuyor).
- ✅ G1 (`52581eb`): "Her Yıl" tekrarı.
- ✅ G2–G3: Tür satırında "Özel Gün", doğum yılı, gün/hafta/yıl
  görünümünde işaretler, Hesap → Görünüm → "Bayramlar" anahtarı. Bayram
  tarihleri Diyanet'in 2026–2035 listelerinden.
- ✅ G2b–G3b: özel gün hatırlatması (yok / o gün 09:00 / bir gün önce
  20:00), bayramlar tek tek açılıp kapanıyor, Yıllık görünümde güne uzun
  basınca özel gün ekleniyor.
- ✅ 1.1.0+2 yayında: web, `indir/dizge.apk`, `indir/dizge-windows.zip`
  (bkz. `surum-sistemi.md`).
