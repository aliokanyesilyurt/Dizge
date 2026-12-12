import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:window_manager/window_manager.dart';

import 'bootstrap.dart';
import 'core/theme_mode_controller.dart';
import 'screens/auth_gate.dart';
import 'theme.dart';
import 'theme/shad_bridge.dart';
import 'widgets/ink_layer.dart';
import 'widgets/undo_toast.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Webde uzun basış tarayıcının kendi menüsünü ("kopyala, indir") açıyor ve
  // dokunuşu uygulamadan alıyordu; takvimde uzun basış işi sürüklemek demek.
  if (kIsWeb) await BrowserContextMenu.disableContextMenu();

  if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
    await windowManager.ensureInitialized();
    const windowOptions = WindowOptions(
      minimumSize: Size(400, 600),
      // Başlık 'Dizge' olmak zorunda: Windows'ta Google girişinin dönüşü
      // (dizge://login-callback) yeni bir süreç başlatıyor ve o süreç
      // çalışan örneği FindWindow ile **başlığından** buluyor
      // (windows/runner/main.cpp, SendAppLinkToInstance). Ayrışırsa dönüş
      // ikinci bir pencere açar ve oturum yanlış kopyada açılır.
      title: 'Dizge',
    );
    await windowManager.waitUntilReadyToShow(windowOptions, () async {
      await windowManager.show();
      await windowManager.focus();
    });
  }

  // Depo, telemetri ve senkron kurulur; hazır bir ProviderContainer döner.
  // Böylece uygulamanın ilk karesi kayıtlı verisiyle birlikte çizilir.
  final container = await bootstrap();

  runApp(
    // ProviderScope: tüm Riverpod state'inin kökü. Ekranlar buradan store'a
    // erişir. Container önceden kurulduğu için `UncontrolledProviderScope`.
    UncontrolledProviderScope(
      container: container,
      child: const AppLifecycleFlusher(child: DizgeApp()),
    ),
  );
}

class DizgeApp extends ConsumerWidget {
  const DizgeApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);

    // ShadApp.custom yalnızca `ShadTheme`'i ağaca koyar; yönlendirme,
    // yerelleştirme ve Material bileşenleri altındaki MaterialApp'e bırakır.
    // Uygulama tarih seçici / bottom sheet gibi Material widget'larına bağlı
    // olduğu için ShadApp'in kendi (shadcn-only) kipi kullanılmıyor.
    return ShadApp.custom(
      theme: shadThemeFrom(AppPalette.light),
      darkTheme: shadThemeFrom(AppPalette.dark),
      themeMode: mode,
      appBuilder: (context) => _materialApp(mode),
    );
  }

  Widget _materialApp(ThemeMode mode) {
    return MaterialApp(
      title: 'Dizge',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(brightness: Brightness.light),
      darkTheme: buildAppTheme(brightness: Brightness.dark),
      themeMode: mode,
      // Uygulama tamamen Türkçe; sistem dili ne olursa olsun tarih/saat
      // seçicileri de Türkçe açılsın diye yerel sabitlenir.
      locale: const Locale('tr', 'TR'),
      supportedLocales: const [Locale('tr', 'TR'), Locale('en', 'US')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        // Sistem çubukları temayı izler. `builder` içinde okunuyor çünkü
        // MaterialApp'in teması ancak burada bağlamda hazır.
        final palette = context.colors;
        final barIcons = palette.isDark ? Brightness.light : Brightness.dark;

        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: barIcons,
            statusBarBrightness: palette.brightness,
            systemNavigationBarColor: palette.sidebar,
            systemNavigationBarIconBrightness: barIcons,
          ),
          // Aşırı büyük yazı tipi ölçeği takvim ızgarasını okunmaz hâle
          // getiriyor; erişilebilirlikten tamamen vazgeçmeden makul bir tavan.
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            // `ShadApp.custom` toaster'ı kendisi sarmıyor — o sarmalama
            // yalnızca ShadApp'in kendi (shadcn-only) kipinde var. Geri alma
            // bildirimlerinin bir yuvası olsun diye burada elle kuruluyor.
            //
            // Yeri bilinçli: MaterialApp'in `builder`'ı içinde, yani
            // Directionality ve yerelleştirme hazırken ama ekranların üstünde.
            //
            // Kalem katmanı toast'ların altında, ekranların, sayfaların ve
            // sheet'lerin üstünde (kalem planı Karar Ka).
            child: ToastHost(
              child: InkLayer(child: child ?? const SizedBox.shrink()),
            ),
          ),
        );
      },
      home: const AuthGate(),
    );
  }
}
