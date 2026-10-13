import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/sync/remote_gateway.dart';
import '../models/task.dart';
import '../models/task_proposal.dart';
import 'auth_service.dart';

/// Görev önerileri (E3): bana yapılanlar ve benim yaptıklarım.
///
/// Depoya (`AppStore`) girmezler. Bekleyen bir öneri henüz kimsenin işi
/// değil; depoya girseydi senkron motoru onu kendi satırı sanıp göndermeye,
/// kapasite ve pasta grafiği de onu saymaya kalkardı. Kabul edilen öneri
/// takvime **sunucudan** gelir — `accept_proposal` satırı yazar, artımlı
/// çekim onu getirir.
///
/// Tazeleme Realtime sinyaliyle: `task_proposals` aynı kanalda (migration 08
/// §7). Sinyal kaçarsa bir sonraki açılışta ya da elle tazelemede yakalanır;
/// doğruluk ona bağlı değil.
class ProposalsController extends AsyncNotifier<List<TaskProposal>> {
  RemoteGateway get _gateway => ref.read(remoteGatewayProvider);

  @override
  Future<List<TaskProposal>> build() async {
    final gateway = ref.watch(remoteGatewayProvider);
    // Oturum değişince liste de değişmeli: başkasının önerileri bir kare
    // bile görünmesin.
    ref.watch(authUserProvider.select((u) => u.valueOrNull?.id));
    if (!gateway.isConfigured) return const [];

    final sub = gateway.remoteChanges.listen((_) => unawaited(refresh()));
    ref.onDispose(sub.cancel);

    try {
      return await gateway.fetchProposals();
    } catch (_) {
      // Göç çalışmamışsa ya da bağlantı yoksa: öneri yok sayılır, takvimin
      // geri kalanı etkilenmez.
      return const [];
    }
  }

  /// Listeyi yeniden çeker. Başarısız olursa eldeki liste kalır.
  Future<void> refresh() async {
    try {
      final next = await _gateway.fetchProposals();
      state = AsyncData(next);
    } catch (_) {}
  }

  Future<void> propose(String groupId, String toUser, Task task) async {
    await _gateway.proposeTask(groupId, toUser, task);
    await refresh();
  }

  /// Aynı işi birden çok kişiye önerir (B3, ekibe öneri): her alıcıya ayrı
  /// bir öneri. Biri düşse de ötekiler gider; gönderilebilenlerin sayısı ve
  /// varsa ilk hata döner. Liste sonda **bir kez** tazelenir.
  Future<(int sent, Object? error)> proposeMany(
    String groupId,
    List<String> toUsers,
    Task task,
  ) async {
    final gateway = _gateway;
    var sent = 0;
    Object? error;
    for (final to in toUsers) {
      try {
        await gateway.proposeTask(groupId, to, task);
        sent++;
      } catch (e) {
        error ??= e;
      }
    }
    if (sent > 0) await refresh();
    return (sent, error);
  }

  Future<void> accept(
    TaskProposal p, {
    DateTime? date,
    double? startHour,
  }) async {
    await _gateway.acceptProposal(p.id, date: date, startHour: startHour);
    _drop(p.id);
    await refresh();
  }

  Future<void> decline(TaskProposal p) async {
    await _gateway.declineProposal(p.id);
    _drop(p.id);
    await refresh();
  }

  /// Karar verilen öneri ekrandan hemen kalksın; sunucunun cevabını
  /// beklerken aynı bloğa ikinci kez dokunulmasın.
  void _drop(String id) {
    final list = state.valueOrNull;
    if (list == null) return;
    state = AsyncData([
      for (final p in list)
        if (p.id != id) p,
    ]);
  }
}

final proposalsProvider =
    AsyncNotifierProvider<ProposalsController, List<TaskProposal>>(
      ProposalsController.new,
    );

/// Bana yapılmış, bekleyen öneriler.
final incomingProposalsProvider = Provider<List<TaskProposal>>((ref) {
  final me = ref.watch(authUserProvider).valueOrNull?.id;
  final all = ref.watch(proposalsProvider).valueOrNull ?? const [];
  if (me == null) return const [];
  return [
    for (final p in all)
      if (p.toUser == me && p.isPending) p,
  ];
});

/// Benim yaptığım, bekleyen öneriler.
final outgoingProposalsProvider = Provider<List<TaskProposal>>((ref) {
  final me = ref.watch(authUserProvider).valueOrNull?.id;
  final all = ref.watch(proposalsProvider).valueOrNull ?? const [];
  if (me == null) return const [];
  return [
    for (final p in all)
      if (p.fromUser == me && p.isPending) p,
  ];
});

/// [prev]'de bekleyen, [next]'te karara bağlanmış ve **benim yaptığım**
/// öneriler: önerene "kabul etti / reddetti" bildirimi bunlar için çıkar.
///
/// İlk yüklemede ([prev] null) boş: uygulama açılırken bir hafta önceki
/// kararları yeniden duyurmak gürültü olurdu.
List<TaskProposal> newlyDecided(
  List<TaskProposal>? prev,
  List<TaskProposal> next,
  String? me,
) {
  if (prev == null || me == null) return const [];
  final pending = {
    for (final p in prev)
      if (p.isPending && p.fromUser == me) p.id,
  };
  return [
    for (final p in next)
      if (p.state.isDecided && pending.contains(p.id)) p,
  ];
}

/// Önereni bilgilendiren cümle.
String decisionMessage(TaskProposal p, String name) {
  final title = p.task.title;
  return switch (p.state) {
    ProposalState.accepted => '$name "$title" önerini kabul etti',
    ProposalState.moved => '$name "$title" önerini başka saate aldı',
    ProposalState.declined => '$name "$title" önerini reddetti',
    ProposalState.pending => '',
  };
}

/// Öneri bloklarının ızgarada kullandığı saydamlık (plan §6: %55).
const double kProposalOpacity = 0.55;
