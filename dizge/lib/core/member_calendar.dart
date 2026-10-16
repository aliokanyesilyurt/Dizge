import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/app_store.dart';
import '../data/local_store.dart';
import '../data/persistence_providers.dart';
import '../data/sync/remote_gateway.dart';
import '../models/group.dart';
import '../models/node.dart';
import '../models/task.dart';
import '../models/task_proposal.dart';
import 'overlap.dart';

/// Üye takviminin yerel önbelleği; grup başına tek anahtar (son çekilen hafta).
const String kMemberCalendarCachePrefix = 'memberCalendar.';

/// Bir grubun bir haftası. Kayıt (record) olduğu için değer eşitliği var:
/// aynı hafta iki kez istenince sağlayıcı ikinci bir çekim yapmaz.
typedef MemberWeekQuery = ({String groupId, DateTime monday});

/// Bir haftanın üye takvimi.
@immutable
class MemberCalendar {
  const MemberCalendar({
    required this.entries,
    required this.fetchedAt,
    this.stale = false,
  });

  final List<MemberTask> entries;

  /// Sunucudan en son ne zaman geldi.
  final DateTime fetchedAt;

  /// Sunucuya ulaşılamadı; gösterilen son bilinen hâl (E1: "son güncelleme").
  final bool stale;

  /// Bir üyenin o günkü saatli blokları.
  List<MemberBlock> blocksOn(String userId, DateTime day) =>
      memberBlocksOn(entries.where((e) => e.userId == userId), day);
}

/// Izgaraya çizilecek tek bir blok: hangi iş, hangi saatte, ne kadar.
@immutable
class MemberBlock {
  const MemberBlock({
    required this.entry,
    required this.start,
    required this.end,
    this.lane = 0,
    this.lanes = 1,
    this.proposal,
  });

  final MemberTask entry;

  /// Doluysa bu blok takvimdeki bir iş değil, bekleyen bir öneri (E3).
  final TaskProposal? proposal;
  final double start;
  final double end;

  /// Çakışan blokların yan yana dizilişi: kaçıncı şerit, kaç şerit var.
  final int lane;
  final int lanes;

  MemberBlock withLane(int lane, int lanes) => MemberBlock(
    entry: entry,
    start: start,
    end: end,
    lane: lane,
    lanes: lanes,
    proposal: proposal,
  );
}

/// Süresiz işler bir **an**: ızgarada görünmesi için en az bu kadar yer
/// kaplar.
const double kMinBlockHours = 0.25;

/// O günün saatli blokları, çakışanlar şeritlere dağıtılmış.
///
/// Saf fonksiyon: ızgara da, ileride ortak boş saat motoru (E2) da aynı
/// kapıdan geçsin diye burada.
List<MemberBlock> memberBlocksOn(Iterable<MemberTask> entries, DateTime day) {
  final blocks = <MemberBlock>[];
  for (final e in entries) {
    if (!e.task.occursOn(day)) continue;
    // Bölünmüş işin her parçası ayrı blok: aradaki saat boş görünür.
    if (e.task.hasGaps) {
      for (final (from, to) in e.task.segments) {
        blocks.add(MemberBlock(entry: e, start: from, end: to));
      }
      continue;
    }
    for (final h in e.task.occurrenceHours) {
      final dur = e.task.durationHours < kMinBlockHours
          ? kMinBlockHours
          : e.task.durationHours;
      blocks.add(
        MemberBlock(entry: e, start: h, end: (h + dur).clamp(0.0, 24.0)),
      );
    }
  }
  blocks.sort((a, b) => a.start.compareTo(b.start));
  return assignLanes(blocks);
}

/// Üyenin o günkü blokları ve ona yaptığım bekleyen öneriler, tek şerit
/// yerleşiminde (E3). Öneri dolu saate de bırakılabiliyor; çakışınca
/// takvimdeki işle yan yana durur, üstüne binmez.
List<MemberBlock> blocksWithProposals(
  Iterable<MemberTask> entries,
  Iterable<TaskProposal> proposals,
  DateTime day,
) {
  final blocks = [
    ...memberBlocksOn(entries, day),
    for (final p in proposals)
      if (p.task.occursOn(day) && p.task.startHour != null)
        MemberBlock(
          entry: MemberTask(
            userId: p.toUser,
            level: VisibilityLevel.full,
            task: p.task,
            hasTitle: true,
          ),
          start: p.task.startHour!,
          end:
              (p.task.startHour! +
                      (p.task.durationHours < kMinBlockHours
                          ? kMinBlockHours
                          : p.task.durationHours))
                  .clamp(0.0, 24.0),
          proposal: p,
        ),
  ]..sort((a, b) => a.start.compareTo(b.start));
  return assignLanes(blocks);
}

/// Çakışan blokları şeritlere dağıtır.
///
/// Birbirine değen bloklar bir **küme** oluşturur; kümedeki her blok, boşalmış
/// ilk şeride oturur ve kümenin şerit sayısını paylaşır. Girdi başlangıca göre
/// sıralı olmalı.
List<MemberBlock> assignLanes(List<MemberBlock> sorted) {
  final out = <MemberBlock>[];
  var cluster = <MemberBlock>[];
  var laneEnds = <double>[];
  var clusterEnd = double.negativeInfinity;

  void flush() {
    final n = laneEnds.length;
    out.addAll(cluster.map((b) => b.withLane(b.lane, n)));
    cluster = [];
    laneEnds = [];
  }

  for (final b in sorted) {
    if (cluster.isNotEmpty && b.start >= clusterEnd) {
      flush();
      clusterEnd = double.negativeInfinity;
    }
    var lane = laneEnds.indexWhere((end) => end <= b.start);
    if (lane == -1) {
      lane = laneEnds.length;
      laneEnds.add(b.end);
    } else {
      laneEnds[lane] = b.end;
    }
    cluster.add(b.withLane(lane, 0));
    if (b.end > clusterEnd) clusterEnd = b.end;
  }
  if (cluster.isNotEmpty) flush();
  return out;
}

/// Bir grubun bir haftasındaki üye takvimi.
///
/// Çevrimiçiyken sunucudan çeker ve önbelleğe yazar; çekim düşerse aynı
/// haftanın önbelleğini `stale` olarak döndürür. Önbellekte o hafta yoksa
/// hata yükselir — başka bir haftanın verisini bu haftaymış gibi göstermek,
/// tek seferlik işleri sessizce kaybettirirdi.
final memberCalendarProvider = FutureProvider.autoDispose
    .family<MemberCalendar, MemberWeekQuery>((ref, q) async {
      final gateway = ref.watch(remoteGatewayProvider);
      final store = ref.watch(localStoreProvider);
      final from = Task.dayKey(q.monday);
      final to = from.add(const Duration(days: 6));
      try {
        final entries = await gateway.fetchMemberCalendar(q.groupId, from, to);
        final now = DateTime.now();
        await _writeCache(store, q.groupId, from, now, entries);
        return MemberCalendar(entries: entries, fetchedAt: now);
      } catch (e) {
        final cached = readMemberCalendarCache(store, q.groupId, from);
        if (cached != null) return cached;
        rethrow;
      }
    });

Future<void> _writeCache(
  LocalStore store,
  String groupId,
  DateTime monday,
  DateTime fetchedAt,
  List<MemberTask> entries,
) async {
  try {
    await store.writeString(
      '$kMemberCalendarCachePrefix$groupId',
      jsonEncode({
        'monday': dateToKey(monday),
        'fetchedAt': fetchedAt.toIso8601String(),
        'rows': [for (final e in entries) e.toRow()],
      }),
    );
  } catch (_) {
    // Önbellek bir kolaylık; yazılamaması ekranı düşürmemeli.
  }
}

/// [monday] haftasının önbelleği; yoksa ya da başka haftaysa null.
MemberCalendar? readMemberCalendarCache(
  LocalStore store,
  String groupId,
  DateTime monday,
) {
  try {
    final raw = store.readString('$kMemberCalendarCachePrefix$groupId');
    if (raw == null || raw.isEmpty) return null;
    final j = jsonDecode(raw) as Map<String, dynamic>;
    if (j['monday'] != dateToKey(monday)) return null;
    return MemberCalendar(
      entries: [
        for (final r in j['rows'] as List)
          MemberTask.fromRow((r as Map).cast<String, dynamic>()),
      ],
      fetchedAt: DateTime.parse(j['fetchedAt'] as String),
      stale: true,
    );
  } catch (_) {
    return null;
  }
}

// --- Ortak boş saat (E2) -----------------------------------------------------

/// Bu kadar günü aşan aralık ayrı bir isolate'te hesaplanır.
///
/// Bir hafta için hesap birkaç yüz tamsayı işlemi; isolate açmak bundan
/// pahalı. Web'de zaten isolate yok, `compute` orada ana iş parçacığında
/// koşar — hesap küçük olduğu için sorun değil (plan §5).
const int kIsolateDays = 31;

/// İşlerin [monday]'den başlayan [days] gündeki meşgul aralıkları.
///
/// Süresiz iş bir **an**dır, kimseyi meşgul etmez; saatsiz iş de öyle.
List<BusySpan> busySpansFor(
  Iterable<Task> tasks,
  DateTime monday, {
  int days = 7,
}) {
  final spans = <BusySpan>[];
  for (var d = 0; d < days; d++) {
    final day = monday.add(Duration(days: d));
    for (final t in tasks) {
      if (!t.hasDuration || !t.occursOn(day)) continue;
      // Ara meşgul değil: ortak boş saat orada da bulunabilsin.
      if (t.hasGaps) {
        for (final (from, to) in t.segments) {
          spans.add(BusySpan(d, from, to));
        }
        continue;
      }
      for (final h in t.occurrenceHours) {
        spans.add(BusySpan(d, h, h + t.durationHours));
      }
    }
  }
  return spans;
}

/// Meşgul aralıklardan ortak boşluklar; büyük aralıkta isolate'te.
Future<List<FreeSlot>> computeFreeSlots(List<BusySpan> spans, int days) {
  final job = (spans: spans, days: days);
  return days > kIsolateDays
      ? compute(freeSlotsFor, job)
      : Future.value(freeSlotsFor(job));
}

/// Bir grubun bir haftasında herkesin boş olduğu saatler, gün gün (0 = Pzt).
///
/// Meşguliyet üç kaynaktan: diğer üyelerin kişisel takvimi (sunucuda
/// budanmış, E1), benim kişisel işlerim ve bu grubun ortak işleri — ortak
/// takvimdeki bir toplantı herkesi meşgul eder. Başka grupların işleri
/// sayılmaz: onları diğer üyeler de görmüyor, hesap iki yöne eşit kalsın.
final groupFreeTimeProvider = FutureProvider.autoDispose
    .family<List<List<FreeSlot>>, MemberWeekQuery>((ref, q) async {
      final monday = Task.dayKey(q.monday);
      final store = ref.watch(appStoreProvider);
      final calendar = await ref.watch(memberCalendarProvider(q).future);

      final mine = store.tasks.where(
        (t) => t.groupId == null || t.groupId == q.groupId,
      );
      final spans = [
        ...busySpansFor(calendar.entries.map((e) => e.task), monday),
        ...busySpansFor(mine, monday),
      ];
      final slots = await computeFreeSlots(spans, 7);
      return [
        for (var d = 0; d < 7; d++)
          [
            for (final s in slots)
              if (s.day == d) s,
          ],
      ];
    });

/// Haftalık ızgaranın "Boş" anahtarı. Kalıcı değil: her açılışta kapalı,
/// çünkü açık kalırsa grup takvimi kendi işlerinden çok boşlukları gösterir.
final freeTimeVisibleProvider = StateProvider<bool>((ref) => false);
