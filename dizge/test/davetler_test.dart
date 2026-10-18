import 'package:dizge/core/event_sources.dart';
import 'package:dizge/core/features.dart';
import 'package:dizge/data/local_store.dart';
import 'package:dizge/data/persistence_providers.dart';
import 'package:dizge/data/sync/supabase_api.dart';
import 'package:dizge/screens/account/invites_section.dart';
import 'package:dizge/screens/auth_gate.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// B3 — Hesap → Bağlantı: mail davetleri isteğe bağlı, misafirde kilitli.
class _FakeSources implements EventSourceGateway {
  List<EventSource> sources = [];
  final List<String> calls = [];
  Map<String, String>? added;
  Exception? addError;

  @override
  Future<List<EventSource>> fetchEventSources() async => sources;

  @override
  Future<String> addEventSource({
    required String label,
    required String url,
    required String colorHex,
    required String timeZone,
  }) async {
    if (addError != null) throw addError!;
    added = {'label': label, 'url': url, 'color': colorHex, 'tz': timeZone};
    calls.add('add');
    sources = [
      ...sources,
      EventSource(
        id: 'yeni',
        label: label,
        maskedUrl: 'x/…ics',
        colorHex: colorHex,
      ),
    ];
    return 'yeni';
  }

  @override
  Future<void> updateEventSource(
    String id, {
    String? label,
    String? colorHex,
  }) async => calls.add('update:$id');

  @override
  Future<void> hideEventSource(String id) async {
    calls.add('hide:$id');
    sources = sources.where((s) => s.id != id).toList();
  }

  @override
  Future<void> pullEventSources({String? id}) async => calls.add('pull:$id');
}

void main() {
  Future<(ProviderContainer, _FakeSources)> pump(
    WidgetTester tester, {
    bool guest = false,
    bool invitesOn = false,
    List<EventSource> sources = const [],
  }) async {
    useScreenSize(tester, const Size(900, 1400));
    final disk = InMemoryStore();
    await disk.init();
    if (guest) await disk.writeString(kGuestModeKey, 'yes');
    final fake = _FakeSources()..sources = [...sources];
    final container = await pumpApp(
      tester,
      const Scaffold(body: SingleChildScrollView(child: InvitesCard())),
      overrides: [
        localStoreProvider.overrideWithValue(disk),
        eventSourceGatewayProvider.overrideWithValue(fake),
        featuresProvider.overrideWith(
          (ref) => FeaturesController(
            disk,
            const LocalOnlySettingsGateway(),
            initial: FeaturePrefs(onboardingDone: true, invitesOn: invitesOn),
          ),
        ),
      ],
    );
    return (container, fake);
  }

  testWidgets('misafirde kilitli, anahtar yok', (tester) async {
    await pump(tester, guest: true);
    expect(find.textContaining('giriş yapınca açılır'), findsOneWidget);
    expect(find.byType(Switch), findsNothing);
  });

  testWidgets('varsayılan kapalı; açınca tercih yazılır ve linkler görünür', (
    tester,
  ) async {
    final (container, _) = await pump(tester);
    expect(container.read(featuresProvider).invitesOn, isFalse);
    expect(find.text('Takvim linki ekle'), findsNothing);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(container.read(featuresProvider).invitesOn, isTrue);
    expect(container.read(featuresProvider).toJson()['invitesOn'], isTrue);
    expect(find.text('Takvim linki ekle'), findsOneWidget);
    expect(find.textContaining('Henüz link yok'), findsOneWidget);
  });

  testWidgets('link eklenir, hemen çekilir; https olmayan reddedilir', (
    tester,
  ) async {
    final (_, fake) = await pump(tester, invitesOn: true);

    await tester.tap(find.text('Takvim linki ekle'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'iCal linki'),
      'http://ornek.com/a.ics',
    );
    await tester.tap(find.text('Ekle'));
    await tester.pumpAndSettle();
    expect(find.text('Link https:// ile başlamalı.'), findsOneWidget);
    expect(fake.added, isNull);

    await tester.enterText(
      find.widgetWithText(TextField, 'iCal linki'),
      'https://calendar.google.com/calendar/ical/x/private-abc/basic.ics',
    );
    await tester.tap(find.text('Ekle'));
    await tester.pumpAndSettle();

    expect(fake.added?['label'], 'Google');
    expect(fake.added?['tz'], isNotEmpty);
    expect(fake.calls, ['add', 'pull:yeni']);
    // Sayfa kapandı, yeni link listede.
    expect(find.text('Google'), findsOneWidget);
  });

  testWidgets('sunucu hatası sayfada görünür', (tester) async {
    final (_, fake) = await pump(tester, invitesOn: true);
    fake.addError = const RemoteException('En çok 10 link eklenebilir');

    await tester.tap(find.text('Takvim linki ekle'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'iCal linki'),
      'https://ornek.com/a.ics',
    );
    await tester.tap(find.text('Ekle'));
    await tester.pumpAndSettle();

    expect(find.text('En çok 10 link eklenebilir'), findsOneWidget);
  });

  testWidgets('satır durumu gösterir; Kaldır gizler', (tester) async {
    final (_, fake) = await pump(
      tester,
      invitesOn: true,
      sources: [
        EventSource(
          id: 's1',
          label: 'Google',
          maskedUrl: 'calendar.google.com/…/ics',
          colorHex: 'FF38BDF8',
          lastSyncAt: DateTime.now().subtract(const Duration(minutes: 5)),
          lastCount: 3,
        ),
        const EventSource(
          id: 's2',
          label: 'Luma',
          maskedUrl: 'api.lu.ma/…abcd',
          colorHex: 'FF38BDF8',
          lastError: 'Link bulunamadı',
        ),
      ],
    );

    expect(find.text('3 etkinlik · 5 dk önce çekildi'), findsOneWidget);
    expect(find.text('Link bulunamadı'), findsOneWidget);

    await tester.tap(find.byTooltip('Seçenekler').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kaldır'));
    await tester.pumpAndSettle();

    expect(fake.calls, ['hide:s2']);
    expect(find.text('Luma'), findsNothing);
  });

  test('cihaz saat dilimi IANA adına çevrilir', () {
    // Saat dilimi `DateTime`'ın kendisinden okunuyor; burada yalnız eşleme.
    expect(deviceTimeZone().isNotEmpty, isTrue);
    expect(
      ['Europe/Istanbul', 'UTC'].contains(deviceTimeZone()) ||
          deviceTimeZone().startsWith('Etc/GMT'),
      isTrue,
    );
  });
}
