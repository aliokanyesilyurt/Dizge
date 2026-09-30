import 'dart:convert';
import 'dart:io';

import 'package:dizge/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// W2: web kabuğu. Tarayıcı sekmesi, "uygulama olarak yükle" penceresi ve
/// açılıştaki boş ekran Flutter'ın varsayılanlarında kalmasın.
void main() {
  testWidgets('sekme başlığı Dizge', (tester) async {
    useScreenSize(tester, const Size(1400, 1000));
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const DizgeApp()),
    );
    await tester.pumpAndSettle();

    // Webde MaterialApp.title belgenin <title>'ını ezer.
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).title, 'Dizge');
  });

  group('index.html', () {
    final html = File('web/index.html').readAsStringSync();

    test('Türkçe ve kendi açıklaması var', () {
      expect(html, contains('<html lang="tr">'));
      expect(html, isNot(contains('A new Flutter project')));
    });

    test('açılışta yükleniyor göstergesi var, ilk karede kalkıyor', () {
      expect(html, contains('id="yukleniyor"'));
      expect(html, contains('flutter-first-frame'));
    });
  });

  group('_headers (Cloudflare Pages)', () {
    final file = File('web/_headers');

    test('giriş sayfası başka sitenin çerçevesine gömülemez', () {
      // Tıklama kaçırma: sayfa görünmez bir çerçevede açılıp kullanıcıya
      // başka bir şey sanılarak tıklatılamasın.
      final headers = file.readAsStringSync();
      expect(headers, contains('X-Frame-Options: DENY'));
      expect(headers, contains("frame-ancestors 'none'"));
      expect(headers, contains('X-Content-Type-Options: nosniff'));
      expect(headers, contains('Referrer-Policy:'));
    });
  });

  group('manifest.json', () {
    final manifest =
        jsonDecode(File('web/manifest.json').readAsStringSync())
            as Map<String, dynamic>;

    test('renkler koyu zemine uyuyor, açıklama Türkçe', () {
      expect(manifest['background_color'], '#050507');
      expect(manifest['theme_color'], '#050507');
      expect(manifest['description'], isNot(contains('Flutter')));
      expect(manifest['lang'], 'tr');
    });

    test('yön kilitli değil (masaüstü yatay açılıyor)', () {
      expect(manifest['orientation'], 'any');
    });
  });
}
