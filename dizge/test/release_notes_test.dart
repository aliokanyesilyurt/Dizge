import 'dart:io';

import 'package:dizge/core/notes_seen_controller.dart';
import 'package:dizge/core/release_notes.dart';
import 'package:dizge/screens/account/release_notes_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// Yenilikler (docs/yenilikler-plani.md).
void main() {
  test('sürümler en yeniden eskiye, numaralar tekrar etmiyor', () {
    final builds = kReleaseNotes.map((n) => n.build).toList();
    for (var i = 1; i < builds.length; i++) {
      expect(builds[i], lessThan(builds[i - 1]), reason: 'sıra $i');
    }
    expect(
      kReleaseNotes.map((n) => n.version).toSet().length,
      kReleaseNotes.length,
    );
    for (final n in kReleaseNotes) {
      expect(n.items, isNotEmpty, reason: n.version);
    }
  });

  test('en yeni not pubspec sürümünü geçmiyor', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final m = RegExp(
      r'^version:\s*([0-9.]+)\+(\d+)',
      multiLine: true,
    ).firstMatch(pubspec)!;
    expect(kReleaseNotes.first.build, lessThanOrEqualTo(int.parse(m[2]!)));
  });

  testWidgets('satır noktayla gelir, açınca nokta kaybolur', (tester) async {
    final container = await pumpApp(
      tester,
      const Scaffold(body: ReleaseNotesTile()),
    );
    expect(find.byKey(const ValueKey('notes-unseen')), findsOneWidget);

    await tester.tap(find.text('Yenilikler'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Sonraki sürümde'), findsOneWidget);
    expect(container.read(notesSeenProvider), kReleaseNotes.first.build);

    tester.state<NavigatorState>(find.byType(Navigator).last).pop();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('notes-unseen')), findsNothing);
  });

  testWidgets('eski sürümler kapalı başlar, dokununca açılır', (tester) async {
    useScreenSize(tester, const Size(800, 3000));
    await pumpApp(tester, const ReleaseNotesScreen());

    // En yeni iki sürüm açık.
    expect(find.text(kReleaseNotes[0].items.first.text), findsOneWidget);
    final old = kReleaseNotes[3];
    expect(find.text(old.items.first.text), findsNothing);

    // Notlar çoğaldıkça eski sürüm ekranın dışına düşebilir.
    await tester.scrollUntilVisible(find.textContaining(old.version), 300);
    await tester.tap(find.textContaining(old.version));
    await tester.pumpAndSettle();
    expect(find.text(old.items.first.text), findsOneWidget);
  });
}
