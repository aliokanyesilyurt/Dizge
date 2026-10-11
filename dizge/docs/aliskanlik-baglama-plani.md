# Alışkanlık Bağlama Planı

**Durum:** onay bekliyor (11 Ekim 2026). Onaysız kodlama yok.

## Sorun

Alışkanlıklar (`Habit`) işlerden (`Task`) ayrı bir dünya. Kullanıcı "Kitap Okuma",
"Gitar Çalma" gibi alışkanlıklarını takvime **iş** olarak ekliyor; her ekleme yeni
bir iş, alışkanlık ekranı bunlardan habersiz. Sonuç: alışkanlık modu kullanılamıyor,
iki yerde ayrı ayrı tik atmak gerekiyor.

## Öneri: işi alışkanlığa bağla (tek kaynak, iki görünüm)

**H1. `Task.habitId` alanı.** İş bir alışkanlığa bağlanabilir. İş o gün
tamamlanınca alışkanlığın o günü de yapılmış sayılır; geri alınınca geri alınır.
Alışkanlık ekranında tik atılırsa o günkü bağlı iş de tamamlanır. Tek yazma
kapısı `AppStore.setTaskDone` / `setHabitDone`: biri ötekini çağırır, döngü
yok (yalnız değer değişirse yayılır).

**H2. Düzenleyicide "Alışkanlık" satırı.** Kategori satırının altında: "Yok" ya
da mevcut alışkanlıklardan biri, artı "Yeni alışkanlık olarak kaydet" (işin adı
ve rengiyle bir `Habit` açar, haftalık hedef rutinin gün sayısından gelir).

**H3. Tekrarlanan başlık önerisi.** Aynı başlık son 14 günde 3+ kez ayrı iş
olarak eklendiyse hızlı eklemede tek satırlık öneri: "Kitap Okuma'yı alışkanlık
yap?" Kabul edilirse eski işler de alışkanlığa bağlanır (geçmiş tikler
alışkanlığın geçmişine dolar). Reddedilirse o başlık için bir daha sorulmaz.

**H4. Senkron.** `habitId` iş JSON'una eklenir; sunucuda satırın `payload` JSON'u içinde
gezdiği için **migration gerekmez**. Eski istemci alanı yok sayar.

## Sorular

- **S1:** Bağlı iş silinirse alışkanlık kalsın mı? (Önerim: kalsın, bağ kopar.)
- **S2:** H3 önerisi istenir mi, yoksa yalnız H1+H2 yeterli mi?
