import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/local_store.dart';
import '../data/persistence_providers.dart';
import '../data/sync/remote_gateway.dart';
import '../screens/auth_gate.dart';
import 'navigation_controller.dart';

/// Kapatılabilen bölümler (Ö1).
///
/// Takvim görünümleri, Yapılacaklar ve Havuz listede yok: uygulamanın omurgası,
/// kapatılamaz. Ajanda da yok: onu kullanım modu (`UsageMode`) yönetiyor, iki
/// ayrı düğme aynı sekmeyi açıp kapatırsa hangisinin kazandığı belirsiz kalırdı.
///
/// **Ad kalıcı:** sunucuya `name` gidiyor. Yeniden adlandırmak kapattığı bölümü
/// başka cihazda "tanınmayan" yapıp açardı.
enum Feature {
  routines(
    AppSection.routines,
    'Rutinler',
    'Her gün ya da her hafta tekrar eden işler',
  ),
  goals(AppSection.goals, 'Hedefler', 'Adım adım ilerleyen büyük görevler'),
  habits(
    AppSection.habits,
    'Alışkanlıklar',
    'Seri tutan alışkanlıklar ve haftalık şerit',
  ),
  notes(AppSection.notes, 'Notlar', 'Birbirine bağlanan notlar'),
  reports(
    AppSection.reports,
    'Raporlar',
    'Haftanın nereye gittiği, kategoriye göre',
  );

  const Feature(this.section, this.label, this.description);

  final AppSection section;
  final String label;
  final String description;

  /// Bölümü bir özelliğe bağlıysa o; omurga bölümlerinde null.
  static Feature? of(AppSection section) =>
      values.where((f) => f.section == section).firstOrNull;
}

/// Hangi bölümlerin kapalı olduğu ve Başlangıç akışının görülüp görülmediği.
///
/// Kapalı küme tutuluyor, açık değil: yeni bir özellik eklendiğinde herkeste
/// açık başlasın. Açık küme tutulsaydı yeni özellik kimsede görünmezdi.
@immutable
class FeaturePrefs {
  const FeaturePrefs({
    this.off = const {},
    this.onboardingDone = false,
    this.invitesOn = false,
  });

  final Set<Feature> off;

  /// Başlangıç akışı (Ö2) tamamlandı ya da atlandı.
  final bool onboardingDone;

  /// Mail davetleri takvime düşsün mü (etkinlik bağlantısı). Varsayılan
  /// **kapalı**: kullanıcının isteğine bağlı. Sunucu da bu anahtara bakıyor
  /// (göç 11, `event_sources_due`); kapalıyken hiçbir link çekilmez.
  final bool invitesOn;

  bool isOn(Feature f) => !off.contains(f);

  /// Bölüm açık mı. Omurga bölümleri her zaman açık.
  bool shows(AppSection section) {
    final f = Feature.of(section);
    return f == null || isOn(f);
  }

  bool get isDefault => off.isEmpty && !onboardingDone && !invitesOn;

  FeaturePrefs copyWith({
    Set<Feature>? off,
    bool? onboardingDone,
    bool? invitesOn,
  }) => FeaturePrefs(
    off: off ?? this.off,
    onboardingDone: onboardingDone ?? this.onboardingDone,
    invitesOn: invitesOn ?? this.invitesOn,
  );

  /// Sunucudaki `user_settings.payload` ile aynı anahtarlar.
  Map<String, dynamic> toJson() => {
    'featuresOff': [for (final f in off) f.name]..sort(),
    'onboardingDone': onboardingDone,
    'invitesOn': invitesOn,
  };

  /// Tanınmayan ad atlanır: başka sürümün kapattığı bir bölüm burada yoksa
  /// görmezden gelinir, açılış düşmez.
  static FeaturePrefs fromJson(Map<String, dynamic> j) => FeaturePrefs(
    off: {
      for (final name in (j['featuresOff'] as List? ?? const []))
        ?Feature.values.where((f) => f.name == name).firstOrNull,
    },
    onboardingDone: j['onboardingDone'] == true,
    invitesOn: j['invitesOn'] == true,
  );

  /// Sunucu satırı bu tercihi hiç taşımıyor mu (hiç kaydedilmemiş).
  static bool absentIn(Map<String, dynamic> j) =>
      !j.containsKey('featuresOff') && !j.containsKey('onboardingDone');

  @override
  bool operator ==(Object other) =>
      other is FeaturePrefs &&
      other.onboardingDone == onboardingDone &&
      other.invitesOn == invitesOn &&
      setEquals(other.off, off);

  @override
  int get hashCode =>
      Object.hash(onboardingDone, invitesOn, Object.hashAllUnordered(off));
}

/// Tercihin sunucu kapısı. [RemoteGateway]'den ayrı ([TeamGateway] gibi):
/// o arayüzü uygulayan test sahteleri ayarlardan habersiz kalabilsin.
abstract class SettingsGateway {
  /// Kullanıcının bütün ayar nesnesi; hiç kaydedilmemişse boş nesne.
  Future<Map<String, dynamic>> fetchSettings();

  /// Verilen anahtarları var olanın üstüne yazar; ötekilere dokunmaz.
  Future<void> saveSettings(Map<String, dynamic> patch);
}

/// Misafir ya da sunucusuz kurulum: tercih yalnız bu cihazda.
///
/// Hata atmıyor, sessiz: misafir için "yerelde kalır" bir arıza değil, giriş
/// yapanla aradaki fark.
class LocalOnlySettingsGateway implements SettingsGateway {
  const LocalOnlySettingsGateway();

  @override
  Future<Map<String, dynamic>> fetchSettings() async => const {};

  @override
  Future<void> saveSettings(Map<String, dynamic> patch) async {}
}

/// Giriş yapmış ve sunucu ayarları biliyorsa o; yoksa yalnız yerel.
///
/// Oturumun o an açık olup olmadığına burada bakılmıyor (`isConfigured` bir
/// sağlayıcı değil, değişince burası yeniden kurulmazdı); oturumsuz çağrıyı
/// kapının kendisi karşılıyor.
final settingsGatewayProvider = Provider<SettingsGateway>((ref) {
  if (ref.watch(guestModeProvider)) return const LocalOnlySettingsGateway();
  final gateway = ref.watch(remoteGatewayProvider);
  return gateway is SettingsGateway
      ? gateway as SettingsGateway
      : const LocalOnlySettingsGateway();
});

/// Tercihin yerel anahtarı.
const String kFeaturesKey = 'settings.features';

/// Tercihi tutar, anında diske yazar ve sunucuyla eşitler.
///
/// Sıra: önce yerel, sonra sunucu. Bir bölümü kapatmak çevrimdışıyken de
/// hemen işe yaramalı; sunucuya gidemeyen değişiklik `pending` olarak bekler
/// ve sonraki [refresh]'te gönderilir. Bekleyen değişiklik varken sunucudan
/// gelen eski kopya onu ezmez.
class FeaturesController extends StateNotifier<FeaturePrefs> {
  /// [initial] yalnız testler için: diskte ne olursa olsun bu tercihle başla
  /// (ör. kapı testlerinde Başlangıç'ı görülmüş say).
  FeaturesController(
    this._store,
    this._gateway, {
    @visibleForTesting FeaturePrefs? initial,
  }) : super(initial ?? _read(_store).$1) {
    _pending = initial == null && _read(_store).$2;
  }

  final LocalStore _store;
  final SettingsGateway _gateway;
  bool _pending = false;

  static (FeaturePrefs, bool) _read(LocalStore store) {
    try {
      final raw = store.readString(kFeaturesKey);
      if (raw == null || raw.isEmpty) return (const FeaturePrefs(), false);
      final j = (jsonDecode(raw) as Map).cast<String, dynamic>();
      return (FeaturePrefs.fromJson(j), j['pending'] == true);
    } catch (_) {
      // Bozuk kayıt yüzünden açılışı düşürmeye değmez: her şey açık.
      return (const FeaturePrefs(), false);
    }
  }

  /// Bir bölümü açar ya da kapatır.
  Future<void> setOn(Feature f, bool on) {
    final off = {...state.off};
    on ? off.remove(f) : off.add(f);
    return _change(state.copyWith(off: off));
  }

  /// Mail davetlerini açar ya da kapatır.
  Future<void> setInvites(bool on) => _change(state.copyWith(invitesOn: on));

  /// Başlangıç akışının sonunda (Ö2) bütün seçimler tek seferde yazılır.
  Future<void> replace(FeaturePrefs next) => _change(next);

  Future<void> _change(FeaturePrefs next) async {
    if (next == state) return;
    state = next;
    _pending = true;
    await _save();
    await _push();
  }

  /// Sunucudan tazeler. Hata yutulur: son bilinen tercih ekranda kalır.
  Future<void> refresh() async {
    try {
      if (_pending) {
        await _push();
        return;
      }
      final remote = await _gateway.fetchSettings();
      if (FeaturePrefs.absentIn(remote)) {
        // Sunucuda hiç yok: misafirken seçilmiş ya da göçten önce yazılmış
        // yerel tercih varsa onu taşı. Varsayılanı göndermeye gerek yok.
        if (!state.isDefault) {
          _pending = true;
          await _push();
        }
        return;
      }
      final next = FeaturePrefs.fromJson(remote);
      if (next != state) {
        state = next;
        await _save();
      }
    } catch (_) {
      // Sessiz: çevrimdışı ya da göç henüz çalıştırılmamış.
    }
  }

  Future<void> _push() async {
    try {
      await _gateway.saveSettings(state.toJson());
      _pending = false;
      await _save();
    } catch (_) {
      // `pending` kalır; sonraki tazelemede tekrar denenir.
    }
  }

  Future<void> _save() async {
    try {
      await _store.writeString(
        kFeaturesKey,
        jsonEncode({...state.toJson(), 'pending': _pending}),
      );
    } catch (_) {
      // Depo kapanmışsa (çıkış sırasında) yazmamak sorun değil.
    }
  }
}

final featuresProvider =
    StateNotifierProvider<FeaturesController, FeaturePrefs>(
      (ref) => FeaturesController(
        ref.watch(localStoreProvider),
        ref.watch(settingsGatewayProvider),
      ),
    );
