import 'dart:async';

import 'package:dizge/core/auth_service.dart';
import 'package:dizge/core/teams.dart';
import 'package:dizge/data/app_store.dart';
import 'package:dizge/data/sync/remote_gateway.dart';
import 'package:dizge/models/group.dart';
import 'package:dizge/models/task.dart';
import 'package:dizge/models/team.dart';
import 'package:dizge/screens/group_teams_section.dart';
import 'package:dizge/widgets/proposal_sheets.dart';
import 'package:dizge/widgets/task_editor_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// Ekipler (renk-bolum-hedef planı B1–B4). Yetki sunucuda (göç 09; bekçisi
/// `backend_schema_test.dart`); burada istemcinin doğru kapıyı çağırdığı ve
/// doğru şeyi gösterdiği sınanıyor.
class _Gateway extends NoopRemoteGateway implements TeamGateway {
  List<Team> teams = [];
  final calls = <String>[];
  final proposed = <(String, String, Task)>[];

  @override
  bool get isConfigured => true;

  @override
  Future<List<Team>> fetchTeams(String groupId) async => teams;

  @override
  Future<String> createTeam(String groupId, String name, {int? color}) async {
    calls.add('create:$groupId:$name');
    teams = [
      ...teams,
      Team(id: 't${teams.length + 1}', groupId: groupId, name: name),
    ];
    return teams.last.id;
  }

  @override
  Future<void> updateTeam(Team team) async => calls.add('update:${team.id}');

  @override
  Future<void> deleteTeam(String teamId) async => calls.add('delete:$teamId');

  @override
  Future<void> setTeamMember(String teamId, String userId, bool joined) async {
    calls.add('member:$teamId:$userId:$joined');
    teams = [
      for (final t in teams)
        t.id == teamId
            ? t.copyWith(
                members: joined
                    ? {...t.members, userId}
                    : ({...t.members}..remove(userId)),
              )
            : t,
    ];
  }

  @override
  Future<void> proposeTask(String groupId, String toUser, Task task) async =>
      proposed.add((groupId, toUser, task));
}

const _group = Group(id: 'g1', name: 'Ekip', ownerId: 'u-owner');

List<Override> _overrides(_Gateway g, {String me = 'u-ali'}) => [
  remoteGatewayProvider.overrideWithValue(g),
  authServiceProvider.overrideWithValue(
    FakeAuthService(
      user: AuthUser(id: me, email: '$me@ornek.com'),
    ),
  ),
];

const _members = [
  GroupMember(userId: 'u-owner', isOwner: true),
  GroupMember(userId: 'u-ali', isOwner: false),
  GroupMember(userId: 'u-veli', isOwner: false),
];

void main() {
  setUp(TaskRepository.all.clear);

  group('model', () {
    test('ekip satırı okunur', () {
      final t = Team.fromJson('g1', const {
        'id': 't1',
        'name': 'Tasarım',
        'color': 3,
        'members': ['a', 'b', 7],
      });
      expect((t.id, t.groupId, t.name, t.color), ('t1', 'g1', 'Tasarım', 3));
      expect(t.members, {'a', 'b'});
      expect(t.has('a'), isTrue);
      expect(t.has(null), isFalse);
    });

    test('işin ekibi JSON\'da kalır ve kopyaya geçer', () {
      final task = Task(
        title: 'x',
        color: Colors.teal,
        date: DateTime(2026, 10, 14),
        groupId: 'g1',
        teamId: 't1',
      );
      expect(Task.fromJson(task.toJson()).teamId, 't1');
      expect(task.duplicateTo(DateTime(2026, 10, 15)).teamId, 't1');
      expect(
        Task(
          title: 'y',
          color: Colors.teal,
          date: DateTime(2026),
        ).toJson().containsKey('teamId'),
        isFalse,
      );
    });

    test('sunucusuz kurulumda ekip yok ve kurulamaz', () async {
      const g = NoopTeamGateway();
      expect(await g.fetchTeams('g1'), isEmpty);
      expect(g.createTeam('g1', 'x'), throwsA(anything));
    });
  });

  group('grup sayfası (B2)', () {
    Future<void> pumpSection(
      WidgetTester tester,
      _Gateway gateway, {
      String me = 'u-ali',
    }) async {
      useScreenSize(tester, const Size(500, 900));
      await pumpApp(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: GroupTeamsSection(
              group: _group,
              members: _members,
              myId: me,
            ),
          ),
        ),
        overrides: _overrides(gateway, me: me),
      );
    }

    testWidgets('üye ekibi görür ve kendisi katılır', (tester) async {
      final g = _Gateway()
        ..teams = [
          const Team(
            id: 't1',
            groupId: 'g1',
            name: 'Tasarım',
            members: {'u-veli'},
          ),
        ];
      await pumpSection(tester, g);

      expect(find.text('Tasarım'), findsOneWidget);
      expect(find.text('1 kişi'), findsOneWidget);
      expect(find.text('Ekip kur'), findsNothing); // sahip değil

      await tester.tap(find.text('Katıl'));
      await tester.pumpAndSettle();
      expect(g.calls, ['member:t1:u-ali:true']);
      expect(find.text('2 kişi'), findsOneWidget);
      expect(find.text('Ayrıl'), findsOneWidget);
    });

    testWidgets('sahip ekip kurar', (tester) async {
      final g = _Gateway();
      await pumpSection(tester, g, me: 'u-owner');

      expect(find.textContaining('Henüz ekip yok'), findsOneWidget);
      await tester.tap(find.text('Ekip kur'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('team-name')), 'Satış');
      await tester.pump();
      await tester.tap(find.text('Kur'));
      await tester.pumpAndSettle();

      expect(g.calls, ['create:g1:Satış']);
      expect(find.text('Satış'), findsOneWidget);
    });

    testWidgets('ekibe iş önermek her üyeye ayrı gider, kendine gitmez', (
      tester,
    ) async {
      final g = _Gateway();
      late BuildContext ctx;
      await pumpApp(
        tester,
        Builder(
          builder: (context) {
            ctx = context;
            return const Scaffold(body: SizedBox.shrink());
          },
        ),
        overrides: _overrides(g),
      );
      unawaited(
        showTeamProposeSheet(
          ctx,
          groupId: 'g1',
          team: const Team(
            id: 't1',
            groupId: 'g1',
            name: 'Tasarım',
            members: {'u-ali', 'u-veli', 'u-ayse'},
          ),
          myId: 'u-ali',
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Tasarım ekibine öneri · 2 kişi'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Afiş taslağı');
      await tester.pump();
      await tester.tap(find.text('Öner'));
      await tester.pumpAndSettle();

      expect(g.proposed.map((p) => p.$2), ['u-veli', 'u-ayse']);
      expect(g.proposed.every((p) => p.$3.title == 'Afiş taslağı'), isTrue);
      expect(find.textContaining('2 kişiye önerildi'), findsOneWidget);
    });
  });

  group('düzenleyici (B4)', () {
    testWidgets('grup işinde ekip seçilir; kişisel işte satır yok', (
      tester,
    ) async {
      final g = _Gateway()
        ..teams = [const Team(id: 't1', groupId: 'g1', name: 'Tasarım')];
      final groupTask = Task(
        title: 'Afiş',
        color: Colors.teal,
        date: DateTime(2026, 10, 14),
        groupId: 'g1',
      );
      final personal = Task(
        title: 'Kişisel',
        color: Colors.teal,
        date: DateTime(2026, 10, 14),
      );
      late BuildContext ctx;
      final container = await pumpApp(
        tester,
        Builder(
          builder: (context) {
            ctx = context;
            return const Scaffold(body: SizedBox.shrink());
          },
        ),
        overrides: _overrides(g),
        seed: (store) => store
          ..addTask(groupTask)
          ..addTask(personal),
      );

      unawaited(showTaskEditor(ctx, date: personal.date, existing: personal));
      await tester.pumpAndSettle();
      expect(find.text('Ekip'), findsNothing);
      Navigator.of(ctx).pop();
      await tester.pumpAndSettle();

      unawaited(showTaskEditor(ctx, date: groupTask.date, existing: groupTask));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Ekip'));
      await tester.tap(find.text('Ekip'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tasarım'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kaydet'));
      await tester.pumpAndSettle();

      final saved = container
          .read(appStoreProvider)
          .tasks
          .firstWhere((t) => t.id == groupTask.id);
      expect(saved.teamId, 't1');
    });
  });
}
