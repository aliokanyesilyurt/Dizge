/// Kalem modunun **saf** kuralları (kalem planı K1, K3, K5).
///
/// Burada widget yok: öbeğin ne zaman kapandığı, yazının hangi saate ve ne
/// kadar süreye denk geldiği, bir çizginin yazı mı yoksa işaret mi olduğu
/// gerçek bir kalem olmadan, milisaniyede koşan testlerle doğrulanır.
library;

import 'dart:math' as math;
import 'dart:ui' show Offset, Rect;

import 'time_grid.dart';

/// Öbek bu kadar süre yeni vuruş gelmezse kapanır ve okunur (plan §5).
const Duration kInkIdle = Duration(milliseconds: 700);

/// Yeni vuruş öbeğin kutusundan bu kadar uzağa düşerse öbek kapanır.
///
/// Aynı satırdaki iki kelimenin arası bundan kısadır; ekranın başka bir
/// köşesine yazmak ise yeni bir yazıdır.
const double kInkChunkGap = 96;

/// Vuruşları saran kutu. Boş listede [Rect.zero].
Rect inkBounds(Iterable<List<Offset>> strokes) {
  double? l, t, r, b;
  for (final s in strokes) {
    for (final p in s) {
      l = l == null ? p.dx : math.min(l, p.dx);
      t = t == null ? p.dy : math.min(t, p.dy);
      r = r == null ? p.dx : math.max(r, p.dx);
      b = b == null ? p.dy : math.max(b, p.dy);
    }
  }
  if (l == null) return Rect.zero;
  return Rect.fromLTRB(l, t!, r!, b!);
}

/// [next] noktasında başlayan vuruş açık öbeğe katılmaz mı.
///
/// İki sebeple yeni öbek açılır: vuruş başka bir hedefe düştü
/// ([targetChanged]) ya da öbeğin kutusundan [kInkChunkGap]'ten uzakta.
bool inkStartsNewChunk(Rect chunk, Offset next, {bool targetChanged = false}) {
  if (targetChanged) return true;
  final grown = chunk.inflate(kInkChunkGap);
  return !grown.contains(next);
}

/// Öbek yazı sayılmayacak kadar küçük mü: kazara değen tek nokta.
///
/// Böyle bir öbek tanımaya gönderilmez; boş bir önizleme açmak, kullanıcıyı
/// hiç istemediği bir şeyi iptal etmeye zorlardı.
bool inkIsStray(List<List<Offset>> strokes) {
  if (strokes.length != 1) return false;
  final box = inkBounds(strokes);
  return box.width < 6 && box.height < 6;
}

/// Haftalık ızgaraya yazılan yazının saati ve süresi (plan §6).
typedef InkSlot = ({double start, double duration});

/// Yazının kapladığı dikey alandan iş saati çıkarır.
///
/// - Başlangıç: yazının tepesi, **yarım saate aşağı** yuvarlanır. 14:00
///   hücresinin üst yarısına yazmak 14:00, alt yarısına yazmak 14:30.
/// - Süre: yazının dikey boyu, 15 dakikaya yuvarlanır, en az 30 dakika.
///   İki saatlik alana yazmak iki saatlik iş demek.
/// - Parmakla yazınca ([finger]) süre 1 saat: parmak yazısı iri ve
///   boyu bir şey anlatmıyor (§4a).
/// - İş günün sonunu aşmaz; başlangıç geriye kayar.
InkSlot inkTimedSlot({
  required double top,
  required double bottom,
  required GridMetrics metrics,
  bool finger = false,
}) {
  final rawStart = metrics.hourAt(top);
  final start = (rawStart * 2).floorToDouble() / 2;
  double duration;
  if (finger) {
    duration = 1;
  } else {
    final end = metrics.hourAt(bottom);
    duration = math.max(0.5, snapHour(end - start));
  }
  duration = math.min(duration, metrics.dayEnd - metrics.dayStart);
  final clamped = clampStartWithin(
    start,
    duration,
    dayStart: metrics.dayStart,
    dayEnd: metrics.dayEnd,
  );
  return (start: clamped, duration: duration);
}

/// Yazı değil işaret: tanımaya gitmeden önce ayıklanır (plan §7).
enum InkGesture {
  /// Bloğun üstünü çizmek: işi tamamlar.
  strike,

  /// Bloğu karalamak: işi havuza gönderir (rutinde o günü atlar).
  scribble,
}

/// Tek vuruşluk öbek bir işaret mi. [target] işaretin düştüğü bloğun kutusu,
/// vuruşla aynı koordinatta.
///
/// - **Üstünü çizmek:** tek, yataya yakın (boyu eninin üçte birinden az)
///   ve bloğun genişliğinin en az %60'ını kesen çizgi.
/// - **Karalamak:** kısa bir alanda en az 4 kez yön değiştiren çizgi.
///
/// İkisi de değilse null: yazıdır.
InkGesture? classifyInkGesture(List<List<Offset>> strokes, Rect target) {
  if (strokes.length != 1) return null;
  final stroke = strokes.single;
  if (stroke.length < 3) return null;
  final box = inkBounds(strokes);

  if (_reversals(stroke) >= 4 && box.width <= target.width * 1.5) {
    return InkGesture.scribble;
  }

  final horizontal = box.height < box.width / 3;
  if (horizontal && box.width >= target.width * 0.6) {
    return InkGesture.strike;
  }
  return null;
}

/// Yatay yön değişimi sayısı. Titreme sayılmasın diye her yön en az
/// [minRun] piksel sürmeli.
int _reversals(List<Offset> stroke, {double minRun = 8}) {
  var count = 0;
  var dir = 0; // -1 sola, 1 sağa
  var anchor = stroke.first.dx;
  for (final p in stroke.skip(1)) {
    final delta = p.dx - anchor;
    if (delta.abs() < minRun) continue;
    final d = delta.sign.toInt();
    if (dir != 0 && d != dir) count++;
    dir = d;
    anchor = p.dx;
  }
  return count;
}

/// Tanınan satırları tek başlığa çevirir: boşlar düşer, fazla boşluk
/// sadeleşir.
String inkTitle(List<String> lines) => lines
    .map((l) => l.trim())
    .where((l) => l.isNotEmpty)
    .join(' ')
    .replaceAll(RegExp(r'\s+'), ' ');
