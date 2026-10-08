import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/local_store.dart';
import '../data/persistence_providers.dart';
import '../data/sync/remote_gateway.dart';
import '../models/group.dart';
import '../models/node.dart';
import '../models/task.dart';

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
  });

  final MemberTask entry;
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
