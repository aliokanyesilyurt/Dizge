/// Sürüm numarası ve yeni sürüm denetimi.
///
/// Numara sistemi `docs/surum-sistemi.md`'de: `BÜYÜK.ÖZELLİK.DÜZELTME+YAPI`.
/// Yapı numarası her sürümde bir artar ve hiç geri gitmez — Android bir APK'yı
/// ancak yapı numarası düşmüyorsa üstüne kurar.
library;

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

/// Bu derlemenin sürümü. `surum_cikar.ps1` `--dart-define` ile veriyor;
/// `flutter run` ile açılan geliştirme derlemesinde yapı 0 kalır.
class AppVersion {
  const AppVersion(this.name, this.build);

  static const current = AppVersion(
    String.fromEnvironment('DIZGE_SURUM', defaultValue: '0.0.0'),
    int.fromEnvironment('DIZGE_YAPI'),
  );

  final String name;
  final int build;

  bool get isDev => build == 0;

  String get label => isDev ? 'geliştirme' : '$name ($build)';
}

/// Sürümlerin yayınlandığı site. İndirme dosyaları ve `surum.json` burada.
const String kReleaseSite = 'https://dizge.vercel.app';

/// Yayındaki en yeni sürüm (`surum.json`).
class ReleaseInfo {
  const ReleaseInfo({
    required this.name,
    required this.build,
    this.apkUrl,
    this.windowsUrl,
  });

  final String name;
  final int build;
  final String? apkUrl;
  final String? windowsUrl;

  bool isNewerThan(AppVersion v) => build > v.build;

  static ReleaseInfo? fromJson(Map<String, dynamic> j) {
    final build = (j['yapi'] as num?)?.toInt();
    final name = j['surum'] as String?;
    if (build == null || name == null) return null;
    String? url(String key) {
      final path = j[key] as String?;
      if (path == null || path.isEmpty) return null;
      return path.startsWith('http') ? path : '$kReleaseSite/$path';
    }

    return ReleaseInfo(
      name: name,
      build: build,
      apkUrl: url('apk'),
      windowsUrl: url('windows'),
    );
  }
}

/// `surum.json`u okur. Ağ yoksa ya da dosya bozuksa null: denetim hiçbir
/// zaman uygulamayı durdurmamalı.
Future<ReleaseInfo?> fetchLatestRelease(http.Client client) async {
  try {
    final uri = Uri.parse(
      '$kReleaseSite/surum.json?t=${DateTime.now().millisecondsSinceEpoch}',
    );
    final res = await client.get(uri).timeout(const Duration(seconds: 8));
    if (res.statusCode != 200) return null;
    return ReleaseInfo.fromJson(
      (jsonDecode(res.body) as Map).cast<String, dynamic>(),
    );
  } catch (_) {
    return null;
  }
}

/// Yayındaki en yeni sürüm. Geliştirme derlemesinde hiç sormuyor: testler
/// ve `flutter run` ağa çıkmasın.
final latestReleaseProvider = FutureProvider<ReleaseInfo?>((ref) async {
  if (AppVersion.current.isDev) return null;
  final client = http.Client();
  try {
    return await fetchLatestRelease(client);
  } finally {
    client.close();
  }
});

/// Yayında bundan yeni bir sürüm varsa onu verir, yoksa null.
final newerReleaseProvider = FutureProvider<ReleaseInfo?>((ref) async {
  final latest = await ref.watch(latestReleaseProvider.future);
  return latest != null && latest.isNewerThan(AppVersion.current)
      ? latest
      : null;
});
