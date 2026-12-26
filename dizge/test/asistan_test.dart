import 'dart:convert';

import 'package:dizge/core/assistant.dart';
import 'package:dizge/core/assistant_controller.dart';
import 'package:dizge/data/app_store.dart';
import 'package:dizge/models/habit.dart';
import 'package:dizge/models/task.dart';
import 'package:dizge/screens/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// Asistanın API'siz sürümü (docs/asistan-plani.md §8).
void main() {
  // Cumartesi.
  final now = DateTime(2026, 12, 26, 14, 30);

  setUp(() {
    TaskRepository.all.clear();
    AppData.categories = List.of(kPresetCategories);
  });

  AssistantReply read(Object ops, {Object? question}) => parseAssistantReply(
    jsonEncode({'ops': ops, 'question': question}),
    now: now,
    categories: AppData.categories,
  );

  Task one(Map<String, Object?> op) => read([op]).drafts.single.tasks.single;

  Task existing(String title, DateTime date, double? start, [double h = 1]) =>
      Task(
        title: title,
        color: kTaskColors.first,
        date: date,
        startHour: start,
        durationHours: h,
      );

  group('komut', () {
    test('dolu saatler girer, iş adları girmez', () {
      TaskRepository.all.addAll([
        existing('Gizli randevu', DateTime(2026, 12, 28), 9, 2),
        existing('Öteki', DateTime(2026, 12, 28), 10, 2),
      ]);
      final p = assistantPrompt(
        request: 'salı spor',
        now: now,
        categories: AppData.categories,
        tasksOn: TaskRepository.forDate,
      );
      expect(p, contains('2026-12-28 Pazartesi: 09:00-12:00'));
      expect(p, contains('Bugün: 2026-12-26 Cumartesi'));
      expect(p, contains('salı spor'));
      expect(p, contains('Sosyal'));
      expect(p, isNot(contains('Gizli')));
    });

    test('cevap yerine komut yapıştırılırsa bunu söyler', () {
      final p = assistantPrompt(
        request: '',
        now: now,
        categories: AppData.categories,
        tasksOn: (_) => const [],
      );
      expect(
        () => parseAssistantReply(p, now: now, categories: AppData.categories),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'mesaj',
            contains('komutu'),
          ),
        ),
      );
    });
  });

  group('okuma', () {
    test('çevresindeki cümle ve kod çiti sorun değil', () {
      final r = parseAssistantReply(
        'Tabii {işte}:\n```json\n{"ops":[{"op":"pool","title":"Pasaport {1}"}]}\n```\nKolay gelsin!',
        now: now,
        categories: AppData.categories,
      );
      expect(r.drafts.single.title, 'Pasaport {1}');
      expect(r.drafts.single.tasks.single.inPool, isTrue);
    });

    test('çıplak liste okunur; yarım ve alakasız metin reddedilir', () {
      AssistantReply p(String s) =>
          parseAssistantReply(s, now: now, categories: AppData.categories);
      expect(p('[{"op":"pool","title":"A"}]').drafts, hasLength(1));
      for (final bad in [
        '',
        'merhaba',
        '{"ops":[{"op":"pool","title":"A"},',
        '{"a":1}',
        '[1,2]',
      ]) {
        expect(() => p(bad), throwsFormatException, reason: bad);
      }
    });

    test('haftalık iş', () {
      final t = one({
        'op': 'task',
        'title': ' Spor ',
        'repeat': 'weekly',
        'weekdays': [2, 4],
        'start': '19:00',
        'end': '20:30',
        'category': 'SOSYAL',
        'energy': 'high',
      });
      expect(t.title, 'Spor');
      expect(t.repeat.weekdays, {2, 4});
      expect(t.startHour, 19);
      expect(t.durationHours, 1.5);
      expect(t.categoryName, 'Sosyal');
      expect(t.energy, Energy.high);
      expect(t.occursOn(DateTime(2026, 12, 29)), isTrue);
      expect(t.occursOn(DateTime(2026, 12, 30)), isFalse);
    });

    test('kullanıcının verdiği kategori adı tanınır', () {
      AppData.categories = [
        for (final c in kPresetCategories)
          c.name == 'Kalıcı iş' ? c.copyWith(customLabel: 'İŞ') : c,
      ];
      final t = one({
        'op': 'task',
        'title': 'A',
        'date': '2026-12-28',
        'category': 'iş',
      });
      expect(t.categoryName, 'Kalıcı iş');
      expect(t.scheduled, isFalse);
    });

    test('yalnız başlangıç: süresiz an', () {
      final t = one({
        'op': 'task',
        'title': 'Annemi ara',
        'date': '2026-12-27',
        'start': '15:00',
      });
      expect(t.isPointInTime, isTrue);
    });

    test('gece yarısını aşan iş iki parça, pazar pazartesiye döner', () {
      final tasks = read([
        {
          'op': 'task',
          'title': 'Nöbet',
          'repeat': 'weekly',
          'weekdays': [6, 7],
          'start': '23:00',
          'end': '07:00',
        },
      ]).drafts.single.tasks;
      expect(tasks, hasLength(2));
      expect(tasks[0].durationHours, 1);
      expect(tasks[1].startHour, 0);
      expect(tasks[1].durationHours, 7);
      expect(tasks[1].repeat.weekdays, {7, 1});
      // İlk nöbet bugün: sabahı yarın, bugünün sabahı değil.
      expect(tasks[1].occursOn(DateTime(2026, 12, 26)), isFalse);
      expect(tasks[1].occursOn(DateTime(2026, 12, 27)), isTrue);
    });

    test('00:00 bitiş günün sonudur, tek parça kalır', () {
      final t = one({
        'op': 'task',
        'title': 'Film',
        'date': '2026-12-27',
        'start': '22:00',
        'end': '00:00',
      });
      expect(t.durationHours, 2);
    });

    test('tek günlük iş yalnız gün adıyla gelirse en yakın güne konur', () {
      final t = one({
        'op': 'task',
        'title': 'Toplantı',
        'repeat': 'once',
        'weekdays': [1],
      });
      expect(t.date, DateTime(2026, 12, 28));
      expect(t.isRoutine, isFalse);
    });

    test('günü olmayan iş havuza düşer', () {
      final d = read([
        {'op': 'task', 'title': 'Kitap al'},
      ]).drafts.single;
      expect(d.kind, DraftKind.pool);
      expect(d.tasks.single.inPool, isTrue);
    });

    test('alışkanlık ve özel gün', () {
      final r = read([
        {'op': 'habit', 'title': 'Koşu', 'perWeek': 3},
        {
          'op': 'special',
          'title': 'Annem',
          'date': '03-14',
          'kind': 'birthday',
          'birthYear': 1960,
        },
        {'op': 'special', 'title': 'Artık', 'date': '02-29'},
      ]);
      expect(r.drafts[0].habit!.targetPerWeek, 3);
      final s = r.drafts[1].tasks.single;
      expect(s.occursAsSpecialOn(DateTime(2027, 3, 14)), isTrue);
      expect(s.ageOn(DateTime(2027, 3, 14)), 67);
      expect(r.drafts[2].tasks.single.date, DateTime(2024, 2, 29));
    });

    test('bozuk kayıtlar nedeniyle listelenir, sağlamlar kalır', () {
      final r = read([
        {'op': 'pool', 'title': 'Sağlam'},
        {'op': 'pool'},
        {'op': 'delete', 'title': 'B'},
        42,
        {'op': 'task', 'title': 'C', 'date': '2026-02-30'},
        {'op': 'task', 'title': 'D', 'date': '2026-12-28', 'start': '25:00'},
        {
          'op': 'task',
          'title': 'E',
          'repeat': 'weekly',
          'weekdays': [8],
        },
        {'op': 'task', 'title': 'F', 'repeat': 'weekly'},
        {'op': 'habit', 'title': 'G'},
      ]);
      expect(r.drafts.single.title, 'Sağlam');
      expect(r.skipped, hasLength(8));
      expect(r.skipped, contains('C: tarihi geçersiz'));
    });

    test('çok kayıtta fazlası söylenir', () {
      final r = read([
        for (var i = 0; i < kAssistantMaxOps + 5; i++)
          {'op': 'pool', 'title': 'İş $i'},
      ]);
      expect(r.drafts, hasLength(kAssistantMaxOps));
      expect(r.skipped.single, contains('5 kayıt'));
    });
  });

  group('uyarılar', () {
    Map<String, DraftIssue> issues(
      List<AssistantDraft> drafts, {
      List<Task> tasks = const [],
      List<Habit> habits = const [],
    }) => assistantIssues(drafts, now: now, tasks: tasks, habits: habits);

    final spor = {
      'op': 'task',
      'title': 'Spor',
      'repeat': 'weekly',
      'weekdays': [2],
      'start': '19:00',
      'end': '20:00',
    };

    test('ileriki haftadaki iş de bulunur; bitişik iş çakışmaz', () {
      final drafts = read([spor]).drafts;
      final next = issues(
        drafts,
        tasks: [existing('Diş', DateTime(2027, 1, 5), 19.5)],
      ).values.single;
      expect(next.clash, isTrue);
      expect(next.text, '5 Oca Sal · "Diş" ile çakışıyor');
      expect(
        issues(
          drafts,
          tasks: [
            existing('Önce', DateTime(2026, 12, 29), 18),
            existing('Sonra', DateTime(2026, 12, 29), 20),
          ],
        ),
        isEmpty,
      );
    });

    test('taslaklar birbiriyle çakışır; seçimsiz olan sayılmaz', () {
      final drafts = read([
        spor,
        {...spor, 'title': 'Kurs'},
      ]).drafts;
      expect(issues(drafts), hasLength(2));
      expect(issues([drafts[0], drafts[1].withSelected(false)]), isEmpty);
    });

    test('zaten var olan kayıt', () {
      final r = read([
        spor,
        {'op': 'habit', 'title': 'koşu', 'perWeek': 2},
      ]);
      final found = issues(
        r.drafts,
        tasks: [existing('spor', DateTime(2026, 12, 29), 19)],
        habits: [Habit(title: 'Koşu', color: kTaskColors.first)],
      );
      expect(found.values.every((i) => i.duplicate), isTrue);
      expect(found, hasLength(2));
    });
  });

  test('onay ekler, geri al kaldırıp taslağı geri açar', () {
    final store = AppStore();
    final c = AssistantController(store);
    addTearDown(c.dispose);
    c.load(
      jsonEncode({
        'ops': [
          {'op': 'pool', 'title': 'A'},
          {'op': 'pool', 'title': 'B'},
          {'op': 'habit', 'title': 'C', 'perWeek': 2},
        ],
      }),
      now: now,
    );
    expect(store.tasks, isEmpty);

    c.select(c.state.drafts[1].id, false);
    final undo = c.accept();
    expect(store.tasks.map((t) => t.title), ['A']);
    expect(store.habits.single.title, 'C');
    expect(c.state.isEmpty, isTrue);

    undo();
    expect(store.tasks, isEmpty);
    expect(store.habits, isEmpty);
    expect(c.state.drafts, hasLength(3));
  });

  group('ekran', () {
    String? clipboard;

    void mockClipboard(WidgetTester tester) {
      clipboard = null;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = (call.arguments as Map)['text'] as String?;
        }
        if (call.method == 'Clipboard.getData') {
          return clipboard == null ? null : {'text': clipboard};
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
    }

    String reply() {
      final today = DateTime.now();
      final key =
          '${today.year}-${today.month.toString().padLeft(2, '0')}-'
          '${today.day.toString().padLeft(2, '0')}';
      return jsonEncode({
        'ops': [
          {
            'op': 'task',
            'title': 'Ders',
            'repeat': 'once',
            'date': key,
            'start': '10:00',
            'end': '12:00',
          },
          {'op': 'pool', 'title': 'Pasaport'},
        ],
      });
    }

    testWidgets('kopyala, yapıştır, onayla, geri al', (tester) async {
      useScreenSize(tester, const Size(1400, 900));
      mockClipboard(tester);
      final today = Task.dayKey(DateTime.now());
      final container = await pumpApp(
        tester,
        const AppShell(),
        seed: (s) => s.addTask(existing('Diş', today, 11)),
      );
      final store = container.read(appStoreProvider);

      await tester.tap(find.text('Asistan'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('assistant-request')),
        'bugün ders',
      );
      await tester.tap(find.text('Komutu kopyala'));
      await tester.pumpAndSettle();
      expect(clipboard, contains('bugün ders'));
      expect(find.text('Kopyalandı'), findsOneWidget);

      // Panoda hâlâ komut var: hata, sonra doğrusu aynı düğmeyle.
      await tester.tap(find.text('Panodan yapıştır'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Bu, Dizge\'nin komutu'), findsOneWidget);

      clipboard = reply();
      await tester.tap(find.text('Panodan yapıştır'));
      await tester.pumpAndSettle();
      expect(find.text('2 kaydı ekle'), findsOneWidget);
      expect(find.textContaining('"Diş" ile çakışıyor'), findsOneWidget);
      expect(store.tasks, hasLength(1), reason: 'onaydan önce iş oluşmaz');

      // Sayfayı kapatmak taslağı düşürmez: hayalet ve şerit durur.
      await tester.tapAt(const Offset(700, 10));
      await tester.pumpAndSettle();
      final draft = container.read(assistantProvider).drafts.first;
      final ghost = find.byWidgetPredicate((w) {
        final key = w.key;
        return key is ValueKey<String> &&
            key.value.startsWith('draft-${draft.tasks.single.id}@');
      });
      expect(ghost, findsOneWidget);
      expect(find.text('Taslak · 2 kayıt · 1 çakışma'), findsOneWidget);
      expect(store.tasks, hasLength(1));

      await tester.tap(find.text('Liste'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2 kaydı ekle'));
      await tester.pumpAndSettle();
      expect(store.tasks, hasLength(3));
      expect(find.byKey(const ValueKey('assistant-bar')), findsNothing);

      await tester.tap(find.text('Geri al'));
      await tester.pumpAndSettle();
      expect(store.tasks, hasLength(1));
      expect(find.byKey(const ValueKey('assistant-bar')), findsOneWidget);
    });

    testWidgets('telefonda çekmeceden açılır, dar ekranda taşmaz', (
      tester,
    ) async {
      useScreenSize(tester, const Size(360, 640));
      mockClipboard(tester);
      final container = await pumpApp(tester, const AppShell());

      await tester.tap(find.text('Menü'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Asistan'));
      await tester.pumpAndSettle();
      clipboard = reply();
      await tester.ensureVisible(find.text('Panodan yapıştır'));
      await tester.tap(find.text('Panodan yapıştır'));
      await tester.pumpAndSettle();
      expect(find.text('Ders'), findsWidgets);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Taslağı at'));
      await tester.pumpAndSettle();
      expect(container.read(assistantProvider).isEmpty, isTrue);
      expect(container.read(appStoreProvider).tasks, isEmpty);
    });
  });
}
