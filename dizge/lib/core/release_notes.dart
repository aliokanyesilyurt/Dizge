/// Sürüm notları: her sürümün getirdiği, sırada bekleyenler (Yenilikler
/// planı, `docs/yenilikler-plani.md`).
///
/// Uygulamanın içinde duruyor, ağdan gelmiyor: notlar eski sürümde de
/// internetsiz okunabilsin. Sürüm çıkarırken `surum_cikar.ps1` en üstte yeni
/// numaranın kaydı yoksa durur — notsuz sürüm çıkmaz. "Sonraki sürümde"
/// maddeleri o sırada yeni kayda taşınır.
library;

/// Maddenin türü; sayfada maddenin önündeki etiket.
enum NoteKind {
  added('Yeni'),
  improved('İyi'),
  fixed('Onarım');

  const NoteKind(this.label);
  final String label;
}

class Note {
  const Note.added(this.text) : kind = NoteKind.added;
  const Note.improved(this.text) : kind = NoteKind.improved;
  const Note.fixed(this.text) : kind = NoteKind.fixed;

  final NoteKind kind;
  final String text;
}

class ReleaseNote {
  const ReleaseNote({
    required this.version,
    required this.build,
    required this.date,
    required this.items,
    this.footnote,
  });

  final String version;

  /// Yapı numarası; sürüm sistemi öncesinin özeti için 1.
  final int build;

  /// Gösterilecek tarih; sürüm sistemi öncesi için bir dönem.
  final String date;
  final List<Note> items;
  final String? footnote;
}

/// Bitmiş ama henüz sürüme girmemiş işler. Sürüm çıkarken yeni kayda taşınır.
const List<Note> kNextNotes = [
  Note.added(
    'Asistan (menünün başında): programını anlat, hazır komutu kopyala, '
    'kullandığın sohbete yapıştır. Gelen JSON\'u geri yapıştırınca işler, '
    'alışkanlıklar ve özel günler önce taslak olarak haftada görünür; '
    'çakışanlar işaretli gelir, onaylamadan hiçbiri eklenmez.',
  ),
  Note.added(
    'Birden çok iş seçebiliyorsun: haftalık ve aylıkta Ctrl + tıkla ya da boş '
    'yerden fareyle kutu çizerek, günlükte Ctrl + tıkla (saat diskindeki '
    'dilimden de). Alttaki çubuktan hepsini tamamla, iptal et ya da sil; '
    'Esc seçimi bırakır, Delete siler, Ctrl+A hepsini seçer.',
  ),
  Note.added(
    'Seçili işlerden birini sürükleyince hepsi birlikte aynı gün ve saat '
    'farkıyla kayıyor; tek "Geri al" hepsini eski yerine koyuyor.',
  ),
  Note.fixed(
    'Günlük görünümde başka güne geçince kartın tiki artık o günün işine '
    'yazılıyor; önceden açılan ilk günün kaydına gidiyordu.',
  ),
  Note.fixed(
    'Windows\'ta el yazısı artık metne dönüyor: ajandada "Göreve çevir" '
    've Kalem modunda yazılanlar okunuyor. Önceden her satır boş geliyordu.',
  ),
  Note.fixed(
    'Bilgisayarda Kalem modunda metin alanları doğrudan klavyeyle yazılıyor; '
    'telefonda ⌨ düğmesi imleci alana götürüp klavyeyi açıyor.',
  ),
  Note.fixed(
    'Ajanda yaprağında satırlar çizgilere göre ayrılıyor: alta sarkan '
    'harfler iki satırı birleştirmiyor, nokta ve çengeller ayrı satır '
    'açmıyor.',
  ),
  Note.fixed(
    'Tanıma modeli ilk denemede inemezse (ağ yoksa) artık kapalı kalmıyor; '
    '"Göreve çevir" her açılışta yeniden deniyor.',
  ),
  Note.fixed(
    'Kalemsiz bilgisayarda Kalem modunda fareyle sürükleyerek yazılıyor; '
    'tıklamak düğmelere geçmeye devam ediyor.',
  ),
  Note.improved(
    'Bayram ve doğum günleri adıyla yazıyor: aylıkta seçili günün altında, '
    'haftalıkta "Saatsiz" şeridinde. O gün işin yoksa artık "Bu gün boş" '
    'demiyor.',
  ),
  Note.fixed(
    'Telefonda uygulama kapalıyken de hatırlatmalar yaklaşık yarım saatte bir '
    'sunucudan tazeleniyor: bilgisayarda taşıdığın ya da sildiğin iş telefonda '
    'eski saatinde çalmıyor, yeni eklediğin de çalıyor.',
  ),
  Note.fixed(
    'Haftalıkta bir işe dokununca açılan kartta "Düzenle" artık alt satırda '
    'tek başına sarkmıyor: kendi satırında, tam genişlikte duruyor.',
  ),
];

/// Planı yazılmış, henüz yapılmamış işler.
const List<String> kPlannedNotes = [
  'Asistan: sohbete gidip gelmeden, doğrudan Dizge içinden.',
];

/// Çıkan sürümler, en yeni en üstte.
const List<ReleaseNote> kReleaseNotes = [
  ReleaseNote(
    version: '1.5.0',
    build: 12,
    date: '12 Aralık 2026',
    items: [
      Note.added(
        'Kalem modu (Hesap → Görünüm → Yazma biçimi → Kalem): takvime, gün '
        'başlığına, aylık hücreye, havuza ve listelere doğrudan yaz. Yazı okunur, '
        'yazdığın yere iş olarak yerleşir; her yazı ✓ ile kaydolur. Kalemi olan '
        'cihazda kalem yazar, parmak gezer; kalemsizde parmak yazar, iki parmak '
        'kaydırır.',
      ),
      Note.added(
        'Kalem modunda bir işin üstünü çizmek onu tamamlar, karalamak havuza '
        'gönderir.',
      ),
      Note.added(
        'Kalem modunda yıllık görünüme, gün görünümünün saat diskine ve notlara '
        'de yazılır. Kenar çubuğundaki kalem düğmesi modu tek dokunuşla açar.',
      ),
      Note.added(
        'Takvimde tuttuğun işi ekranın kenarında beklet: sonraki ya da önceki '
        'günlere geçer, işi orada bırakırsın.',
      ),
      Note.added(
        'Rutini silerken seç: sadece bu gün, sadece bu hafta ya da tüm '
        'tekrarlar. Vize haftası gibi günlerde ders saatleri takvimden kalkar, '
        'sonraki haftalar yerinde durur.',
      ),
      Note.added(
        'Alışkanlıklar ekranında her alışkanlığın menüsü: düzenle, havuza ekle, '
        'takvime ekle ya da haftanın açığını tek seferde havuza at.',
      ),
      Note.added(
        'Havuz panelinde alışkanlıklar da var: dokununca havuza eklenir, '
        'sürükleyince takvime yerleşir.',
      ),
      Note.improved('Geri al bildirimleri yana kaydırınca kapanıyor.'),
      Note.improved(
        'Tema ve öteki ayarların hesabında duruyor: webde, telefonda, '
        'bilgisayarda aynı.',
      ),
      Note.improved(
        'Yeni açılış ekranı. Hesabınla açınca planların takvim gelmeden '
        'güncelleniyor.',
      ),
      Note.fixed(
        'Telefonda bildirimler alt menünün altında kalıyordu; artık menünün '
        'üstünde, tam görünüyor.',
      ),
      Note.fixed(
        'Bir işin kartını kapatmak için boş yere dokununca arkadaki saate iş '
        'ekleniyordu; artık yalnız kart kapanıyor.',
      ),
      Note.fixed(
        'Android\'de alttan açılan sayfaların Ekle ve Kaydet düğmeleri gezinme '
        'çubuğunun altında kalıyordu; artık çubuğun üstünde.',
      ),
      Note.fixed(
        'Tablet ve telefonda webde uzun basınca tarayıcının menüsü açılıyor, '
        'takvim donuyordu; artık uzun basış işi sürüklüyor, takvim kaymaya '
        'devam ediyor.',
      ),
    ],
  ),
  ReleaseNote(
    version: '1.4.0',
    build: 11,
    date: '19 Ekim 2026',
    items: [
      Note.improved(
        'Var olan işte de Tür → Alışkanlık: iş yerinde kalır, rutin '
        'rutin kalır.',
      ),
      Note.fixed(
        'Şeritte alışkanlığı işaretleyince takvimdeki iş de tikleniyor.',
      ),
      Note.added(
        "Mail davetleri: Hesap → Bağlantı'dan Google Takvim linkini ekle; "
        "davetler takvime kendiliğinden düşer, cevaplamadıkların Havuz'da bekler.",
      ),
      Note.added(
        'Başlangıç: yeni hesapta tema, bölümler ve grup bir kez sorulur. '
        'Giriş yaptıysan yeni cihazda tekrar sorulmaz.',
      ),
      Note.added(
        "Özellikler: kullanmadığın bölümü Hesap → Özellikler'den gizle. "
        'Giriş yaptıysan seçimin bütün cihazlarına taşınır.',
      ),
      Note.added(
        'İşi böl: bir işi aralarla parçalara ayır. Bloğa uzun bas, '
        'bırak, menüden İşi böl.',
      ),
      Note.added(
        'Hedefler: sıralı adımları programa yazdıkça dolan büyük görev.',
      ),
      Note.added(
        'Ekipler: grup içinde ekipler, ekibe iş önerme, işi ekibe '
        'bağlama.',
      ),
      Note.added(
        '16 hazır renk ve ortak renk seçici. İşe, kategoriye, '
        'alışkanlığa, rozete ve gruba özel renk.',
      ),
      Note.added('Hesap → Sürüm → Yenilikler: bu sayfa.'),
      Note.added(
        'Alışkanlıkta gün seçimi: seçilen günlere takvimde saatsiz '
        'yazılır.',
      ),
      Note.added(
        'Alışkanlık şeridindeki çipe uzun bas, haftaya sürükle: o gün '
        'o saate eklenir.',
      ),
      Note.added(
        'Alışkanlık kartında "Havuza ekle": haftanın açığı havuza düşer.',
      ),
      Note.improved(
        'Alışkanlığa bağlı işin köşesinde ince "1/3": haftanın '
        'yapılan/hedefi.',
      ),
      Note.improved(
        'Telefonda kaydırarak gezinme: menü kenardan, sekmeler '
        'sırayla, ay ve hafta tüm sayfadan.',
      ),
      Note.improved(
        'Geri tuşu önce önceki sekmeye döner, ikinci basışta '
        'çıkmayı sorar.',
      ),
      Note.improved('Menü çekmecesi kenar çubuğu genişliğinde.'),
      Note.improved(
        'Ekip listesi yüklenirken döngü yerine iskelet; yeni '
        'ekranlar da tek vurgu ve köşe diline uyuyor.',
      ),
      Note.fixed('Hızlı eklemede "Alışkanlık yap" işi de o güne yazıyor.'),
      Note.fixed('Kopyalanan iş düzenleyicide alışkanlık yapılabiliyor.'),
      Note.fixed('İçe aktarma sırası düzeldi.'),
      Note.fixed('İşi çok küçültürken blok bozulmuyor.'),
    ],
  ),
  ReleaseNote(
    version: '1.3.6',
    build: 10,
    date: '11 Ekim 2026',
    items: [
      Note.improved('İş tamamlanınca aynı adlı alışkanlık da işaretleniyor.'),
    ],
  ),
  ReleaseNote(
    version: '1.3.5',
    build: 9,
    date: '11 Ekim 2026',
    items: [
      Note.added('Alışkanlık bir güne ve saate eklenebiliyor.'),
      Note.improved('Yıllık görünümde üç iş noktası, aylıkta özel gün tonu.'),
      Note.improved('Doğum günü su yeşili; yukarı itince ayrıntılar açılıyor.'),
    ],
  ),
  ReleaseNote(
    version: '1.3.4',
    build: 8,
    date: '11 Ekim 2026',
    items: [
      Note.added(
        'Yeni görünüm: Geist yazı tipi, Phosphor simgeler, sert '
        'köşeler, düz listeler, iskelet yükleme.',
      ),
      Note.added(
        'Sık eklenen işe alışkanlık önerisi; Rutin kutusu ikiye '
        'bölündü.',
      ),
      Note.improved(
        'Webde "Beni hatırla" Google girişinde de var, varsayılan '
        'açık, 30 gün.',
      ),
      Note.improved('Özel gün tonu bütün görünümlerde: aylık, günlük, yıllık.'),
      Note.fixed(
        'Eşitleme, özel gün rengi, kadran etiketleri ve kategori '
        'seçici onarıldı.',
      ),
    ],
    footnote: '1.3.3 numarası atlandı: o derleme yarıda kaldı.',
  ),
  ReleaseNote(
    version: '1.3.2',
    build: 6,
    date: '9 Ekim 2026',
    items: [
      Note.added('Özel günün türü: doğum günü, milli bayram, resmî tatil.'),
    ],
  ),
  ReleaseNote(
    version: '1.3.1',
    build: 5,
    date: '9 Ekim 2026',
    items: [Note.added('Özel gün sütunu türüne göre renkleniyor.')],
  ),
  ReleaseNote(
    version: '1.3.0',
    build: 4,
    date: '9 Ekim 2026',
    items: [
      Note.added('Üyenin haftası: işler Gizli, Başlık ya da Açık görünür.'),
      Note.added(
        'Ortak boş saatler: grubun hepsinin boş olduğu saatler '
        'parlıyor.',
      ),
      Note.added('Göreve öneri ve onay.'),
    ],
  ),
  ReleaseNote(
    version: '1.2.0',
    build: 3,
    date: '7 Ekim 2026',
    items: [
      Note.added(
        'Hesap → Sürüm: bu sürüm, yayındaki sürüm, APK ve Windows '
        'indirme.',
      ),
      Note.improved(
        'APK yayın anahtarıyla imzalı. 1.1.0\'dan geçerken bir '
        'kez silip kurmak gerekiyor.',
      ),
    ],
  ),
  ReleaseNote(
    version: '1.1.0',
    build: 2,
    date: '7 Ekim 2026',
    items: [
      Note.added('Sürüm numarası, güncelleme uyarısı ve indirme sayfası.'),
      Note.added(
        'Yıllık tekrar ve özel günler: doğum günü, yıldönümü, '
        'bayramlar.',
      ),
      Note.improved(
        'Kategoriler Hazır ve Özel diye ayrıldı; özel kategori '
        'düzenlenip silinebiliyor.',
      ),
    ],
  ),
  ReleaseNote(
    version: '1.0',
    build: 1,
    date: 'Ağustos–Eylül 2026',
    items: [
      Note.added('Haftalık ızgara, havuz ve Günü Kurtar.'),
      Note.added('Alışkanlık şeridi ve enerji.'),
      Note.added('Hesap ve eşitleme; gruplar, davet ve Google girişi.'),
      Note.added('Ajanda modu ve el yazısı tanıma (Windows ve Android).'),
      Note.added('Bildirimler, son gün, saat penceresi, gün içinde tekrar.'),
      Note.added('Telefon düzeni ve web sürümü.'),
    ],
    footnote: 'Sürüm sistemi öncesi; tek özet.',
  ),
];
