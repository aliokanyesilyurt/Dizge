/// Bir ajanda sayfasındaki vuruşları **yazı satırlarına** ayırır.
///
/// ## Neden bu iş bizde, tanıma motorunda değil
///
/// Bir sayfaya beş görev yazılmışsa ve motora tek bir yığın vuruş
/// gönderilirse, geriye tek bir uzun cümle döner — beş görev değil. Satıra
/// ayırma, tanımadan **önce** gelmesi gereken bir adım.
///
/// Burada olmasının ikinci sebebi: bu adım motordan bağımsız. Ne WinRT ne ML
/// Kit karışıyor; saf geometri. Yani iki platformda da aynı davranır ve
/// gerçek bir kalem olmadan test edilebilir.
///
/// ## Nasıl çalışır
///
/// Vuruşlar dikey merkezlerine göre sıralanır ve sırayla gruplanır. Bir vuruş,
/// açık satırın dikey aralığıyla **kesişiyorsa** (ya da aralığa [_tolerance]
/// kadar yakınsa) o satıra katılır; katılmıyorsa yeni satır açar.
///
/// Tolerans sabit bir piksel değeri değil, sayfadaki vuruş yüksekliklerinin
/// ortancasından türetilir. Sabit bir sayı, iri yazıda satırları birleştirir,
/// ufak yazıda tek satırı ikiye böler.
library;

import 'dart:math' as math;
import 'dart:ui' show Offset, Rect;

/// Ajanda yaprağının kılavuz çizgileri arasındaki uzaklık (mantıksal piksel).
///
/// Tuval de satır ayırma da bu tek sayıyı okur: kullanıcı yazısını çizgilere
/// göre diziyor, ayırma da aynı çizgilere bakmalı.
const double kAgendaRuleSpacing = 34;

/// Tek bir yazı satırı: kendi vuruşları ve onları saran kutu.
class InkLine {
  /// Satırın vuruşları, **soldan sağa** — yani okuma sırasında.
  final List<List<Offset>> strokes;

  /// Satırı saran kutu.
  final Rect bounds;

  const InkLine(this.strokes, this.bounds);

  @override
  String toString() => 'InkLine(${strokes.length} vuruş, $bounds)';
}

/// Vuruşları satırlara ayırır. Boş sayfa boş liste verir.
///
/// [tolerance] verilmezse ortanca vuruş yüksekliğinin yarısı kullanılır.
/// Bunu dışarıdan vermek yalnız testlerin işine yarar.
///
/// [ruleSpacing] verilirse (çizgili ajanda yaprağı) satırlar **kılavuz
/// çizgilerinden** okunur; bkz. [_splitOnRules]. Yazı çizgilere sığmayacak
/// kadar iriyse çizgisiz yola düşülür.
List<InkLine> splitIntoLines(
  List<List<Offset>> strokes, {
  double? tolerance,
  double? ruleSpacing,
}) {
  // Boş vuruşlar (parmağın değip çekildiği tek nokta bile değil) elenir.
  final drawn = strokes.where((s) => s.isNotEmpty).toList();
  if (drawn.isEmpty) return const [];

  final boxes = drawn.map(_boundsOf).toList();

  if (ruleSpacing != null &&
      ruleSpacing > 0 &&
      _medianHeight(boxes) <= ruleSpacing * 1.5) {
    return _splitOnRules(drawn, boxes, ruleSpacing);
  }

  // Sıralama için indeksleri taşıyoruz: vuruşun kendisi ile kutusu birlikte
  // gitmeli, yoksa gruplama yanlış vuruşu toplar.
  final order = List.generate(drawn.length, (i) => i)
    ..sort((a, b) => boxes[a].center.dy.compareTo(boxes[b].center.dy));

  final gap = tolerance ?? _medianHeight(boxes) / 2;

  final lines = <List<int>>[];
  var openTop = 0.0;
  var openBottom = 0.0;

  for (final i in order) {
    final box = boxes[i];

    // Açık satır yoksa ya da vuruş ona uzaksa yeni satır açılır.
    final fits =
        lines.isNotEmpty &&
        box.top <= openBottom + gap &&
        box.bottom >= openTop - gap;

    if (fits) {
      lines.last.add(i);
      // Aralık büyür: noktalı harfler ve alta sarkan kuyruklar satırın
      // yüksekliğini genişletir, sonraki vuruşlar bu genişlemiş aralığa göre
      // ölçülür.
      if (box.top < openTop) openTop = box.top;
      if (box.bottom > openBottom) openBottom = box.bottom;
    } else {
      lines.add([i]);
      openTop = box.top;
      openBottom = box.bottom;
    }
  }

  return [
    for (final line in lines)
      InkLine(
        // Satır içinde okuma sırası: soldan sağa. Kullanıcı "toplantı"nın
        // noktasını en sona koymuş olabilir; motor onu yerinde görmeli.
        (line.toList()..sort((a, b) => boxes[a].left.compareTo(boxes[b].left)))
            .map((i) => drawn[i])
            .toList(),
        line.map((i) => boxes[i]).reduce((a, b) => a.expandToInclude(b)),
      ),
  ];
}

/// Çizgili yaprakta satır ayırma (14 Aralık, cihaz geri bildirimi).
///
/// Çizgisiz yol vuruşları merkezlerine göre dizip aralığı genişleterek
/// topluyordu: bir satırın alta sarkan kuyrukları (g, y, ç, ş) bir sonraki
/// satırın üstüne değince iki satır tek satır oluyor, çengel ve noktalar da
/// kendi başına satır açıyordu. Burada üç adım var:
///
/// 1. **Gövde vuruşları** (harfler) noktalarının çoğunun düştüğü çizgi
///    aralığına oy verir. Kuyruk vuruşun azınlığıdır, satırı değiştiremez.
/// 2. Komşu iki aralığın yazısı dikeyde büyük ölçüde örtüşüyorsa kullanıcı
///    çizginin **üstüne** yazmıştır; ikisi tek satırdır.
/// 3. **Küçük vuruşlar** (nokta, çengel, şapka) satır açmaz: yazılış sırasında
///    hemen önlerindeki (yoksa arkalarındaki) harfin satırına katılır. "i"nin
///    noktası kelimeden hemen sonra konur; geometri tek başına noktanın üst
///    satıra mı alt satıra mı ait olduğunu bilemez, sıra bilir.
List<InkLine> _splitOnRules(
  List<List<Offset>> drawn,
  List<Rect> boxes,
  double spacing,
) {
  final median = _medianHeight(boxes);

  bool isSmall(int i) =>
      boxes[i].height < median * 0.5 && boxes[i].width < median;

  var bodies = [
    for (var i = 0; i < drawn.length; i++)
      if (!isSmall(i)) i,
  ];
  // Yalnız noktalardan oluşan bir sayfa: hepsi gövde sayılır.
  if (bodies.isEmpty) bodies = List.generate(drawn.length, (i) => i);
  final bodySet = bodies.toSet();

  // 1. Gövdeler çizgi aralıklarına.
  final bands = <int, List<int>>{};
  for (final i in bodies) {
    bands.putIfAbsent(_bandOf(drawn[i], spacing), () => []).add(i);
  }
  final keys = bands.keys.toList()..sort();

  // 2. Çizginin üstüne yazılmış satırlar birleşir.
  final groups = <List<int>>[];
  final groupBoxes = <Rect>[];
  int? lastKey;
  for (final key in keys) {
    final members = bands[key]!;
    final box = members.map((i) => boxes[i]).reduce(_union);
    if (groups.isNotEmpty && lastKey == key - 1) {
      final prev = groupBoxes.last;
      final overlap =
          math.min(prev.bottom, box.bottom) - math.max(prev.top, box.top);
      if (overlap >= 0.5 * math.min(prev.height, box.height)) {
        groups.last.addAll(members);
        groupBoxes.last = _union(prev, box);
        lastKey = key;
        continue;
      }
    }
    groups.add(List.of(members));
    groupBoxes.add(box);
    lastKey = key;
  }

  final groupOf = <int, int>{};
  for (var g = 0; g < groups.length; g++) {
    for (final i in groups[g]) {
      groupOf[i] = g;
    }
  }

  // 3. Küçük vuruşlar yazılış sırasındaki komşu harfin satırına.
  bool near(int small, int body) {
    final a = boxes[small], b = boxes[body];
    final dx = math.max(0.0, math.max(a.left - b.right, b.left - a.right));
    final dy = math.max(0.0, math.max(a.top - b.bottom, b.top - a.bottom));
    return dx <= median * 1.5 && dy <= spacing;
  }

  for (var i = 0; i < drawn.length; i++) {
    if (bodySet.contains(i)) continue;

    int? target;
    for (var j = i - 1; j >= 0; j--) {
      if (!bodySet.contains(j)) continue;
      if (near(i, j)) target = groupOf[j];
      break;
    }
    if (target == null) {
      for (var j = i + 1; j < drawn.length; j++) {
        if (!bodySet.contains(j)) continue;
        if (near(i, j)) target = groupOf[j];
        break;
      }
    }
    target ??= _nearestGroup(boxes[i], groupBoxes);
    groups[target].add(i);
  }

  return [
    for (final line in groups)
      InkLine(
        (line.toList()..sort((a, b) => boxes[a].left.compareTo(boxes[b].left)))
            .map((i) => drawn[i])
            .toList(),
        line.map((i) => boxes[i]).reduce(_union),
      ),
  ];
}

/// Vuruşun noktalarının en çok düştüğü çizgi aralığı.
int _bandOf(List<Offset> stroke, double spacing) {
  final counts = <int, int>{};
  for (final p in stroke) {
    final band = (p.dy / spacing).floor();
    counts[band] = (counts[band] ?? 0) + 1;
  }
  var best = counts.keys.first;
  counts.forEach((band, n) {
    if (n > counts[best]!) best = band;
  });
  return best;
}

/// Sırada komşu harf bulunamayan küçük vuruş için: dikeyde en yakın satır.
int _nearestGroup(Rect box, List<Rect> groups) {
  var best = 0;
  var bestDistance = double.infinity;
  for (var g = 0; g < groups.length; g++) {
    final r = groups[g];
    final y = box.center.dy;
    final d = y < r.top ? r.top - y : (y > r.bottom ? y - r.bottom : 0.0);
    if (d < bestDistance) {
      bestDistance = d;
      best = g;
    }
  }
  return best;
}

Rect _union(Rect a, Rect b) => a.expandToInclude(b);

Rect _boundsOf(List<Offset> stroke) {
  var left = stroke.first.dx, right = stroke.first.dx;
  var top = stroke.first.dy, bottom = stroke.first.dy;

  for (final p in stroke) {
    if (p.dx < left) left = p.dx;
    if (p.dx > right) right = p.dx;
    if (p.dy < top) top = p.dy;
    if (p.dy > bottom) bottom = p.dy;
  }

  return Rect.fromLTRB(left, top, right, bottom);
}

/// Ortanca yükseklik — ortalama değil.
///
/// Ortalama, tek bir uzun alt çizgiyle ya da sayfayı bölen bir çizgiyle
/// savrulur. Ortanca, "bu sayfadaki tipik harf ne kadar iri" sorusunun
/// gürültüye dayanıklı yanıtı.
double _medianHeight(List<Rect> boxes) {
  final heights = boxes.map((b) => b.height).toList()..sort();
  final mid = heights.length ~/ 2;

  final median = heights.length.isOdd
      ? heights[mid]
      : (heights[mid - 1] + heights[mid]) / 2;

  // Yalnız nokta koyulmuş bir sayfada ortanca sıfır çıkar; o zaman gruplama
  // toleranssız kalır ve her nokta kendi satırı olur. Küçük bir taban koyuyoruz.
  return median <= 0 ? 8.0 : median;
}
