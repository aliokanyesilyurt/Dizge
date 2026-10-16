# Alışkanlık Planı

**Durum:** H1, H2, H3 indi (11 Ekim 2026). H4–H6 ve ortak yazı indi (16 Ekim 2026).

## Sorun

Alışkanlıklar (`Habit`) işlerden (`Task`) ayrı bir dünya. Kullanıcı "Kitap Okuma",
"Gitar Çalma" gibi alışkanlıklarını takvime **iş** olarak ekliyordu; alışkanlık
ekranı bunlardan habersizdi.

## Karar (kullanıcı, 11 Ekim)

Bağlı iş yerine: iş oluştururken **Rutin kutusu ikiye bölünür** — Rutin ve
Alışkanlık. Ayrıca sık eklenen iş için "alışkanlık yap" teşviki.

## H1 — Tür seçiminde Alışkanlık (indi)

Düzenleyicide yeni kayıtta Rutin kutusu `SplitChoice` ile ikiye bölünüyor.
Alışkanlık seçilince iş satırları gizlenir; yalnız "Hedef" (haftada 1–7, 7 = her
gün) ve kategori (renk) kalır. Kaydet `AppStore.addHabitFromHistory`'e gider:
aynı adlı işlerin tamamlandığı günler alışkanlığın geçmişine dolar, işler
takvimde yerinde kalır. Var olan bir işi düzenlerken seçenek yok (çevirmek
"işi sil mi, kopyala mı" sorusunu açardı).

## H2 — "Alışkanlık yap" önerisi (indi)

Hızlı eklemede yazılan başlık 3+ kez iş olarak eklenmişse ve o adda alışkanlık
yoksa tek satırlık öneri: "Bunu N kez ekledin. Alışkanlık yapalım mı?" Hedef son
dört haftadaki sıklıktan tahmin edilir. Kapatılırsa o sayfada bir daha çıkmaz.

## H3 — Bağlı iş (indi)

İş tamamlanınca aynı adlı alışkanlık o gün işaretlenir; tik kaldırılınca, o gün
aynı adlı başka bitmiş iş yoksa geri alınır. Bağ ad üzerinden (`habitId` yok),
migration gerekmez.

---

## İstek (kullanıcı, 11 Ekim akşam)

"Alışkanlık sayfasından haftanın hangi gününe ekleyeceğimi belli edebileyim.
Ya da üstteki çubuktan aşağı sürükleyerek haftaya yenisini ekleyeyim — aynı
etkinlik bozulmaz, üstünde ince '1/3' gibi tamamlanma yazar. Ya da havuza ekle:
haftada 4 dediysem o kadarı havuzda dursun."

Üçü de aynı soruya cevap: **haftalık hedefi takvimde yere nasıl koyarım.**
Hepsi aynı adlı `Task` üretir; H3'teki ad bağı sayesinde tik alışkanlığa akar,
yeni bağ alanı ya da migration gerekmez.

## H4 — Alışkanlık kartında gün seçimi

- Kartta (ve "Alışkanlık ekle" penceresinde) yedi gün düğmesi: Pt Sa Ça Pe Cu Ct Pa.
- Seçilen günler `Habit.weekdays` (`Set<int>`, boş = gün belirtilmemiş) olarak
  saklanır. JSON'a isteğe bağlı alan; eski kayıt boş okunur. Alışkanlık senkronda
  payload olarak gidiyor → migration yok (doğrulanacak).
- Gün seçilince takvime **haftalık rutin bir iş** yazılır: aynı ad, seçilen
  günler, saatsiz (istenirse saat). Rutin makinesi hazır; tekrar mantığı yeniden
  yazılmaz. Günler değişince o rutin güncellenir, hepsi kaldırılınca rutin
  gizlenir (silinmez — "gizle, silme").
- Seçilen gün sayısı hedefi aşarsa hedef ona çekilir (3 gün seçtim, hedef 2
  kalmasın).

## H5 — Üstteki şeritten haftaya sürükle

- `DailyHabitStrip` çipine uzun bas → sürükle → hafta ızgarasında bir güne/saate
  bırak = o gün o saate aynı adlı tek günlük iş. Havuzdan çekme sürüklemesinin
  hedef mantığı kullanılır.
- Kısa dokunuş eskisi gibi bugünü işaretler; sürükleme yalnız uzun basışta.
- Aynı alışkanlıktan haftaya birden çok iş konabilir; hiçbiri ötekini bozmaz.

## H6 — Havuza ekle

- Alışkanlık kartında "Havuza ekle" eylemi: hedef − bu hafta yapılan − bu hafta
  takvimde zaten duran kadar iş havuza düşer (haftada 4, 1 yapıldı, 1 takvimde →
  2 iş). Sıfırsa düğme pasif, "Bu haftalık yerleşti" der.
- Havuzdan günlere dağıtım zaten var (sürükle).

## Ortak: ince tamamlanma yazısı

- Bir alışkanlığa bağlı (aynı adlı) iş bloğunun köşesinde küçük, soluk
  `1/3` — o haftanın yapılan/hedef sayısı. Her gün hedefli (7) alışkanlıkta
  yazı yok; orada seri şeridi zaten anlatıyor.

## Sıra ve sorular

Önerilen sıra: ortak yazı → H6 (en küçük) → H5 → H4 (model alanı içeren tek iş).

Kararlar (16 Ekim, "yapmadıysak yap"):
1. Üçü birden — özgün istek buydu.
2. H4'te saat sorulmaz; rutin saatsiz yazılır, saat iş düzenleyiciden.

Uygulama notları:
- Gün seçici ortak parça: `WeekdayPicker` (rutin düzenleyicisi de onu kullanıyor).
- H5'te şeritten çıkan taslak `inPool` bayrağıyla geliyor; ızgara ve gün
  başlıkları onu havuz işi gibi kabul ediyor, depoda yoksa `placeHabitDraft`
  ilk kez yazıyor.
- H6 açığı: hedef − yapılan − bugünden sonra takvimde duran − havuzda bekleyen.
