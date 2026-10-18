/// Özellikler bölümü (Ö1): kullanılmayan bölümleri gizle.
///
/// Kapatılan bölüm menüden kalkar, verisi silinmez; açınca kaldığı yerden
/// döner. Giriş yapanda seçim bütün cihazlara taşınır, misafirde bu cihazda
/// kalır.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/features.dart';
import '../../theme.dart';
import '../auth_gate.dart';
import 'account_tiles.dart';

class FeaturesCard extends ConsumerWidget {
  const FeaturesCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final prefs = ref.watch(featuresProvider);
    final guest = ref.watch(guestModeProvider);

    return AccountCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Kullanmadığın bölümü kapat; menüden kalkar, içindekiler '
            'silinmez. ${guest ? 'Misafirken seçimin yalnız bu cihazda '
                      'kalır; giriş yapınca bütün cihazlarına taşınır.' : 'Seçimin bütün cihazlarına taşınır.'}',
            style: TextStyle(
              color: c.inkFaint,
              fontSize: T.micro,
              height: 1.4,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: S.sm),
          for (final f in Feature.values)
            Padding(
              padding: const EdgeInsets.only(top: S.sm),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          f.label,
                          style: TextStyle(
                            color: c.ink,
                            fontSize: T.body,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          f.description,
                          style: TextStyle(
                            color: c.inkFaint,
                            fontSize: T.micro,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: S.sm),
                  Switch(
                    value: prefs.isOn(f),
                    onChanged: (v) =>
                        ref.read(featuresProvider.notifier).setOn(f, v),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
