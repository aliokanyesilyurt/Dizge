import 'dart:async';

import 'package:dizge/core/auth_service.dart';
import 'package:dizge/core/features.dart';
import 'package:dizge/core/telemetry.dart';
import 'package:dizge/data/app_store.dart';
import 'package:dizge/data/persistence_providers.dart';
import 'package:dizge/theme.dart';
import 'package:dizge/theme/shad_bridge.dart';
import 'package:dizge/widgets/undo_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// Testlerin kök widget'ı — `DizgeApp`'in ağaç yapısını birebir yansıtır.
///
/// Ayrı bir yardımcı olarak duruyor çünkü test doğrudan `MaterialApp` kurarsa
/// `ShadTheme` ağaca hiç girmez: Shad bileşeni kullanan her ekran testte
/// "No ShadTheme widget ancestor found" ile patlar, üstelik gerçek uygulamada
/// sorun yokken. Kökü tek yerde tanımlayıp buradan kullanmak bu ayrışmayı
/// baştan engelliyor.
Widget testApp({
  required Widget home,
  Brightness brightness = Brightness.dark,
}) {
  final palette = brightness == Brightness.light
      ? AppPalette.light
      : AppPalette.dark;

  return ShadApp.custom(
    theme: shadThemeFrom(AppPalette.light),
    darkTheme: shadThemeFrom(AppPalette.dark),
    themeMode: brightness == Brightness.light
        ? ThemeMode.light
        : ThemeMode.dark,
    appBuilder: (context) => MaterialApp(
      theme: buildAppTheme(brightness: palette.brightness),
      locale: const Locale('tr', 'TR'),
      supportedLocales: const [Locale('tr', 'TR'), Locale('en', 'US')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      // Uygulamadaki `builder` ile aynı: `ShadApp.custom` toaster'ı kendisi
      // sarmıyor, geri alma bildirimleri buraya iniyor. Testte de olmalı ki
      // "geri al" akışı gerçek ağaçtaki gibi koşsun.
      builder: (context, child) =>
          ToastHost(child: child ?? const SizedBox.shrink()),
      home: home,
    ),
  );
}

/// Testlerin ortak kabuğu.
///
/// Ekranlar artık Riverpod'a bağlı olduğu için her widget testi bir
/// [ProviderScope] içinde koşmalı. Provider'lar override edilmediği için:
///   * telemetri no-op (test ağa çıkmaz),
///   * depolama bellekte (test diske yazmaz),
///   * senkron motoru yok (test zamanlayıcı bırakmaz).
///
/// [seed] verilirse ağaç çizilmeden önce store'a veri konur.
Future<ProviderContainer> pumpApp(
  WidgetTester tester,
  Widget home, {
  void Function(AppStore store)? seed,
  List<Override> overrides = const [],
  Brightness brightness = Brightness.dark,
  bool onboarded = true,
}) async {
  // Başlangıç (Ö2) varsayılan olarak görülmüş: kapı testleri girişten sonra
  // takvimi bekliyor. Akışın kendisini sınayan test `onboarded: false` verir.
  final container = ProviderContainer(
    overrides: [
      if (onboarded)
        featuresProvider.overrideWith(
          (ref) => FeaturesController(
            ref.watch(localStoreProvider),
            const LocalOnlySettingsGateway(),
            initial: const FeaturePrefs(onboardingDone: true),
          ),
        ),
      ...overrides,
    ],
  );
  addTearDown(container.dispose);

  seed?.call(container.read(appStoreProvider));

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: testApp(home: home, brightness: brightness),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

/// Ekran boyutunu sabitler (duyarlı düzen testleri için).
void useScreenSize(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// Bellekte çalışan oturum servisi. Ağ yok, gerçek Supabase yok.
class FakeAuthService implements AuthService {
  FakeAuthService({AuthUser? user, this.canAuthenticate = true}) : _user = user;

  /// Anahtarsız derlemeyi taklit etmek için `false` verilir: kapı o zaman
  /// açık kalmalı (G2).
  @override
  final bool canAuthenticate;

  AuthUser? _user;
  final _controller = StreamController<AuthUser?>.broadcast();

  /// Bir sonraki çağrının fırlatacağı hata (hata yollarını sınamak için).
  AuthFailure? nextFailure;

  int signOutCount = 0;

  /// Kurtarma kodunun gönderildiği adresler, sırasıyla.
  final List<String> recoveryCodesSentTo = [];

  /// Testin doğru kabul edeceği kod. Başka her şey [AuthFailure] olur.
  String validRecoveryCode = '123456';

  String? lastPasswordUpdate;

  /// Son parola güncellemesinde kullanılan doğrulama kodu (varsa).
  String? lastPasswordCode;

  /// Kayıt e-posta doğrulaması istesin mi? (Sunucuda "Confirm email" açık.)
  bool requireConfirmation = false;

  /// Kayıt doğrulama kodunun yeniden gönderildiği adresler.
  final List<String> signupCodesResentTo = [];

  /// Doğru kabul edilen mevcut parola ([verifyCurrentPassword]).
  String currentPassword = 'eski-parola1';

  int reauthCodesSent = 0;
  int otherSessionsClosed = 0;

  @override
  AuthUser? get currentUser => _user;

  @override
  Stream<AuthUser?> get changes => _controller.stream;

  void _emit(AuthUser? user) {
    _user = user;
    _controller.add(user);
  }

  /// Oturum akışını hataya düşürür: jeton yenilenemedi, sunucu reddetti.
  ///
  /// Kapının hata dalı yalnız böyle sınanabiliyor — `currentUser`'ı null
  /// yapmak "oturum yok" demek, "oturumu okuyamıyorum" demek değil.
  void emitError(Object error) => _controller.addError(error);

  @override
  Future<void> signIn({required String email, required String password}) async {
    final failure = nextFailure;
    if (failure != null) {
      nextFailure = null;
      throw failure;
    }
    _emit(AuthUser(id: 'kullanici-1', email: email));
  }

  @override
  Future<SignUpOutcome> signUp({
    required String email,
    required String password,
  }) async {
    final failure = nextFailure;
    if (failure != null) {
      nextFailure = null;
      throw failure;
    }
    if (requireConfirmation) return SignUpOutcome.needsConfirmation;
    _emit(AuthUser(id: 'kullanici-1', email: email));
    return SignUpOutcome.signedIn;
  }

  @override
  Future<void> verifySignupCode({
    required String email,
    required String code,
  }) async {
    if (code != validRecoveryCode) {
      throw const AuthFailure(
        'Kod geçersiz ya da süresi dolmuş. '
        'Yeni bir kod iste.',
      );
    }
    _emit(AuthUser(id: 'kullanici-1', email: email));
  }

  @override
  Future<void> resendSignupCode(String email) async {
    final failure = nextFailure;
    if (failure != null) {
      nextFailure = null;
      throw failure;
    }
    signupCodesResentTo.add(email);
  }

  @override
  Future<void> signOut() async {
    signOutCount++;
    _emit(null);
  }

  /// Google akışının **başlatıldığı** kaç kez. Gerçek serviste bu çağrı yalnız
  /// tarayıcıyı açar; oturum sonra akıştan gelir. Sahtede de öyle: burada
  /// kullanıcı yayınlanmıyor, testler girişi [emitGoogleReturn] ile taklit
  /// ediyor.
  int googleSignInCount = 0;

  @override
  Future<void> signInWithGoogle() async {
    googleSignInCount++;
    final failure = nextFailure;
    if (failure != null) {
      nextFailure = null;
      throw failure;
    }
  }

  /// Tarayıcıdan dönüşü taklit eder: oturum açılır ve akış haber verir.
  void emitGoogleReturn({String email = 'google@ornek.com'}) =>
      _emit(AuthUser(id: 'kullanici-google', email: email));

  /// Dönüş yolunda çıkan hatayı taklit eder (sağlayıcı kapalı, izin
  /// reddedildi). Gerçek serviste bu hata çağrıya değil **akışa** düşer;
  /// ekranın ikisini de dinlediği ancak böyle sınanabilir.
  void emitGoogleFailure(AuthFailure failure) => _controller.addError(failure);

  @override
  Future<void> sendRecoveryCode(String email) async {
    final failure = nextFailure;
    if (failure != null) {
      nextFailure = null;
      throw failure;
    }
    recoveryCodesSentTo.add(email);
  }

  @override
  Future<void> verifyRecoveryCode({
    required String email,
    required String code,
  }) async {
    if (code != validRecoveryCode) {
      throw const AuthFailure(
        'Kod geçersiz ya da süresi dolmuş. '
        'Yeni bir kod iste.',
      );
    }
    _emit(AuthUser(id: 'kullanici-1', email: email));
  }

  @override
  Future<void> verifyCurrentPassword(String password) async {
    if (password != currentPassword) {
      throw const AuthFailure('Mevcut parola hatalı.');
    }
  }

  @override
  Future<void> sendReauthCode() async {
    final failure = nextFailure;
    if (failure != null) {
      nextFailure = null;
      throw failure;
    }
    reauthCodesSent++;
  }

  @override
  Future<void> updatePassword(
    String password, {
    String? code,
    String? current,
  }) async {
    final failure = nextFailure;
    if (failure != null) {
      nextFailure = null;
      throw failure;
    }
    if (code != null && code != validRecoveryCode) {
      throw const AuthFailure(
        'Doğrulama kodu geçersiz ya da süresi dolmuş. Yeni kod iste.',
      );
    }
    lastPasswordUpdate = password;
    lastPasswordCode = code;
  }

  @override
  Future<void> signOutOtherSessions() async => otherSessionsClosed++;

  void dispose() => _controller.close();
}

/// İçeriye gerçekten ne ulaştığını sayan sahte telemetri.
class RecordingTelemetry implements Telemetry {
  final List<String> events = [];
  final List<String> screens = [];
  int resetCount = 0;

  @override
  void capture(String event, {Map<String, Object>? props}) => events.add(event);

  @override
  void screen(String name, {Map<String, Object>? props}) => screens.add(name);

  @override
  Future<void> identify(String distinctId, {Map<String, Object>? props}) async {
    events.add('identify');
  }

  @override
  Future<void> reset() async => resetCount++;

  @override
  Future<void> flush() async {}
}
