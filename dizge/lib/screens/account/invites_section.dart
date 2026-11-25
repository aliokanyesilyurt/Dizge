/// Bağlantı bölümü (B3): mail davetleri takvime düşsün.
///
/// Gmail'e gelen davetler (Luma, Eventbrite, Zoom…) zaten Google Takvim'e
/// düşüyor; kullanıcı Google Takvim'in gizli iCal linkini bir kez ekler,
/// sunucu 15 dakikada bir okuyup takvime yazar. Plan:
/// docs/etkinlik-baglantisi-plani.md.
///
/// İsteğe bağlı ve varsayılan kapalı. Misafirde kilitli: sunucu işi hesapla
/// çalışır (kullanıcı kararı: giriş yapanla fark görünür olsun).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/event_sources.dart';
import '../../core/features.dart';
import '../../core/screen_shape.dart';
import '../../data/sync/supabase_api.dart';
import '../../models/node.dart';
import '../../models/task.dart';
import '../../theme.dart';
import '../../widgets/color_picker.dart';
import '../auth_gate.dart';
import 'account_tiles.dart';

class InvitesCard extends ConsumerWidget {
  const InvitesCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;

    if (ref.watch(guestModeProvider)) {
      return const StatusTile(
        icon: Ic.lock,
        title: 'Mail davetleri — giriş yapınca açılır',
        subtitle:
            'Davetleri sunucu okuyup takvimine yazar; bu yüzden hesap '
            'gerekiyor. Misafirken planların yalnız bu cihazda.',
      );
    }

    final on = ref.watch(featuresProvider).invitesOn;

    return AccountCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Ic.envelopeSimple, size: I.md, color: c.inkDim),
              const SizedBox(width: S.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Mail davetleri', style: _title(c)),
                    const SizedBox(height: S.xs),
                    Text(
                      'Mailine gelen etkinlik davetleri takvimine kendiliğinden '
                      'düşer. Cevaplamadıkların Havuz\'da bekler.',
                      style: _faint(c),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: S.sm),
              Switch(
                value: on,
                onChanged: (v) =>
                    ref.read(featuresProvider.notifier).setInvites(v),
              ),
            ],
          ),
          if (on) ...[const SizedBox(height: S.md), const _Sources()],
        ],
      ),
    );
  }
}

class _Sources extends ConsumerWidget {
  const _Sources();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final sources = ref.watch(eventSourcesProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...switch (sources) {
          AsyncData(:final value) => [
            for (final s in value) _SourceRow(source: s),
            if (value.isEmpty)
              Text(
                'Henüz link yok. Google Takvim\'in gizli adresini ekle; '
                'Gmail\'e gelen bütün davetler oradan gelir.',
                style: _faint(c),
              ),
          ],
          AsyncError(:final error) => [
            Text(
              error is RemoteException
                  ? error.message
                  : 'Linkler okunamadı. Bağlantını kontrol et.',
              style: _faint(c).copyWith(color: c.warning),
            ),
          ],
          _ => [
            ClipRRect(
              borderRadius: R.radiusHair,
              child: LinearProgressIndicator(
                minHeight: R.hair,
                color: c.accent,
                backgroundColor: c.lineSoft,
              ),
            ),
          ],
        },
        const SizedBox(height: S.md),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: () => showAddEventSourceSheet(context),
            icon: const Icon(Ic.link, size: I.sm),
            label: const Text('Takvim linki ekle'),
          ),
        ),
      ],
    );
  }
}

class _SourceRow extends ConsumerWidget {
  const _SourceRow({required this.source});

  final EventSource source;

  String _status() {
    final error = source.lastError;
    if (error != null && error.isNotEmpty) return error;
    final at = source.lastSyncAt;
    if (at == null) return 'Henüz çekilmedi · ${source.maskedUrl}';
    final count = source.lastCount ?? 0;
    return '$count etkinlik · ${_ago(at)} çekildi';
  }

  Future<void> _run(
    BuildContext context,
    Future<void> Function() action,
    String done,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
      messenger.showSnackBar(SnackBar(content: Text(done)));
    } on RemoteException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Olmadı. Bağlantını kontrol et.')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final failed = (source.lastError ?? '').isNotEmpty;
    final actions = ref.read(eventSourceActionsProvider);

    return Padding(
      padding: const EdgeInsets.only(bottom: S.sm),
      child: Row(
        children: [
          Container(
            width: S.md,
            height: S.md,
            decoration: BoxDecoration(
              color: colorFromHex(source.colorHex),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: S.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(source.label, style: _title(c)),
                Text(
                  _status(),
                  style: _faint(c).copyWith(color: failed ? c.warning : null),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            icon: Icon(Ic.dotsThree, size: I.md, color: c.inkDim),
            tooltip: 'Seçenekler',
            onSelected: (v) => switch (v) {
              'pull' => _run(
                context,
                () => actions.pull(source.id),
                'Çekildi.',
              ),
              _ => _run(
                context,
                () => actions.hide(source.id),
                'Link kaldırıldı. Gelen etkinlikler takvimde kalır.',
              ),
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'pull', child: Text('Şimdi çek')),
              PopupMenuItem(value: 'hide', child: Text('Kaldır')),
            ],
          ),
        ],
      ),
    );
  }
}

String _ago(DateTime at) {
  final d = DateTime.now().difference(at);
  if (d.inMinutes < 1) return 'az önce';
  if (d.inHours < 1) return '${d.inMinutes} dk önce';
  if (d.inDays < 1) return '${d.inHours} sa önce';
  return '${d.inDays} gün önce';
}

TextStyle _title(AppPalette c) =>
    TextStyle(color: c.ink, fontSize: T.body, fontWeight: FontWeight.w600);

TextStyle _faint(AppPalette c) => TextStyle(
  color: c.inkFaint,
  fontSize: T.micro,
  height: 1.4,
  fontWeight: FontWeight.w500,
);

/// Link ekleme sayfası.
Future<void> showAddEventSourceSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _AddSourceSheet(),
    );

class _AddSourceSheet extends ConsumerStatefulWidget {
  const _AddSourceSheet();

  @override
  ConsumerState<_AddSourceSheet> createState() => _AddSourceSheetState();
}

class _AddSourceSheetState extends ConsumerState<_AddSourceSheet> {
  final _label = TextEditingController(text: 'Google');
  final _url = TextEditingController();
  Color _color = kTaskColors.first;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _label.dispose();
    _url.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final url = _url.text.trim();
    if (!url.startsWith('https://')) {
      setState(() => _error = 'Link https:// ile başlamalı.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(eventSourceActionsProvider)
          .add(
            label: _label.text.trim().isEmpty ? 'Takvim' : _label.text,
            url: url,
            colorHex: colorToHex(_color),
          );
      if (mounted) Navigator.of(context).pop();
    } on RemoteException catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = 'Eklenemedi. Bağlantını kontrol et.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        S.xl,
        S.xl,
        S.xl,
        S.xl + sheetBottomInset(context),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Takvim linki ekle',
              style: TextStyle(
                color: c.ink,
                fontSize: T.headline,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: S.lg),
            TextField(
              controller: _label,
              decoration: const InputDecoration(labelText: 'Ad'),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: S.md),
            TextField(
              controller: _url,
              decoration: InputDecoration(
                labelText: 'iCal linki',
                hintText: 'https://calendar.google.com/calendar/ical/…',
                errorText: _error,
              ),
              keyboardType: TextInputType.url,
              autocorrect: false,
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: S.lg),
            Text('Renk', style: _title(c)),
            const SizedBox(height: S.sm),
            ColorDots(
              colors: kTaskColors,
              selected: _color,
              onPick: (v) => setState(() => _color = v),
              allowCustom: false,
            ),
            const SizedBox(height: S.lg),
            const _Help(),
            const SizedBox(height: S.lg),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: Text(_busy ? 'Ekleniyor…' : 'Ekle'),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Linki nereden bulurum?" — iki kaynak, kısa yol.
class _Help extends StatelessWidget {
  const _Help();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    Widget step(String title, String body) => Padding(
      padding: const EdgeInsets.only(top: S.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: _title(c)),
          const SizedBox(height: S.xs),
          Text(body, style: _faint(c)),
        ],
      ),
    );

    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      childrenPadding: EdgeInsets.zero,
      leading: Icon(Ic.info, size: I.md, color: c.inkDim),
      title: Text('Linki nereden bulurum?', style: _title(c)),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        step(
          'Gmail davetleri (Google Takvim)',
          '1. Bilgisayarda calendar.google.com → sağ üstte Ayarlar.\n'
              '2. Solda takviminin adı → "Takvimi entegre et" → '
              '"iCal biçiminde gizli adres"i kopyala.\n'
              '3. Davetlerin takvime düşmesi için: Ayarlar → Etkinlik '
              'ayarları → "Davetiyeleri takvimime ekle" → Herkesten.',
        ),
        step(
          'Luma',
          'Luma\'da profilin → Takvim aboneliği (iCal) linkini kopyala. '
              'Gmail kullanıyorsan gerek yok: Luma davetleri zaten Google '
              'Takvim üzerinden gelir.',
        ),
        step(
          'Gizli tut',
          'Bu link takvimini okumaya yeter. Dizge onu yalnız sunucuda '
              'saklar, ekranda kısaltılmış hâlini gösterir.',
        ),
      ],
    );
  }
}
