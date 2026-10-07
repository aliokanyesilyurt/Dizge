import 'package:dizge/core/app_version.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Sürüm sistemi: `surum.json` okunur, yeni yapı numarası "yeni sürüm" sayılır.
void main() {
  test('surum.json çözülür, göreli bağlantılar siteye bağlanır', () {
    final r = ReleaseInfo.fromJson({
      'surum': '1.1.0',
      'yapi': 2,
      'apk': 'indir/dizge.apk',
      'windows': '',
    })!;
    expect(r.name, '1.1.0');
    expect(r.apkUrl, '$kReleaseSite/indir/dizge.apk');
    expect(r.windowsUrl, isNull);
  });

  test('yalnız yapı numarası büyükse yeni sayılır', () {
    const r = ReleaseInfo(name: '1.1.0', build: 2);
    expect(r.isNewerThan(const AppVersion('1.0.0', 1)), isTrue);
    expect(r.isNewerThan(const AppVersion('1.1.0', 2)), isFalse);
  });

  test('ağ hatası ya da bozuk dosya null döner', () async {
    final broken = MockClient((_) async => http.Response('bozuk', 200));
    expect(await fetchLatestRelease(broken), isNull);
    final missing = MockClient((_) async => http.Response('', 404));
    expect(await fetchLatestRelease(missing), isNull);
    final ok = MockClient(
      (_) async => http.Response('{"surum":"1.1.0","yapi":2}', 200),
    );
    expect((await fetchLatestRelease(ok))?.build, 2);
  });

  test('geliştirme derlemesinde etiket', () {
    expect(const AppVersion('0.0.0', 0).label, 'geliştirme');
    expect(const AppVersion('1.1.0', 2).label, '1.1.0 (2)');
  });
}
