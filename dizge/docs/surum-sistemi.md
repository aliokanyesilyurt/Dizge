# Sürüm Sistemi

**Durum:** Yürürlükte (7 Ekim 2026)

## Numara

`BÜYÜK.ÖZELLİK.DÜZELTME+YAPI`, ör. `1.1.0+2`. Tek kaynak `pubspec.yaml`
içindeki `version:` satırı. Elle değiştirilmez, `surum_cikar.ps1 -Tur` değiştirir.

| Tür (`-Tur`) | Ne zaman | Örnek |
|---|---|---|
| `duzeltme` | Yalnız hata düzeltmesi, görünür yeni şey yok | 1.1.0 → 1.1.1 |
| `ozellik` | Yeni özellik ya da ekran | 1.1.1 → 1.2.0 |
| `buyuk` | Eski sürümle uyumu bozan değişiklik (veri biçimi, sunucu şeması) | 1.2.0 → 2.0.0 |
| `yok` | Aynı sürümü yeniden derlemek (başarısız derlemeden sonra) | değişmez |

**Yapı numarası** (`+N`) `yok` dışındaki her türde bir artar ve hiç geri
gitmez. Android bir APK'yı yalnız yapı numarası düşmüyorsa var olanın üstüne
kurar. Windows, Android ve web aynı numarayı taşır.

## Yayın

**Önce notu yaz.** `lib/core/release_notes.dart`'ta `kReleaseNotes`'un en
üstüne yeni sürümün kaydını ekle, `kNextNotes`'taki maddeleri oraya taşı.
Betik en üstteki kaydın numarası çıkacak sürümle aynı değilse pubspec'e
dokunmadan durur. Notlar uygulamada Hesap → Sürüm → Yenilikler'de görünür.

```
powershell -ExecutionPolicy Bypass -File tools\surum_cikar.ps1 -Target all -Tur ozellik -Yayinla
```

Bu komut testleri koşar, numarayı artırır, üç platformu derler ve web'i
Vercel'e yükler. Yüklenen klasöre şunları da koyar:

- `surum.json`: `{surum, yapi, tarih, apk, windows}`.
- `indir/`: `dizge.apk`, `dizge-windows.zip` ve basit bir indirme sayfası
  (https://dizge.vercel.app/indir/).

İndirme dosyaları yalnız `-Target all` ile konur. Tek platform yayınlanırsa
o çalıştırmada derlenmeyen dosyanın bağlantısı boş kalır.

## Güncelleme

Uygulama açılınca `surum.json`u okur (`lib/core/app_version.dart`).
Yayındaki yapı numarası kendisininkinden büyükse:

- **Web:** "Yeni sürüm var · Yenile". Sayfa yenilenince yeni sürüm gelir.
- **Android:** "İndir" APK'yı tarayıcıda açar. Kurulunca eskisinin üstüne
  geçer, veriler kalır.
- **Windows:** "İndir" zip'i açar. Eski klasörün üstüne çıkarılır.

Uyarı kabukta bir kez çıkar, Hesap sayfasının altında da durur. `flutter run`
ile açılan geliştirme derlemesi denetim yapmaz (yapı 0).

## Android imzası

1.2.0'dan (yapı 3) beri APK'lar gerçek yayın anahtarıyla imzalanıyor:

- Anahtar: `%USERPROFILE%\dizge-release.jks` (takma ad `dizge`).
- Parolası: `android/key.properties` (git'te değil).
- **İkisi birlikte repo dışına yedeklenmeli.** Kaybolursa telefondaki Dizge
  bir daha güncellenemez; silip yeniden kurmak gerekir (veriler sunucudan
  geri gelir).
- 1.1.0 ve öncesi hata ayıklama anahtarıyla imzalıydı. O sürümden 1.2.0'a
  geçerken telefondaki uygulama **bir kez** silinip kurulmalı. Android imzası
  farklı APK'yı eskisinin üstüne kurmaz.
