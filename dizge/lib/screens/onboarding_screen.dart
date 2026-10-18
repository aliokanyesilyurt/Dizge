import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/features.dart';
import '../core/group_context.dart';
import '../core/theme_mode_controller.dart';
import '../theme.dart';
import '../widgets/group_dialogs.dart';
import 'account/account_tiles.dart';
import 'account/appearance_section.dart';
import 'account/features_section.dart';
import 'account/invites_section.dart';
import 'auth_gate.dart';
import 'group_create_sheet.dart';

/// Başlangıç (Ö2): yeni hesapta takvimden önce bir kez.
///
/// Her adımın ayarı Hesap'taki kartın **kendisi** (tema, kullanım modu,
/// özellikler): iki yerde iki ayrı düğme olsaydı biri ötekinden geri kalırdı.
/// Seçim anında yazılır; "Atla" adımı değiştirmeden geçer, varsayılan kalır.
///
/// Misafirde grup adımı kilitli: gruplar hesapla çalışır. Giriş yapanla
/// aradaki fark bilerek görünür (kullanıcı kararı, 18 Ekim).
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

enum _Step {
  look('Görünüm', 'Dizge sana nasıl görünsün? Sonra Hesap\'tan değişir.'),
  features(
    'Özellikler',
    'Kullanmayacağın bölümü kapat, menün sade kalsın. İçindekiler silinmez.',
  ),
  group('Grup', 'Ailenle, ekibinle ya da arkadaşlarınla ortak takvim.'),
  invites(
    'Davetler',
    'Mailine gelen etkinlik davetleri takvimine düşsün mü? İstersen sonra.',
  ),
  ready('Hazır', 'Seçimlerin aşağıda. Hepsi Hesap\'tan değiştirilebilir.');

  const _Step(this.title, this.subtitle);

  final String title;
  final String subtitle;
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  var _step = _Step.look;

  bool get _last => _step == _Step.ready;

  void _next() {
    if (_last) {
      _finish();
    } else {
      setState(() => _step = _Step.values[_step.index + 1]);
    }
  }

  void _back() => setState(() => _step = _Step.values[_step.index - 1]);

  /// Akış kapanır: kapı [FeaturePrefs.onboardingDone]'ı izliyor, takvim
  /// kendiliğinden açılır.
  void _finish() {
    final notifier = ref.read(featuresProvider.notifier);
    notifier.replace(ref.read(featuresProvider).copyWith(onboardingDone: true));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final total = _Step.values.length;

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(S.xl, S.lg, S.xl, S.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Text(
                        '${_step.index + 1}/$total',
                        style: TextStyle(
                          color: c.inkFaint,
                          fontSize: T.caption,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: S.md),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: R.radiusHair,
                          child: LinearProgressIndicator(
                            value: (_step.index + 1) / total,
                            minHeight: R.hair,
                            color: c.accent,
                            backgroundColor: c.lineSoft,
                          ),
                        ),
                      ),
                      const SizedBox(width: S.md),
                      // Son adımda atlanacak bir şey yok; yeri korunur ki
                      // çizgi zıplamasın.
                      Visibility(
                        visible: !_last,
                        maintainSize: true,
                        maintainAnimation: true,
                        maintainState: true,
                        child: TextButton(
                          onPressed: _next,
                          child: const Text('Atla'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: S.xl),
                  Text(
                    _step.title,
                    style: TextStyle(
                      color: c.ink,
                      fontSize: T.display,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: S.sm),
                  Text(
                    _step.subtitle,
                    style: TextStyle(
                      color: c.inkDim,
                      fontSize: T.strong,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: S.xl),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: Motion.base,
                      child: ListView(
                        key: ValueKey(_step),
                        children: switch (_step) {
                          _Step.look => const [
                            ThemeCard(),
                            SizedBox(height: S.md),
                            UsageModeCard(),
                          ],
                          _Step.features => const [FeaturesCard()],
                          _Step.group => const [_GroupStep()],
                          _Step.invites => const [InvitesCard()],
                          _Step.ready => const [_Summary()],
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: S.lg),
                  Row(
                    children: [
                      if (_step.index > 0)
                        TextButton.icon(
                          onPressed: _back,
                          icon: const Icon(Ic.arrowLeft, size: I.sm),
                          label: const Text('Geri'),
                        ),
                      const Spacer(),
                      FilledButton(
                        onPressed: _next,
                        child: Text(_last ? 'Takvime geç' : 'İleri'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Grup adımı: katıl, kur ya da geç. Misafirde kilitli.
class _GroupStep extends ConsumerWidget {
  const _GroupStep();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;

    if (ref.watch(guestModeProvider)) {
      return AccountCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const StatusTile(
              icon: Ic.lock,
              title: 'Giriş yapınca açılır',
              subtitle:
                  'Gruplar, ortak takvim ve cihazlar arası eşitleme hesapla '
                  'çalışır. Misafirken planların yalnız bu cihazda.',
            ),
            const SizedBox(height: S.md),
            OutlinedButton.icon(
              // Misafirlik biter, kapı karşılama ekranına döner. Akış
              // tamamlanmadı; giriş sonrası kaldığı yerden yeniden sorulur.
              onPressed: () =>
                  ref.read(guestModeProvider.notifier).leaveGuestMode(),
              icon: const Icon(Ic.signIn, size: I.sm),
              label: const Text('Giriş yap'),
            ),
          ],
        ),
      );
    }

    final groups = ref.watch(groupContextProvider).groups;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (groups.isNotEmpty) ...[
          StatusTile(
            icon: Ic.checkCircle,
            iconColor: c.accent,
            title: groups.length == 1
                ? '${groups.first.name} grubundasın'
                : '${groups.length} gruptasın',
            subtitle: 'Menünün üstündeki seçiciden gruplar arasında geçersin.',
          ),
          const SizedBox(height: S.md),
        ],
        AccountCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton.tonalIcon(
                onPressed: () => showAcceptInviteDialog(context),
                icon: const Icon(Ic.users, size: I.sm),
                label: const Text('Davet koduyla katıl'),
              ),
              const SizedBox(height: S.sm),
              OutlinedButton.icon(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  builder: (_) => const GroupCreateSheet(),
                  isScrollControlled: true,
                ),
                icon: const Icon(Ic.plus, size: I.sm),
                label: const Text('Grup kur'),
              ),
              const SizedBox(height: S.sm),
              Text(
                'İstemiyorsan İleri\'ye bas; sonra menüdeki grup seçiciden '
                'katılabilirsin.',
                style: TextStyle(
                  color: c.inkFaint,
                  fontSize: T.micro,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Hazır adımı: seçimlerin özeti.
class _Summary extends ConsumerWidget {
  const _Summary();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final guest = ref.watch(guestModeProvider);
    final prefs = ref.watch(featuresProvider);
    final groups = guest
        ? const <String>[]
        : [for (final g in ref.watch(groupContextProvider).groups) g.name];
    final theme = switch (ref.watch(themeModeProvider)) {
      ThemeMode.light => 'Açık',
      ThemeMode.dark => 'Koyu',
      ThemeMode.system => 'Sistem',
    };
    final off = [
      for (final f in Feature.values)
        if (!prefs.isOn(f)) f.label,
    ];

    Widget line(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: S.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: TextStyle(color: c.inkFaint, fontSize: T.body),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                color: c.ink,
                fontSize: T.body,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );

    return AccountCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          line('Tema', theme),
          line(
            'Kapalı bölümler',
            off.isEmpty ? 'Yok, hepsi açık' : off.join(', '),
          ),
          line(
            'Mail davetleri',
            guest
                ? 'Giriş yapınca'
                : prefs.invitesOn
                ? 'Açık'
                : 'Kapalı',
          ),
          line(
            'Grup',
            guest
                ? 'Giriş yapınca'
                : groups.isEmpty
                ? 'Şimdilik yok'
                : groups.join(', '),
          ),
          const SizedBox(height: S.sm),
          Text(
            guest
                ? 'Misafirken seçimlerin yalnız bu cihazda kalır.'
                : 'Seçimlerin hesabına kaydedildi; yeni cihazda tekrar '
                      'sorulmaz.',
            style: TextStyle(color: c.inkFaint, fontSize: T.micro, height: 1.4),
          ),
        ],
      ),
    );
  }
}
