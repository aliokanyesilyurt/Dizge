# Kenar ve Bildirim Planı — Sayfa Atlatan Sürükleme, Kaydırılan Bildirim

**Durum:** N1–N4 indi (20 Ekim 2026); sürüm bekliyor
**Tarih:** 20 Ekim 2026
**Önceki:** `havuz-ve-surukleme-plani.md` (uzun basma = taşıma)

---

## 1. İstenen

1. **Haftalık, mobil (3 gün):** işi tutup ekranın sağ/sol kenarına götürünce
   sonraki/önceki 3 güne geçilsin, iş orada bırakılabilsin.
2. **Geri al bildirimleri (mobil + bilgisayar):** kaydırarak kapatılabilsin.
3. **Bildirimlerin yeri:** çok altta çıkıyor, tam görünmüyor, sayfaya oturmuyor.

---

## 2. Bugün ne var (doğrulandı)

| Ne | Nerede | Durum |
|---|---|---|
| 3 gün / 7 gün | `week_view_screen.dart:76` | `< 800 px` → 3 gün; `PageView`, sayfa başına bir `WeekTimeGrid` |
| Sürükleme | `week_time_grid.dart:241` `_onDragStart/_Update/_End` | `dayIndex` 0..2'ye **kenetli**; kenarda yalnız **dikey** otomatik kaydırma var |
| Sayfa ızgarası | `ValueKey('week-…')` | Sayfa değişince eski ızgara atılır → **tutulan sürükleme kopar**. Asıl engel bu. |
| Bildirim | `widgets/undo_toast.dart` `offerUndo` | `ShadSonner` → `ShadToast`; kapatma yalnız süre dolunca ya da "Geri al" ile |
| Bildirim yuvası | `main.dart:110` | `ShadSonner` tüm uygulamayı sarıyor; varsayılan **sağ alt, 16 px pay** |
| Alt menü | `app_shell.dart:348` | Telefonda `NavigationBar` (~80 px) + sistem gezinme çubuğu |

**Yer sorununun kökü:** Sonner'ın 16 px alt payı ne sistem çubuğunu
(`viewPadding.bottom`) ne de alt menüyü biliyor. Bildirim alt menünün üstüne,
kenardan kenara ve sağa yaslı kuruluyor; gezinme çubuğu altını kesiyor.
Ayrıca yığılmış (üst üste) bildirimler önündekinin yüksekliğine kırpılıyor —
iki satırlık bir bildirim yarım görünüyor.

---

## 3. Kurgu

### K1 — Kenarda bekle, sayfa çevrilsin

- Parmak ızgaranın sağ/sol **28 px** kenar şeridine girip **~500 ms** orada
  kalırsa sayfa bir ileri/geri döner (`_goToPage(±1, reason: 'drag_edge')`),
  hafif titreşim. Kenarda kalmaya devam ederse her ~900 ms bir sayfa daha.
- Kenardan çıkınca sayaç sıfırlanır — dikey otomatik kaydırmayla çakışmaz.
- **Sürükleme kopmasın diye:** tutulan sürüklemenin durumu ızgaradan
  ekrana çıkar (`ValueNotifier<CarryDrag?>` — iş, hedef **tarih**, saat).
  - Kaynak ızgara sürükleme sürerken `AutomaticKeepAlive` ile ayakta kalır
    (ekran dışında olsa da hareketi o dinliyor).
  - Hayalet blok, hedef tarih hangi sayfadaysa **o sayfanın** ızgarasında
    çizilir; kaynak sayfada solgun asıl blok kalır.
  - Bırakınca `onMove(task, hedefTarih, saat)` — bugünkü yol, geri al dahil.
- 7 günlük (bilgisayar) görünüm aynı kodu kullandığından orada da çalışır:
  kenarda beklemek sonraki haftaya geçirir. *(İstenmezse yalnız 3 güne
  kısıtlanır — tek satır.)*
- Havuzun üstündeyken kenar sayacı çalışmaz.

### K2 — Kaydırarak kapat

- `offerUndo` ve diğer `ShadToast` çağrıları tek yardımcıdan geçer:
  `showToast(context, toast)` (`widgets/undo_toast.dart`).
- Bildirim bir `SwipeAway` sarmalına girer: yatay sürüklenir, solar; genişliğin
  **%35**'ini ya da hızlı fırlatmayı geçerse `sonner.hide(id)`, geçmezse yerine
  yaylanır. `Dismissible` kullanılmıyor: Sonner kendi çıkış animasyonunu
  oynatırken ağaçta kalması hata verirdi.
- Bilgisayarda fareyle de sürüklenir; üstüne gelince süre durur (Sonner'da
  zaten var).
- Kapsam: geri al bildirimleri + öneri kararı bildirimi (`app_shell.dart:230`).
  Güncelleme bildirimi (`update_notice.dart`) Material SnackBar — dokunulmuyor.

### K3 — Yerine otursun

- Telefonda (`< md`): **alt orta**, yanlardan 16 px, altta
  `viewPadding.bottom + alt menü yüksekliği (görünüyorsa) + 12 px`.
  Alt menü kuralı kabukla aynı: `!wide && !short`.
- Bilgisayarda: sağ alt kalır, 420 px tavan, pay 16 → 24 px.
- Yığın kırpılması: `collapsedGap` küçültülür, öndeki bildirim tam boy;
  arkadakiler yalnız kenarlarıyla görünür (Sonner'ın beklenen hâli).
- Klavye açıkken (`viewInsets.bottom`) klavyenin üstüne çıkar.

---

## 4. Dilimler

| # | İş | Dosyalar | Doğrulama |
|---|---|---|---|
| N1 | Bildirim yeri (K3) | `main.dart`, `core/screen_shape.dart` | Telefonda alt menünün üstünde, tam görünür; masaüstü sağ alt |
| N2 | Kaydırarak kapat (K2) | `widgets/undo_toast.dart`, `app_shell.dart` | Widget testi: sürükle → kapanır; az sürükle → geri gelir |
| N3 | Kenarda sayfa çevir (K1) | `week_time_grid.dart`, `week_view_screen.dart` | Widget testi: 3 günde kenarda bekle → sayfa +1, bırak → iş hedef tarihte; geri al çalışır |
| N4 | Sürüm notu | `core/release_notes.dart` `kNextNotes` | Not testi |

Her dilim ayrı commit; tam test takımı her dilimden sonra.

---

## 5. Açık soru

- ~~K1 7 günde de mi?~~ Onaylandı: iki görünümde de.
  (Öneri: ikisinde de — aynı hareket, aynı beklenti.)
