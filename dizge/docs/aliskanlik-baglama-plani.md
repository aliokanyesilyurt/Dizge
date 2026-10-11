# Alışkanlık Planı

**Durum:** H1, H2, H3 indi (11 Ekim 2026).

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
