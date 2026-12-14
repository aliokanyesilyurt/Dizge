import 'package:dizge/core/ink_lines.dart';
import 'package:flutter_test/flutter_test.dart';

/// A1 — satır ayırma. Motorsuz, saf geometri.
///
/// Bu testlerin gerçek kalem gerektirmemesi, satır ayırmanın tanımadan ayrı
/// tutulmasının başlıca sebebi: ajandanın en kırılgan adımı burada, gerçek
/// donanım olmadan sınanabiliyor.
void main() {
  /// Soldan sağa giden yatay bir vuruş — bir harf yerine geçer.
  List<Offset> letter(double x, double y, {double w = 10, double h = 12}) => [
    Offset(x, y),
    Offset(x + w / 2, y - h),
    Offset(x + w, y),
  ];

  /// "i" harfinin noktası: satırın üstünde duran minik vuruş.
  List<Offset> dot(double x, double y) => [Offset(x, y), Offset(x + 1, y + 1)];

  /// Bir satır dolusu yazı: [count] harf, [y] taban çizgisinde.
  List<List<Offset>> writtenLine(
    double y, {
    int count = 5,
    double x0 = 20,
    double h = 12,
  }) => [for (var i = 0; i < count; i++) letter(x0 + i * 14, y, h: h)];

  test('boş sayfa boş liste verir', () {
    expect(splitIntoLines(const []), isEmpty);
    // Dokunulup çekilmiş ama iz bırakmamış vuruşlar da sayılmaz.
    expect(splitIntoLines(const [[], []]), isEmpty);
  });

  test('üst üste üç satır yazı üç satıra ayrılır', () {
    final strokes = [
      ...writtenLine(40),
      ...writtenLine(80),
      ...writtenLine(120),
    ];

    final lines = splitIntoLines(strokes);

    expect(lines, hasLength(3));
    for (final line in lines) {
      expect(line.strokes, hasLength(5));
    }
  });

  test('satırlar yukarıdan aşağıya sıralı gelir', () {
    // Girdi karışık sırada: kullanıcı ikinci satırı yazıp sonra birinciye
    // dönmüş olabilir. Çıktı sayfadaki sıraya göre olmalı.
    final strokes = [...writtenLine(120), ...writtenLine(40)];

    final lines = splitIntoLines(strokes);

    expect(lines, hasLength(2));
    expect(lines[0].bounds.top, lessThan(lines[1].bounds.top));
  });

  test('noktalı harflerin noktası kendi satırında kalır', () {
    // "i" ve "ı" ayrımının tamamı bu noktada; nokta bir üst satıra kaçarsa
    // hem üst satır bozulur hem harf kimliğini kaybeder.
    final strokes = [
      ...writtenLine(40),
      ...writtenLine(80),
      // İkinci satırdaki bir harfin noktası: taban çizgisinin 18 piksel
      // üstünde, yani birinci satıra ikinci satırdan daha yakın değil.
      dot(48, 62),
    ];

    final lines = splitIntoLines(strokes);

    expect(lines, hasLength(2));
    expect(lines[1].strokes, hasLength(6), reason: 'nokta ikinci satırda');
    expect(lines[0].strokes, hasLength(5));
  });

  test('satır içi vuruşlar soldan sağa sıralanır', () {
    // Kullanıcı önce sondaki harfi, sonra baştakini yazmış olsun — motora
    // giden sıra yine okuma sırası olmalı.
    final lines = splitIntoLines([letter(100, 40), letter(20, 40)]);

    expect(lines, hasLength(1));
    expect(lines.single.strokes.first.first.dx, 20);
    expect(lines.single.strokes.last.first.dx, 100);
  });

  test('tek satır, ne kadar uzun olursa olsun bölünmez', () {
    final lines = splitIntoLines(writtenLine(40, count: 20));

    expect(lines, hasLength(1));
    expect(lines.single.strokes, hasLength(20));
  });

  test('sıkışık yazıda satırlar ayrı kalır', () {
    // Tolerans sabit bir piksel değeri olsaydı, küçük yazıda iki satır
    // birleşirdi. Ortancadan türetilmesinin sınandığı yer burası.
    final strokes = [...writtenLine(30, h: 6), ...writtenLine(42, h: 6)];

    expect(splitIntoLines(strokes), hasLength(2));
  });

  group('çizgili yaprak (ruleSpacing)', () {
    const rule = 34.0;

    /// Taban çizgisi [baseline]'da, h=20 harfler; her ikinci harf 10 piksel
    /// aşağı sarkan bir kuyruk taşır (g, y, ş).
    List<List<Offset>> handLine(double baseline, {int count = 6}) => [
      for (var i = 0; i < count; i++)
        [
          Offset(20.0 + i * 16, baseline),
          Offset(26.0 + i * 16, baseline - 20),
          Offset(32.0 + i * 16, baseline),
          if (i.isOdd) Offset(32.0 + i * 16, baseline + 10),
        ],
    ];

    test('kuyruklar alt satıra değse de satırlar ayrı kalır', () {
      // Çizgisiz yol burada satırları birleştiriyordu: 34 piksellik
      // aralıkta kuyruk + tolerans bir sonraki satırın tepesine erişiyor.
      final strokes = [
        ...handLine(rule * 1 - 2),
        ...handLine(rule * 2 - 2),
        ...handLine(rule * 3 - 2),
      ];

      final lines = splitIntoLines(strokes, ruleSpacing: rule);

      expect(lines, hasLength(3));
      for (final l in lines) {
        expect(l.strokes, hasLength(6));
      }
    });

    test('nokta ve çengel satır açmaz, yazıldığı harfin satırına katılır', () {
      final strokes = [
        ...handLine(rule - 2),
        // Birinci satırın çengeli: çizginin altına, ikinci aralığa sarkıyor.
        dot(30, rule + 4),
        ...handLine(rule * 2 - 2),
        // İkinci satırın "i" noktası: çizginin hemen üstünde.
        dot(60, rule + 6),
      ];

      final lines = splitIntoLines(strokes, ruleSpacing: rule);

      expect(lines, hasLength(2));
      expect(lines[0].strokes, hasLength(7));
      expect(lines[1].strokes, hasLength(7));
    });

    test('çizginin üstüne yazılan satır ikiye bölünmez', () {
      // Gövde çizgiyi ortalıyor: harflerin yarısı bir aralıkta, yarısı öbürde.
      final strokes = [
        for (var i = 0; i < 6; i++)
          [
            Offset(20.0 + i * 16, rule + (i.isEven ? 6 : 12)),
            Offset(26.0 + i * 16, rule - (i.isEven ? 12 : 6)),
          ],
      ];

      expect(splitIntoLines(strokes, ruleSpacing: rule), hasLength(1));
    });

    test('çizgilere sığmayan iri yazıda çizgisiz yola düşer', () {
      final strokes = [
        ...writtenLine(100, h: 80),
        ...writtenLine(260, h: 80),
      ];

      expect(splitIntoLines(strokes, ruleSpacing: rule), hasLength(2));
    });
  });
}
