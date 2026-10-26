import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/local_store.dart';
import '../data/persistence_providers.dart';
import 'energy_filter_controller.dart';
import 'features.dart';
import 'gap_label_controller.dart';
import 'grid_density_controller.dart';
import 'holidays.dart';
import 'notes_seen_controller.dart';
import 'pool_panel_controller.dart';
import 'reminders.dart';
import 'telemetry.dart';
import 'theme_mode_controller.dart';
import 'usage_mode_controller.dart';

/// Hesaba bağlı ayarlar (A1).
///
/// İlke: ayar **hesabın**. Hesapla giren her yerde — web, telefon, masaüstü —
/// aynı ayarı görür. Webde yerel depo bellekte olduğu için başka yol da yok:
/// tercih hesapta durmazsa sekme kapanınca gider.
///
/// Listede olmayan tek şey bildirim izninin sorulup sorulmadığı: izni
/// işletim sistemi veriyor, başka cihazda yeniden sorulmalı.
///
/// Değerler yerel depodaki dizelerin **aynısı**; sunucu biçimi bilmez. Böylece
/// her denetçi kendi kodlamasının sahibi kalıyor, burası yalnız taşıyor.
///
/// **Ad kalıcı:** sunucuya `remote` gidiyor; değiştirmek kayıtlı ayarı
/// başka cihazda tanınmaz yapar.
enum SyncedSetting {
  theme('themeMode', kThemeModeKey),
  gridDensity('gridDensity', kGridDensityKey),
  usageMode('usageMode', kUsageModeKey),
  gapLabel('gapLabel', kGapLabelKey),
  holidays('holidays', kHolidaysKey),
  poolPanel('poolPanelOpen', kPoolPanelKey),
  energy('energyToday', kEnergyFilterKey),
  notesSeen('notesSeen', kNotesSeenKey),
  reminders('reminders', kReminderSettingsKey),
  telemetry('telemetryConsent', kTelemetryConsentKey);

  const SyncedSetting(this.remote, this.local);

  /// `user_settings.payload` içindeki anahtar.
  final String remote;

  /// Yerel depodaki anahtar.
  final String local;
}

/// Sunucuya gidemeyen ayarların listesi (yerel anahtar).
const String kAccountPendingKey = 'settings.accountPending';

/// Ayarları hesapla eşitler. [FeaturesController] ile aynı sıra: önce yerel,
/// sonra sunucu; gidemeyen değişiklik bekler, sunucudaki eski kopya onu ezmez.
class AccountSettings {
  AccountSettings(this._ref);

  final Ref _ref;

  LocalStore get _store => _ref.read(localStoreProvider);
  SettingsGateway get _gateway => _ref.read(settingsGatewayProvider);

  Set<SyncedSetting> _readPending() {
    try {
      final raw = _store.readString(kAccountPendingKey) ?? '';
      return {
        for (final name in raw.split('|'))
          ?SyncedSetting.values.where((s) => s.name == name).firstOrNull,
      };
    } catch (_) {
      return {};
    }
  }

  Future<void> _writePending(Set<SyncedSetting> pending) async {
    try {
      await _store.writeString(
        kAccountPendingKey,
        [for (final s in pending) s.name].join('|'),
      );
    } catch (_) {
      // Depo kapanmışsa (çıkış sırasında) yazmamak sorun değil.
    }
  }

  String? _local(SyncedSetting s) {
    try {
      return _store.readString(s.local);
    } catch (_) {
      return null;
    }
  }

  /// Denetçi yerel değeri yazdıktan sonra çağırır.
  Future<void> push(SyncedSetting setting) async {
    final pending = {..._readPending(), setting};
    await _writePending(pending);
    await _send(pending);
  }

  Future<bool> _send(Set<SyncedSetting> settings) async {
    if (settings.isEmpty) return true;
    try {
      await _gateway.saveSettings({
        for (final s in settings) s.remote: _local(s) ?? '',
      });
    } catch (_) {
      // Bekler; sonraki tazelemede tekrar denenir.
      return false;
    }
    await _writePending(_readPending().difference(settings));
    return true;
  }

  /// Sunucudan tazeler. Hata yutulur: son bilinen ayar ekranda kalır.
  Future<void> refresh() async {
    final pending = _readPending();
    if (!await _send(pending)) return;

    final Map<String, dynamic> remote;
    try {
      remote = await _gateway.fetchSettings();
    } catch (_) {
      return; // Sessiz: çevrimdışı.
    }

    final upload = <SyncedSetting>{};
    for (final s in SyncedSetting.values) {
      if (pending.contains(s)) continue;
      final mine = _local(s);
      final theirs = remote[s.remote];
      if (theirs is! String) {
        // Hesapta hiç yok: misafirken ya da bu sürümden önce seçilmiş yerel
        // ayar varsa onu hesaba taşı.
        if (mine != null && mine.isNotEmpty) upload.add(s);
        continue;
      }
      if (theirs == mine) continue;
      if (s == SyncedSetting.notesSeen && _newer(mine, theirs)) {
        // "Okundu" yalnız ileri gider: eski cihazın kaydı yenilikleri yeniden
        // okunmamış göstermesin.
        upload.add(s);
        continue;
      }
      try {
        await _store.writeString(s.local, theirs);
      } catch (_) {
        continue;
      }
      _apply(s, theirs);
    }

    if (upload.isNotEmpty) {
      await _writePending({..._readPending(), ...upload});
      await _send(upload);
    }
  }

  static bool _newer(String? mine, String theirs) =>
      (int.tryParse(mine ?? '') ?? 0) > (int.tryParse(theirs) ?? 0);

  /// Yeni değeri diske yazıldıktan sonra ilgili denetçiye okutur.
  void _apply(SyncedSetting s, String value) {
    switch (s) {
      case SyncedSetting.theme:
        _ref.read(themeModeProvider.notifier).reload();
      case SyncedSetting.gridDensity:
        _ref.read(gridDensityProvider.notifier).reload();
      case SyncedSetting.usageMode:
        _ref.read(usageModeProvider.notifier).reload();
      case SyncedSetting.gapLabel:
        _ref.read(gapLabelProvider.notifier).reload();
      case SyncedSetting.holidays:
        _ref.read(holidaysProvider.notifier).reload();
      case SyncedSetting.poolPanel:
        _ref.read(poolPanelOpenProvider.notifier).reload();
      case SyncedSetting.energy:
        _ref.read(energyFilterProvider.notifier).reload();
      case SyncedSetting.notesSeen:
        _ref.read(notesSeenProvider.notifier).reload();
      case SyncedSetting.reminders:
        _ref.read(reminderSettingsProvider.notifier).reload();
      case SyncedSetting.telemetry:
        final gate = _ref.read(telemetryProvider);
        if (gate is ConsentGate) unawaited(gate.setEnabled(value == 'on'));
    }
  }
}

final accountSettingsProvider = Provider<AccountSettings>(AccountSettings.new);

/// Denetçilerin sağlayıcılarına verilen "değişti" kancası.
VoidCallback pushSetting(Ref ref, SyncedSetting setting) =>
    () => unawaited(ref.read(accountSettingsProvider).push(setting));
