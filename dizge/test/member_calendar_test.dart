import 'package:dizge/core/member_calendar.dart';
import 'package:dizge/core/time_grid.dart';
import 'package:dizge/data/local_store.dart';
import 'package:dizge/data/persistence_providers.dart';
import 'package:dizge/data/sync/remote_gateway.dart';
import 'package:dizge/models/group.dart';
import 'package:dizge/models/task.dart';
import 'package:dizge/screens/member_week_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// E1 — görünürlük katmanları, istemci tarafı.
///
/// Budama sunucuda (migration 07); burada istemcinin **görmediğini
/// uydurmadığı** ve gördüğünü doğru yere çizdiği sınanıyor.

final _monday = DateTime(2026, 10, 5); // Pazartesi

/// Sunucunun `member_calendar`'dan döndürdüğü biçimde bir satır.
Map<String, dynamic> _row({
  String userId = 'u-veli',
  String id = 't1',
  String level = 'busy_only',
  String? title,
  double startHour = 10,
  double duration = 1,
  String date = '2026-10-06',
  Map<String, dynamic>? repeat,
  String? body,
}) => {
  'user_id': userId,
  'id': id,
  'level': level,
  'payload': {
    'kind': 'task',
    'id': id,
    'startHour': startHour,
    'durationHours': duration,
    'date': date,
    'repeat': ?repeat,
    'title': ?title,
    'body': ?body,
  },
};

MemberTask _entry(Map<String, dynamic> row) => MemberTask.fromRow(row);

void main() {
  group('düzey', () {
    test('bilinmeyen ya da eksik düzey en kapalısına düşer', () {
      expect(VisibilityLevel.fromWire(null), VisibilityLevel.busyOnly);
      expect(VisibilityLevel.fromWire('herkes'), VisibilityLevel.busyOnly);
      expect(
        VisibilityLevel.fromWire('full_transparency'),
        VisibilityLevel.full,
      );
    });

    test('göç çalışmadan gelen üyelik satırı "gizli" sayılır', () {
      final m = GroupMember.fromRow({'user_id': 'u1', 'role': 'member'});
      expect(m.visibility, VisibilityLevel.busyOnly);
    });
  });

  group('MemberTask', () {
    test('başlık gelmediyse meşgul; ayrıntı yok', () {
      final e = _entry(_row());
      expect(e.hasTitle, isFalse);
      expect(e.hasDetails, isFalse);
      expect(e.task.startHour, 10);
    });

    test('başlık düzeyi: başlık var, ayrıntı yok', () {
      final e = _entry(_row(level: 'titles_only', title: 'Ders'));
      expect(e.hasTitle, isTrue);
      expect(e.hasDetails, isFalse);
    });

    test('tam açıklık: ayrıntı var', () {
      final e = _entry(
        _row(level: 'full_transparency', title: 'Ders', body: 'not'),
      );
      expect(e.hasDetails, isTrue);
      expect(e.task.note, 'not');
    });

    test('düzey "açık" dese bile başlık gelmediyse meşgul kalır', () {
      // İstemci görmediği bir başlığı uydurmaz.
      final e = _entry(_row(level: 'full_transparency'));
      expect(e.hasTitle, isFalse);
      expect(e.hasDetails, isFalse);
    });

    test('meşgul iş önbelleğe başlıksız yazılır', () {
      final row = _entry(_row()).toRow();
      expect((row['payload'] as Map).containsKey('title'), isFalse);
      expect(MemberTask.fromRow(row).hasTitle, isFalse);
    });
  });

  group('bloklar', () {
    test('tek seferlik iş yalnız kendi gününde', () {
      final entries = [_entry(_row())];
      expect(memberBlocksOn(entries, DateTime(2026, 10, 6)), hasLength(1));
      expect(memberBlocksOn(entries, DateTime(2026, 10, 7)), isEmpty);
    });

    test('haftalık tekrar kuralla açılır', () {
      final entries = [
        _entry(
          _row(
            date: '2026-09-01',
            repeat: {
              'type': 'weekly',
              'weekdays': [3],
            },
          ),
        ),
      ];
      expect(memberBlocksOn(entries, DateTime(2026, 10, 7)), hasLength(1));
      expect(memberBlocksOn(entries, DateTime(2026, 10, 8)), isEmpty);
    });

    test('süresiz iş en az çeyrek saat yer kaplar', () {
      final b = memberBlocksOn([
        _entry(_row(duration: 0)),
      ], DateTime(2026, 10, 6)).single;
      expect(b.end - b.start, kMinBlockHours);
    });

    test('çakışanlar şeritlere ayrılır, ayrık olanlar tam genişlik', () {
      final entries = [
        _entry(_row(id: 'a', startHour: 9, duration: 2)),
        _entry(_row(id: 'b', startHour: 10, duration: 1)),
        _entry(_row(id: 'c', startHour: 14, duration: 1)),
      ];
      final blocks = memberBlocksOn(entries, DateTime(2026, 10, 6));
      final byId = {for (final b in blocks) b.entry.task.id: b};
      expect(byId['a']!.lanes, 2);
      expect(byId['b']!.lanes, 2);
      expect(byId['a']!.lane, isNot(byId['b']!.lane));
      expect(byId['c']!.lanes, 1);
      expect(byId['c']!.lane, 0);
    });

    test('boşalan şerit yeniden kullanılır', () {
      final blocks = assignLanes([
        for (final (s, e) in [(9.0, 12.0), (9.0, 10.0), (10.0, 11.0)])
          MemberBlock(
            entry: _entry(_row(id: '$s-$e')),
            start: s,
            end: e,
          ),
      ]);
      expect(blocks.map((b) => b.lane), [0, 1, 1]);
      expect(blocks.every((b) => b.lanes == 2), isTrue);
    });
  });

  group('önbellek', () {
    test('çekim düşerse aynı haftanın önbelleği "eski" olarak gelir', () async {
      final store = InMemoryStore();
      final gateway = _Gateway()..rows = [_row()];
      final c = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(store),
          remoteGatewayProvider.overrideWithValue(gateway),
        ],
      );
      addTearDown(c.dispose);
      final q = (groupId: 'g1', monday: _monday);

      final fresh = await c.read(memberCalendarProvider(q).future);
      expect(fresh.stale, isFalse);
      expect(fresh.entries, hasLength(1));

      gateway.fail = true;
      c.invalidate(memberCalendarProvider(q));
      final stale = await c.read(memberCalendarProvider(q).future);
      expect(stale.stale, isTrue);
      expect(stale.entries.single.hasTitle, isFalse);
    });

    test('başka haftanın önbelleği bu haftaymış gibi gösterilmez', () {
      final store = InMemoryStore();
      expect(readMemberCalendarCache(store, 'g1', _monday), isNull);
    });

    test('gateway aralığı pazartesiden pazara ister', () async {
      final gateway = _Gateway();
      final c = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(InMemoryStore()),
          remoteGatewayProvider.overrideWithValue(gateway),
        ],
      );
      addTearDown(c.dispose);
      await c.read(
        memberCalendarProvider((groupId: 'g1', monday: _monday)).future,
      );
      expect(gateway.lastRange, (_monday, DateTime(2026, 10, 11)));
    });
  });

  group('blok görünümü', () {
    Future<void> pump(WidgetTester tester, MemberTask e) async {
      final block = MemberBlock(entry: e, start: 10, end: 11);
      await tester.pumpWidget(
        testApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 120,
                height: 60,
                child: MemberBlockTile(block: block),
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('meşgul blok gri, "Meşgul" yazar ve dokunulamaz', (
      tester,
    ) async {
      await pump(tester, _entry(_row()));
      expect(find.text('Meşgul'), findsOneWidget);
      expect(
        find.ancestor(
          of: find.text('Meşgul'),
          matching: find.byType(IgnorePointer),
        ),
        findsWidgets,
      );
    });

    testWidgets('tam açık blok dokununca ayrıntıyı açar', (tester) async {
      await pump(
        tester,
        _entry(_row(level: 'full_transparency', title: 'Ders', body: 'Kat 3')),
      );
      expect(find.text('Meşgul'), findsNothing);
      await tester.tap(find.text('Ders'));
      await tester.pumpAndSettle();
      expect(find.text('Kat 3'), findsOneWidget);
    });
  });

  test('mondayOf haftanın pazartesisini verir', () {
    expect(mondayOf(DateTime(2026, 10, 11, 15)), _monday);
    expect(mondayOf(_monday), _monday);
    expect(Task.dayKey(_monday).weekday, DateTime.monday);
  });
}

class _Gateway extends NoopRemoteGateway {
  List<Map<String, dynamic>> rows = const [];
  bool fail = false;
  (DateTime, DateTime)? lastRange;

  @override
  Future<List<MemberTask>> fetchMemberCalendar(
    String groupId,
    DateTime from,
    DateTime to,
  ) async {
    lastRange = (from, to);
    if (fail) throw Exception('çevrimdışı');
    return [for (final r in rows) MemberTask.fromRow(r)];
  }
}
