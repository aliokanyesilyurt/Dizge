/// Hesap → Sürüm: bu sürüm, yayındaki sürüm ve indirme bağlantıları.
///
/// Güncelleme uyarısı kabukta bir kez çıkıyor; bu kart her zaman burada.
/// Webden telefona ya da bilgisayara kurmak isteyen de buradan indiriyor.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_version.dart';
import '../../theme.dart';
import '../../widgets/ink_probe_layer.dart';
import '../../widgets/update_notice.dart';
import 'account_tiles.dart';

class ReleaseCard extends ConsumerWidget {
  const ReleaseCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final latest = ref.watch(latestReleaseProvider).valueOrNull;
    final newer = latest != null && latest.isNewerThan(AppVersion.current);
    final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

    return AccountCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                newer ? Ic.downloadSimple : Ic.sealCheckFill,
                size: I.md,
                color: newer ? c.warning : c.accent,
              ),
              const SizedBox(width: S.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Bu sürüm: ${AppVersion.current.label}',
                      style: TextStyle(
                        color: c.ink,
                        fontSize: T.strong,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: S.hair),
                    Text(
                      latest == null
                          ? 'Yayındaki sürüm bilinmiyor'
                          : newer
                          ? 'Yeni sürüm var: ${latest.name} (${latest.build})'
                          : 'Güncel',
                      style: TextStyle(
                        color: newer ? c.warning : c.inkFaint,
                        fontSize: T.caption,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (newer) ...[
            const SizedBox(height: S.md),
            FilledButton.icon(
              onPressed: () => openUpdate(latest),
              icon: const Icon(Ic.downloadSimple),
              label: Text('${latest.name} · ${updateActionLabel()}'),
            ),
          ],
          const SizedBox(height: S.md),
          Wrap(
            spacing: S.sm,
            runSpacing: S.sm,
            children: [
              OutlinedButton.icon(
                onPressed: () => openDownload(latest?.apkUrl),
                icon: const Icon(Ic.androidLogo),
                label: Text(android ? 'APK indir' : 'Android'),
              ),
              OutlinedButton.icon(
                onPressed: () => openDownload(latest?.windowsUrl),
                icon: const Icon(Ic.desktop),
                label: const Text('Windows'),
              ),
              TextButton(
                onPressed: () => openDownload(null),
                child: const Text('İndirme sayfası'),
              ),
            ],
          ),
          // Kalem planı K0: yalnız uygulamada (webde tanıma yok). Ölçüm
          // aracı, ayar değil; uygulama kapanınca kapanır.
          if (!kIsWeb) ...[
            const SizedBox(height: S.md),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: ref.watch(inkProbeProvider),
              onChanged: (on) => ref.read(inkProbeProvider.notifier).state = on,
              title: const Text('Kalem denemesi'),
              subtitle: const Text(
                'Haftalık takvimin üstüne yaz; okunan metin altta görünür, '
                'hiçbir şey kaydedilmez.',
              ),
            ),
          ],
        ],
      ),
    );
  }
}
