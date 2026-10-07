/// "Yeni sürüm var" bildirimi ve yeni sürüme geçiş.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/app_version.dart';
import '../core/browser.dart' as browser;

/// Webde sayfa yenilenir; telefonda APK, Windows'ta zip tarayıcıda açılır.
Future<void> openUpdate(ReleaseInfo release) async {
  if (kIsWeb) {
    browser.reloadPage();
    return;
  }
  final url = defaultTargetPlatform == TargetPlatform.android
      ? release.apkUrl
      : release.windowsUrl;
  await launchUrl(
    Uri.parse(url ?? '$kReleaseSite/indir/'),
    mode: LaunchMode.externalApplication,
  );
}

/// Düğmenin yazısı: webde yenilemek yeterli, uygulamada indirmek gerek.
String updateActionLabel() => kIsWeb ? 'Yenile' : 'İndir';

/// Kabuk açılınca bir kez gösterilen uyarı.
void showUpdateSnackBar(BuildContext context, ReleaseInfo release) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      duration: const Duration(seconds: 10),
      content: Text('Yeni sürüm var: ${release.name}'),
      action: SnackBarAction(
        label: updateActionLabel(),
        onPressed: () => openUpdate(release),
      ),
    ),
  );
}

/// İndirme bağlantısını tarayıcıda açar; bağlantı yoksa indirme sayfasını.
Future<void> openDownload(String? url) => launchUrl(
  Uri.parse(url ?? '$kReleaseSite/indir/'),
  mode: LaunchMode.externalApplication,
);
