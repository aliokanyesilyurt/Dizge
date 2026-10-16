# Yenilikler Planı

**Durum:** Y1–Y3 indi (16 Ekim 2026); "Planlandı" ve tür etiketleri var

Hesap → Sürüm bölümünde bugüne kadar çıkan her sürümün neler getirdiği
düzenli bir liste olarak görünsün. Ayrıca henüz sürüme girmemiş ve sırada
bekleyen işler de görünsün: neyin eklendiği, neyin eklenmediği tek yerden
okunsun.

## 1. Ad

Satırın adı **"Yenilikler"**, tek kelime ([[adlandirma-tek-kisa-kelime]]).

## 2. Nerede, nasıl

- Hesap → Sürüm → `ReleaseCard`'ın altına bir satır: **Yenilikler**. Alt
  satırında "1.3.6 · 11 Ekim" gibi en son sürüm yazar.
- Satıra dokununca tam sayfa açılır (telefonda geri tuşu kapatır). En yeni
  sürüm en üstte durur, her sürüm bir başlık taşır:
  `1.3.6 · 11 Ekim 2026` ve sağında küçük bir etiket. Etiket bu cihazdaki
  sürümde "Bu cihazda", daha yeni bir sürümde "Yeni" olur.
- Başlığın altında madde madde ne geldiği yazar. Her maddenin önünde tür
  etiketi var: **Yeni** (özellik), **İyi** (iyileştirme), **Onarım**
  (hata düzeltme).
- En üstte **Sırada** kümesi durur. İçinde bitmiş ama henüz sürüme girmemiş
  işler ("Sonraki sürümde") ile planı yazılmış ama yapılmamış işler
  ("Planlandı") var. "Eklemediklerimiz" bunlar.
- Eski sürümler kapalı başlar (yalnız başlık görünür, dokununca açılır). En
  yeni iki sürüm ve "Sırada" açık başlar.
- Açılır pencere ya da bildirim yok ([[gizle-silme]]: bildirim varsayılan
  değil). Güncellemeden sonra satırın yanında yalnız küçük bir nokta çıkar;
  sayfa bir kez açılınca kaybolur.

## 3. Veri

- `lib/core/release_notes.dart`: `const` bir liste, internet gerekmez. Bir
  kayıt şöyle görünür:
  `ReleaseNote(version: '1.3.6', build: 10, date: DateTime(2026,10,11), items: [Note.added('…'), …])`.
- "Sırada" aynı dosyada ayrı bir liste.
- **Düzen bekçisi:** `surum_cikar.ps1` sürüm çıkarırken listenin en üstünde
  yeni numaranın kaydı yoksa durur ve "Yenilikler'e bu sürümün notunu yaz"
  der. Bir test de listenin yapı numarasına göre sıralı olduğunu ve
  numaraların tekrar etmediğini denetler. Böylece notsuz sürüm çıkmaz.
- Görüldü noktası için son açılan yapı numarası yerel ayarda tutulur
  (`settings.notesSeen`).

## 4. İçerik taslağı (git geçmişinden)

**Sırada · Sonraki sürümde**
- Yeni: İşi böl. Bir işi araya bölebiliyorsun, uzun bas → İşi böl.
- Yeni: Hedefler. Sıralı adımlar programa yazıldıkça dolan büyük görev.
- Yeni: Ekipler. Grup içinde ekipler, ekibe iş önerme, işi ekibe bağlama.
- Yeni: 16 hazır renk ve ortak renk seçici. İşe, kategoriye, alışkanlığa,
  rozete ve gruba özel renk verilebiliyor.
- İyi: Telefonda kaydırarak gezinme: menü kenardan, sekmeler sırayla.
- İyi: Geri tuşu önce önceki sekmeye döner, ikinci basışta çıkmayı sorar.
- İyi: Menü çekmecesi kenar çubuğu genişliğinde.
- Onarım: Hızlı eklemede "Alışkanlık yap" işi de o güne yazıyor.
- Onarım: Kopyalanan iş alışkanlık yapılabiliyor. İçe aktarma sırası düzeldi.

**Sırada · Planlandı**: kalem modu (ekip), asistan, Taste'in kalan
maddeleri, alışkanlık H4–H6 (gün seçimi, şeritten sürükleme, havuza ekle).

**1.3.6 · 11 Ekim**: İyi: iş tamamlanınca aynı adlı alışkanlık da işaretlenir.

**1.3.5 · 11 Ekim**: Yeni: alışkanlık güne ve saate eklenebiliyor. İyi:
yıllıkta üç iş noktası, aylıkta ton, yukarı itince ayrıntılar.

**1.3.4 · 11 Ekim**
- Yeni görünüm: Geist yazı tipi, Phosphor simgeler, sert köşeler, düz
  listeler, iskelet yükleme.
- Rutin kutusu ikiye bölündü, sık eklenen işe alışkanlık önerisi geliyor.
- Webde "Beni hatırla" Google girişinde de var; işaretliyse 30 gün hatırlar.
- Özel gün tonu bütün görünümlerde.

1.3.3 numarası atlandı, çünkü o derleme yarıda kaldı.

**1.3.2 · 9 Ekim**: Yeni: özel günün türü (doğum günü, milli bayram, resmî tatil).

**1.3.1 · 9 Ekim**: Yeni: özel gün sütunu türüne göre renkleniyor.

**1.3.0 · 9 Ekim**: Yeni: ekip özellikleri.
- Üyenin haftası; işler Gizli, Başlık ya da Açık görünür.
- Ortak boş saatler.
- Göreve öneri ve onay.

**1.2.0 · 7 Ekim**
- Hesap → Sürüm: bu sürüm, yayındaki sürüm, APK ve Windows indirme.
- APK yayın anahtarıyla imzalı. Bu sürüme geçerken bir kez silip kurmak
  gerekiyor.

**1.1.0 · 7 Ekim**
- Sürüm sistemi ve güncelleme uyarısı; indirme sayfası.
- Yıllık tekrar ve özel günler (doğum günü, yıldönümü, bayramlar).
- Kategoriler: Hazır ve Özel kümeleri, düzenleme ve silme.

**1.0 · Ağustos–Eylül** (sürüm sistemi öncesi, tek özet)
- Haftalık ızgara, havuz, Günü Kurtar.
- Alışkanlık şeridi ve enerji.
- Hesap ve eşitleme; gruplar, davet ve Google girişi.
- Ajanda modu ve el yazısı tanıma (Windows ve Android).
- Bildirimler, son gün, saat penceresi, gün içinde tekrar.
- Telefon düzeni ve web sürümü.

Metinler sürüm sırasında kısaltılıp sadeleştirilebilir; teknik ad (E1, M2,
göç) kullanıcıya gösterilmez.

## 5. Adımlar

| Adım | İş |
|---|---|
| Y1 | `release_notes.dart` + içerik + sıralama testi |
| Y2 | Yenilikler sayfası + Hesap'taki satır + görüldü noktası; widget testi |
| Y3 | `surum_cikar.ps1` bekçisi; `surum-sistemi.md`'ye "notu yaz" adımı |

## Açık sorular

1. "Sırada · Planlandı" görünsün mü, yoksa yalnız "Sonraki sürümde" mi kalsın?
2. Tür etiketleri (Yeni / İyi / Onarım) olsun mu, düz madde mi?
