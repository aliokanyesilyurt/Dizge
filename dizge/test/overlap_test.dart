import 'package:dizge/core/member_calendar.dart';
import 'package:dizge/core/overlap.dart';
import 'package:dizge/core/time_grid.dart';
import 'package:dizge/data/app_store.dart';
import 'package:dizge/data/local_store.dart';
import 'package:dizge/data/persistence_providers.dart';
import 'package:dizge/data/sync/remote_gateway.dart';
import 'package:dizge/models/group.dart';
import 'package:dizge/models/task.dart';
import 'package:dizge/screens/week/week_header_bar.dart';
import 'package:dizge/screens/week_view_screen.dart';
import 'package:dizge/theme.dart';
import 'package:dizge/widgets/week_grid/free_band.dart';
import 'package:dizge/widgets/week_time_grid.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// E2 — ortak boş saat motoru.

final _monday = DateTime(2026, 10, 5);

Task _task({
  required double start,
  double duration = 1,
  int day = 1,
  String? groupId,
  Repeat repeat = const Repeat(RepeatType.once),
}) => Task(
  title: 'iş',
  color: const Color(0xFF38BDF8),
  date: _monday.add(Duration(days: day)),
  startHour: start,
  durationHours: duration,
  repeat: repeat,
  groupId: groupId,
);

void main() {
  setUp(TaskRepository.all.clear);

  group('başlık sığar', _noOverflowInGroupContext);

  group('motor', () {
    test('hiç meşguliyet yoksa bütün pencere boş', () {
      expect(freeSlots(const [], days: 2), const [
        FreeSlot(0, 9, 22),
        FreeSlot(1, 9, 22),
      ]);
    });

    test('meşgul aralık pencereyi ikiye böler', () {
      expect(freeSlots(const [BusySpan(0, 10, 11)], days: 1), const [
        FreeSlot(0, 9, 10),
        FreeSlot(0, 11, 22),
      ]);
    });

    test('kısmen dolu dilim dolu sayılır', () {
      // 09:10'da biten iş 09:00–09:15 dilimini kapatır.
      final slots = freeSlots(const [BusySpan(0, 8, 9 + 10 / 60)], days: 1);
      expect(slots.first.start, 9.25);
    });

    test('30 dakikadan kısa boşluk önerilmez', () {
      final slots = freeSlots(const [
        BusySpan(0, 9, 10),
        BusySpan(0, 10.25, 22),
      ], days: 1);
      expect(slots, isEmpty);
    });

    test('pencere dışındaki boşluk önerilmez', () {
      final slots = freeSlots(const [BusySpan(0, 9, 22)], days: 1);
      expect(slots, isEmpty);
    });

    test('kelime sınırlarındaki dilimler ayrı ayrı işaretlenir', () {
      // 31/32 ve 63/64: birinci-ikinci ve ikinci-üçüncü kelime sınırı.
      for (final slot in [31, 32, 63, 64, 95]) {
        final mask = BusyMask(1)
          ..mark(0, slot / kSlotsPerHour, (slot + 1) / kSlotsPerHour);
        for (var s = 0; s < kSlotsPerDay; s++) {
          expect(mask.isBusy(0, s), s == slot, reason: 'dilim $slot / $s');
        }
      }
    });

    test('günler birbirini etkilemez; aralık dışı gün yok sayılır', () {
      final slots = freeSlots(const [
        BusySpan(1, 9, 22),
        BusySpan(5, 9, 22),
        BusySpan(-1, 9, 22),
      ], days: 2);
      expect(slots, const [FreeSlot(0, 9, 22)]);
    });

    test('uzun aralık isolate yolundan aynı sonucu verir', () async {
      final spans = [
        for (var d = 0; d < 40; d++) BusySpan(d, 12 + (d % 3), 14),
      ];
      final viaIsolate = await computeFreeSlots(spans, 40);
      expect(viaIsolate, freeSlots(spans, days: 40));
    });
  });

  group('meşguliyet', () {
    test('süresiz ve saatsiz işler kimseyi meşgul etmez', () {
      final spans = busySpansFor([
        _task(start: 10, duration: 0),
        Task(
          title: 'saatsiz',
          color: const Color(0xFF38BDF8),
          date: _monday.add(const Duration(days: 1)),
        ),
        _task(start: 14),
      ], _monday);
      expect(spans.map((s) => (s.day, s.start, s.end)), [(1, 14.0, 15.0)]);
    });

    test('tekrarlayan iş her gününde açılır', () {
      final spans = busySpansFor([
        _task(start: 8, day: 0, repeat: const Repeat(RepeatType.daily)),
      ], _monday);
      expect(spans.map((s) => s.day), [0, 1, 2, 3, 4, 5, 6]);
    });
  });

  test('grubun haftası: üyeler + benim işlerim + grubun işleri', () async {
    final gateway = _Gateway()
      ..rows = [
        {
          'user_id': 'u-veli',
          'id': 'v1',
          'level': 'busy_only',
          'payload': {
            'kind': 'task',
            'startHour': 10,
            'durationHours': 2,
            'date': '2026-10-06',
          },
        },
      ];
    final c = ProviderContainer(
      overrides: [
        localStoreProvider.overrideWithValue(InMemoryStore()),
        remoteGatewayProvider.overrideWithValue(gateway),
      ],
    );
    addTearDown(c.dispose);
    final store = c.read(appStoreProvider);
    store.addTask(_task(start: 14)); // kişisel
    store.addTask(_task(start: 18, groupId: 'g1')); // bu grubun
    store.addTask(_task(start: 20, groupId: 'g2')); // başka grubun: sayılmaz

    final week = await c.read(
      groupFreeTimeProvider((groupId: 'g1', monday: _monday)).future,
    );
    expect(week[1], const [
      FreeSlot(1, 9, 10),
      FreeSlot(1, 12, 14),
      FreeSlot(1, 15, 18),
      FreeSlot(1, 19, 22),
    ]);
    expect(week[0], const [FreeSlot(0, 9, 22)]);
  });

  group('arayüz', () {
    Widget header({bool? freeTimeOn, ValueChanged<bool>? onChanged}) =>
        WeekHeaderBar(
          rangeLabel: '5 – 11 Ekim 2026',
          offsetLabel: 'Bu hafta',
          isCurrentWeek: true,
          density: GridDensity.cozy,
          energy: null,
          onPrevious: () {},
          onNext: () {},
          onToday: () {},
          onDensityChanged: (_) {},
          onEnergyChanged: (_) {},
          onCreate: () {},
          rescuableCount: 0,
          onRescue: () {},
          freeTimeOn: freeTimeOn,
          onFreeTimeChanged: onChanged,
        );

    testWidgets('kişisel bağlamda "Boş" anahtarı yok', (tester) async {
      useScreenSize(tester, const Size(1280, 800));
      await tester.pumpWidget(testApp(home: Scaffold(body: header())));
      expect(find.text('Boş'), findsNothing);
    });

    testWidgets('grup bağlamında anahtar görünür ve çevrilir', (tester) async {
      useScreenSize(tester, const Size(1280, 800));
      bool? got;
      await tester.pumpWidget(
        testApp(
          home: Scaffold(
            body: header(freeTimeOn: false, onChanged: (v) => got = v),
          ),
        ),
      );
      await tester.tap(find.text('Boş'));
      expect(got, isTrue);
    });

    testWidgets('390 px telefonda grup başlığı taşmaz', (tester) async {
      useScreenSize(tester, const Size(390, 844));
      await tester.pumpWidget(
        testApp(home: Scaffold(body: header(freeTimeOn: true))),
      );
      expect(tester.takeException(), isNull);
      expect(find.byTooltip('Ortak boş saatleri gizle'), findsOneWidget);
    });

    testWidgets('ızgara boşlukları bant olarak çizer', (tester) async {
      tester.view.physicalSize = const Size(800, 600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        testApp(
          home: Scaffold(
            body: WeekTimeGrid(
              monday: _monday,
              tasksByDay: List.generate(7, (_) => const <Task>[]),
              metrics: const GridMetrics(hourHeight: 48),
              today: _monday,
              onTapTask: (_, _) {},
              onTapEmpty: (_, _) {},
              onToggleDone: (_, _, _) {},
              onMove: (_, _, _) {},
              onResize: (_, _) {},
              onDuplicate: (_, _) {},
              onDelete: (_, _) {},
              freeSlots: [
                const [FreeSlot(0, 9, 10), FreeSlot(0, 12, 14)],
                for (var i = 1; i < 7; i++) const <FreeSlot>[],
              ],
            ),
          ),
        ),
      );
      // `pumpAndSettle` değil: bant sürekli nefes alıyor.
      await tester.pump();
      expect(find.byType(FreeBand), findsNWidgets(2));
    });
  });
}

class _Gateway extends NoopRemoteGateway {
  List<Map<String, dynamic>> rows = const [];

  @override
  Future<List<MemberTask>> fetchMemberCalendar(
    String groupId,
    DateTime from,
    DateTime to,
  ) async => [for (final r in rows) MemberTask.fromRow(r)];
}

/// Grup bağlamında haftalık başlık, gerçek ekranın içinde hiçbir genişlikte
/// taşmamalı: anahtar altıncı denetim ve başlık zaten sınırdaydı. (700 px
/// yok: kişisel bağlam da orada taşıyor, bu işten önce de öyleydi.)
void _noOverflowInGroupContext() {
  for (final size in const [
    Size(1440, 900),
    Size(1024, 768),
    Size(900, 700),
    Size(390, 844),
    Size(844, 390),
  ]) {
    testWidgets('grup bağlamı ${size.width.toInt()}×${size.height.toInt()} '
        'taşmaz', (tester) async {
      useScreenSize(tester, size);
      await pumpApp(
        tester,
        const WeekViewScreen(),
        seed: (store) => store.activeGroupId = 'g1',
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(FreeBand), findsNothing);
      expect(
        find.byTooltip('Herkesin boş olduğu saatleri göster (09–22)'),
        findsOneWidget,
      );
    });
  }
}
