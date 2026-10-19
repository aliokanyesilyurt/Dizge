# Alışkanlık düzeltmeleri (sürüm öncesi)

**Durum:** Kapandı (19 Ekim 2026). D1, D2 indi; D3 = sürüm 1.4.0+11 (numara özellik sürümü olduğu için 1.3.7 değil).

## Bulgular

Kullanıcı hataları kurulu **1.3.6**'da gördü. Şikâyetlerin çoğu ana dalda zaten
düzeltilmiş ama henüz yayınlanmamış (`kNextNotes`):

| Şikâyet | Ana dalda |
|---|---|
| Hızlı eklemede "Alışkanlık yap" işi takvime yazmıyor | Düzeldi (H3 sonrası, test var) |
| Şeritten sürükleyince takvime düşmüyor | 1.3.6'da yok; H5 ile geldi |
| Havuza ekle / gün seçimi | 1.3.6'da yok; H4 + H6 ile geldi |

36 alışkanlık testi ana dalda geçiyor. Ana dalda hâlâ duran gerçek eksikler aşağıda.

## D1 — Tür kutusu her yerde bölünsün

Bugün **Rutin | Alışkanlık** bölmesi yalnız yeni kayıtta ve kopyada çıkıyor. Var
olan bir iş düzenlenirken tek bir "Rutin" kutusu görünüyor.

- Var olan işte de `SplitChoice` gösterilir.
- Var olan işte Alışkanlık seçilirse aynı adlı alışkanlık açılır, geçmiş tikleri
  taşınır (`addHabitFromHistory`). İş takvimde yerinde kalır, silinmez
  ([[gizle-silme]]).
- İş rutinse rutin bozulmaz: tekrarı korunur, yalnız alışkanlık eklenir.
- Alışkanlık zaten varsa seçenek "Alışkanlık ✓" olarak işaretli görünür ve bir
  şey yapmaz.

## D2 — Şeritte tik takvimdeki işi de tiklesin

Bugün bağ tek yönlü: takvimde iş tiklenince alışkanlık işaretleniyor, ama
şeritten ya da ısı haritasından işaretleyince o günkü aynı adlı iş açık kalıyor.

- `toggleHabit` o gün aynı adla takvimde duran işi de aynı duruma getirir.
  Birden fazla iş varsa yalnız ilki tiklenir; tik kaldırılınca hepsi kalkar.
- Döngü olmaz: `_syncHabitWithTask` zaten eşitse bir şey yapmıyor.

## D3 — Sürüm 1.3.7

D1 ve D2 indikten sonra `kNextNotes` 1.3.7'ye taşınır. Windows zip ve APK
derlenir, kullanıcı yeni sürümde tekrar dener.

## Açık soru

"Tür her zaman açılmıyor": Tür satırı her düzenleyicide var, ama kapalı
başlıyor ve açmak için dokunmak gerekiyor. Hangi ekranda açılmadığı netleşince
D1'e eklenir.

## Uygulama notları (D1, D2 indi, 19 Ekim)

- D1: Var olan işte Alışkanlık seçilince öntanımlı işaret yok. Aynı adlı
  alışkanlık varsa seçmek zararsız (`_addHabitIfMissing` ikincisini açmaz).
  Alışkanlıktan Rutin'e dönen iş tekrarını ve günlerini korur.
- D2: `toggleHabit` → `_syncTasksWithHabit`. Havuzdaki iş sayılmaz.
