import 'package:dizge/core/auth_service.dart';
import 'package:dizge/core/member_calendar.dart';
import 'package:dizge/core/proposals.dart';
import 'package:dizge/core/time_grid.dart';
import 'package:dizge/data/app_store.dart';
import 'package:dizge/data/sync/remote_gateway.dart';
import 'package:dizge/models/group.dart';
import 'package:dizge/models/task.dart';
import 'package:dizge/models/task_proposal.dart';
import 'package:dizge/screens/member_week_screen.dart';
import 'package:dizge/widgets/proposal_sheets.dart';
import 'package:dizge/widgets/week_time_grid.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// E3 — görev önerme ve onay, istemci tarafı.
///
/// Yetki sunucuda (migration 08; bekçisi `backend_schema_test.dart`). Burada
/// istemcinin öneriyi takvime **koymadığı**, doğru yere çizdiği ve kararı
/// doğru kapıdan gönderdiği sınanıyor.

final _monday = DateTime(2026, 10, 5); // Pazartesi

/// Sunucunun `my_proposals`'tan döndürdüğü biçimde bir satır.
Map<String, dynamic> _row({
  String id = 'p1',
  String from = 'u-veli',
  String to = 'u-ali',
  String state = 'pending',
  String title = 'Rapor',
  double startHour = 10,
  double duration = 1,
  String date = '2026-10-06',
  String? decidedAt,
}) => {
  'id': id,
  'group_id': 'g1',
  'from_user': from,
  'to_user': to,
  'state': state,
  'created_at': '2026-10-05T08:00:00Z',
  'decided_at': decidedAt,
  'payload': {
    'kind': 'task',
    'title': title,
    'date': date,
    'startHour': startHour,
    'durationHours': duration,
    'colorHex': '#3366FF',
  },
};

TaskProposal _p({
  String id = 'p1',
  String from = 'u-veli',
  String to = 'u-ali',
  String state = 'pending',
  double startHour = 10,
}) => TaskProposal.fromRow(
  _row(id: id, from: from, to: to, state: state, startHour: startHour),
);

List<Override> _overrides(_Gateway gateway, {String me = 'u-ali'}) => [
  remoteGatewayProvider.overrideWithValue(gateway),
  authServiceProvider.overrideWithValue(
    FakeAuthService(
      user: AuthUser(id: me, email: '$me@ornek.com'),
    ),
  ),
];

void main() {
  group('model', () {
    test('satırdan okunur; kimlik takvimdeki işlerle karışmaz', () {
      final p = _p();
      expect(p.isPending, isTrue);
      expect(p.task.title, 'Rapor');
      expect(p.task.startHour, 10);
      expect(p.task.date, DateTime(2026, 10, 6));
      expect(p.task.id, 'proposal-p1');
    });

    test('bilinmeyen durum bekliyor sayılmaz', () {
      expect(ProposalState.fromWire('belki'), ProposalState.declined);
      expect(ProposalState.fromWire('moved').isDecided, isTrue);
    });

    test('gönderilen gövde yalnız beyaz listedeki alanlar', () {
      final t = Task(
        title: '  Toplantı ',
        color: Colors.blue,
        date: DateTime(2026, 10, 7),
        startHour: 14,
        durationHours: 0.5,
        groupId: 'g1',
        repeat: const Repeat(RepeatType.daily),
      )..completedOn.add(DateTime(2026, 10, 7));
      final body = TaskProposal.payloadOf(t);
      expect(body.keys.toSet(), {
        'title',
        'colorHex',
        'date',
        'startHour',
        'durationHours',
      });
      expect(body['title'], 'Toplantı');
      expect(body['date'], '2026-10-07');
    });
  });

  group('karar bildirimi', () {
    test('ilk yüklemede eski kararlar duyurulmaz', () {
      expect(
        newlyDecided(null, [_p(from: 'u-ali', state: 'accepted')], 'u-ali'),
        isEmpty,
      );
    });

    test('bekleyen önerim karara bağlanınca bir kez duyurulur', () {
      final before = [_p(from: 'u-ali', to: 'u-veli')];
      final after = [_p(from: 'u-ali', to: 'u-veli', state: 'declined')];
      expect(
        newlyDecided(before, after, 'u-ali').single.state,
        ProposalState.declined,
      );
      // Bir sonraki tazelemede artık bekleyen değildi: tekrar yok.
      expect(newlyDecided(after, after, 'u-ali'), isEmpty);
    });

    test('bana yapılan önerinin kararı bana duyurulmaz', () {
      final before = [_p()];
      final after = [_p(state: 'accepted')];
      expect(newlyDecided(before, after, 'u-ali'), isEmpty);
    });

    test('cümle kararı söyler', () {
      expect(
        decisionMessage(_p(state: 'moved'), 'Veli'),
        'Veli "Rapor" önerini başka saate aldı',
      );
    });
  });

  group('sağlayıcı', () {
    test('gelen ve giden bekleyenler ayrılır, kararlılar düşer', () async {
      final gateway = _Gateway()
        ..rows = [
          _row(id: 'gelen'),
          _row(id: 'giden', from: 'u-ali', to: 'u-veli'),
          _row(
            id: 'eski',
            state: 'declined',
            decidedAt: '2026-10-05T09:00:00Z',
          ),
        ];
      final c = ProviderContainer(overrides: _overrides(gateway));
      addTearDown(c.dispose);
      await c.read(authUserProvider.future);
      await c.read(proposalsProvider.future);

      expect(c.read(incomingProposalsProvider).map((p) => p.id), ['gelen']);
      expect(c.read(outgoingProposalsProvider).map((p) => p.id), ['giden']);
    });

    test('öneri depoya girmez: kapasite ve pasta onu saymaz', () async {
      final gateway = _Gateway()..rows = [_row()];
      final c = ProviderContainer(overrides: _overrides(gateway));
      addTearDown(c.dispose);
      await c.read(authUserProvider.future);
      await c.read(proposalsProvider.future);

      expect(c.read(incomingProposalsProvider), hasLength(1));
      expect(c.read(appStoreProvider).tasks, isEmpty);
      expect(
        c.read(appStoreProvider).tasksForDays(_monday, 7).expand((d) => d),
        isEmpty,
      );
    });

    test('kabul kararı sunucuya gider, liste hemen boşalır', () async {
      final gateway = _Gateway()..rows = [_row()];
      final c = ProviderContainer(overrides: _overrides(gateway));
      addTearDown(c.dispose);
      await c.read(authUserProvider.future);
      final p = (await c.read(proposalsProvider.future)).single;

      gateway.rows = [];
      await c
          .read(proposalsProvider.notifier)
          .accept(p, date: DateTime(2026, 10, 8), startHour: 15);

      expect(gateway.accepted, [('p1', DateTime(2026, 10, 8), 15.0)]);
      expect(c.read(incomingProposalsProvider), isEmpty);
    });

    test('sunucuya ulaşılamazsa liste boş, hata yükselmez', () async {
      final gateway = _Gateway()..fail = true;
      final c = ProviderContainer(overrides: _overrides(gateway));
      addTearDown(c.dispose);
      await c.read(authUserProvider.future);
      expect(await c.read(proposalsProvider.future), isEmpty);
    });
  });

  group('yerleşim', () {
    test('öneri dolu saatte takvimdeki işle yan yana durur', () {
      final busy = MemberTask.fromRow({
        'user_id': 'u-veli',
        'id': 't1',
        'level': 'busy_only',
        'payload': {
          'kind': 'task',
          'id': 't1',
          'startHour': 10,
          'durationHours': 1,
          'date': '2026-10-06',
        },
      });
      final blocks = blocksWithProposals(
        [busy],
        [_p(from: 'u-ali', to: 'u-veli')],
        DateTime(2026, 10, 6),
      );
      expect(blocks, hasLength(2));
      expect(blocks.map((b) => b.lanes), everyElement(2));
      expect(blocks.where((b) => b.proposal != null), hasLength(1));
    });

    test('başka güne ait öneri o güne girmez', () {
      expect(
        blocksWithProposals(const [], [_p()], DateTime(2026, 10, 7)),
        isEmpty,
      );
    });
  });

  group('ekranlar', () {
    testWidgets('haftalık ızgara öneriyi saydam blok olarak çizer', (
      tester,
    ) async {
      TaskProposal? tapped;
      final p = _p();
      await pumpApp(
        tester,
        Scaffold(
          body: WeekTimeGrid(
            monday: _monday,
            tasksByDay: List.generate(7, (_) => const []),
            metrics: const GridMetrics(hourHeight: 60),
            today: _monday,
            initialScrollHour: 9,
            onTapTask: (_, _) {},
            onTapEmpty: (_, _) {},
            onToggleDone: (_, _, _) {},
            onMove: (_, _, _) {},
            onResize: (_, _) {},
            onDuplicate: (_, _) {},
            onDelete: (_, _) {},
            proposals: [
              const [],
              [p],
              ...List.generate(5, (_) => const <TaskProposal>[]),
            ],
            onTapProposal: (x) => tapped = x,
          ),
        ),
      );

      expect(find.byKey(const ValueKey('proposal-p1')), findsOneWidget);
      final opacity = tester.widget<Opacity>(
        find.descendant(
          of: find.byType(ProposalTile),
          matching: find.byType(Opacity),
        ),
      );
      expect(opacity.opacity, kProposalOpacity);

      await tester.tap(find.text('Rapor'));
      expect(tapped?.id, 'p1');
    });

    testWidgets('karar sayfası: Kabul et sunucuya gider ve kapanır', (
      tester,
    ) async {
      final gateway = _Gateway()..rows = [_row()];
      final c = await pumpApp(
        tester,
        Scaffold(
          body: Consumer(
            builder: (context, ref, _) {
              final list = ref.watch(incomingProposalsProvider);
              return Center(
                child: TextButton(
                  onPressed: list.isEmpty
                      ? null
                      : () => showProposalDecisionSheet(context, list.single),
                  child: Text('aç ${list.length}'),
                ),
              );
            },
          ),
        ),
        overrides: _overrides(gateway),
      );
      await tester.pumpAndSettle();
      expect(c.read(incomingProposalsProvider), hasLength(1));

      await tester.tap(find.text('aç 1'));
      await tester.pumpAndSettle();
      expect(find.text('Kabul et'), findsOneWidget);
      expect(find.text('Başka saate'), findsOneWidget);
      expect(find.text('Reddet'), findsOneWidget);

      gateway.rows = [];
      await tester.tap(find.text('Kabul et'));
      await tester.pumpAndSettle();
      expect(gateway.accepted, [('p1', null, null)]);
      expect(find.text('Kabul et'), findsNothing);
      expect(find.text('aç 0'), findsOneWidget);
    });

    testWidgets('karar sayfası: Reddet gerekçesiz gider', (tester) async {
      final gateway = _Gateway()..rows = [_row()];
      await pumpApp(
        tester,
        Scaffold(
          body: Consumer(
            builder: (context, ref, _) {
              final list = ref.watch(incomingProposalsProvider);
              return TextButton(
                onPressed: list.isEmpty
                    ? null
                    : () => showProposalDecisionSheet(context, list.single),
                child: const Text('aç'),
              );
            },
          ),
        ),
        overrides: _overrides(gateway),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('aç'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reddet'));
      await tester.pumpAndSettle();
      expect(gateway.declined, ['p1']);
    });

    testWidgets('üye haftası: boş saate dokunmak öneri sayfasını açar', (
      tester,
    ) async {
      // Alçak ekran: ızgara gerçekten 08:00 hizasına kayabilsin.
      useScreenSize(tester, const Size(900, 600));
      final gateway = _Gateway();
      await pumpApp(
        tester,
        MemberWeekScreen(
          group: const Group(id: 'g1', name: 'Ekip'),
          member: const GroupMember(userId: 'u-veli', isOwner: false),
          initialMonday: _monday,
        ),
        overrides: _overrides(gateway),
      );

      // Salı sütununun ortası; ızgara 08:00 hizasında açılıyor.
      final grid = tester.getRect(find.byType(SingleChildScrollView).last);
      final col = (grid.width - 40) / 7;
      await tester.tapAt(
        Offset(grid.left + 40 + col * 1.5, grid.top + 44 * 2.2),
      );
      await tester.pumpAndSettle();

      expect(find.text('Öner'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Sunum');
      await tester.pump();
      await tester.tap(find.text('Öner'));
      await tester.pumpAndSettle();

      final (groupId, toUser, task) = gateway.proposed.single;
      expect(groupId, 'g1');
      expect(toUser, 'u-veli');
      expect(task.title, 'Sunum');
      expect(task.date, DateTime(2026, 10, 6));
      expect(task.startHour, 10);
    });

    testWidgets('üye haftası: bekleyen önerim saydam görünür', (tester) async {
      useScreenSize(tester, const Size(900, 1000));
      final gateway = _Gateway()
        ..rows = [_row(from: 'u-ali', to: 'u-veli', startHour: 9)];
      await pumpApp(
        tester,
        MemberWeekScreen(
          group: const Group(id: 'g1', name: 'Ekip'),
          member: const GroupMember(userId: 'u-veli', isOwner: false),
          initialMonday: _monday,
        ),
        overrides: _overrides(gateway),
      );
      expect(find.byKey(const ValueKey('proposal-p1')), findsOneWidget);
    });
  });
}

class _Gateway extends NoopRemoteGateway {
  List<Map<String, dynamic>> rows = const [];
  bool fail = false;
  final proposed = <(String, String, Task)>[];
  final accepted = <(String, DateTime?, double?)>[];
  final declined = <String>[];

  @override
  bool get isConfigured => true;

  @override
  Future<List<MemberTask>> fetchMemberCalendar(
    String groupId,
    DateTime from,
    DateTime to,
  ) async => const [];

  @override
  Future<List<TaskProposal>> fetchProposals() async {
    if (fail) throw Exception('çevrimdışı');
    return [for (final r in rows) TaskProposal.fromRow(r)];
  }

  @override
  Future<void> proposeTask(String groupId, String toUser, Task task) async =>
      proposed.add((groupId, toUser, task));

  @override
  Future<void> acceptProposal(
    String proposalId, {
    DateTime? date,
    double? startHour,
  }) async => accepted.add((proposalId, date, startHour));

  @override
  Future<void> declineProposal(String proposalId) async =>
      declined.add(proposalId);
}
