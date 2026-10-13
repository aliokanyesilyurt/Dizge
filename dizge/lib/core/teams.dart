import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/sync/remote_gateway.dart';
import '../data/sync/supabase_api.dart';
import '../models/team.dart';

/// Ekip işlemleri (B1–B3). [RemoteGateway]'den ayrı bir arayüz: o arayüzü
/// uygulayan test sahteleri ekipten habersiz kalabilsin. Sunucuya giden her
/// şey `rpc` kapısından (göç 09'un fonksiyonları).
///
/// Hepsi **çevrimiçi ister**, grup işlemleri gibi (Y4f): kuyruk yok.
abstract class TeamGateway {
  Future<List<Team>> fetchTeams(String groupId);
  Future<String> createTeam(String groupId, String name, {int? color});
  Future<void> updateTeam(Team team);
  Future<void> deleteTeam(String teamId);

  /// Ekibe koyar ([joined]) ya da çıkarır. Sahip herkesi, üye kendini.
  Future<void> setTeamMember(String teamId, String userId, bool joined);
}

/// Sunucusuz kurulum: ekip yok, kurulamaz. Sessizce "kuruldu" demek grup
/// işlemlerindeki gerekçeyle yanlış olurdu.
class NoopTeamGateway implements TeamGateway {
  const NoopTeamGateway();

  static const _offline = RemoteException(
    'Ekipler için çevrimiçi bir hesap gerekiyor.',
    fatal: true,
  );

  @override
  Future<List<Team>> fetchTeams(String groupId) async => const [];

  @override
  Future<String> createTeam(String groupId, String name, {int? color}) =>
      Future.error(_offline);

  @override
  Future<void> updateTeam(Team team) => Future.error(_offline);

  @override
  Future<void> deleteTeam(String teamId) => Future.error(_offline);

  @override
  Future<void> setTeamMember(String teamId, String userId, bool joined) =>
      Future.error(_offline);
}

/// Sunucu kapısı ekipleri biliyorsa o, bilmiyorsa sunucusuz hâli.
final teamGatewayProvider = Provider<TeamGateway>((ref) {
  final gateway = ref.watch(remoteGatewayProvider);
  return gateway is TeamGateway
      ? gateway as TeamGateway
      : const NoopTeamGateway();
});

/// Bir grubun ekipleri. Değişiklikten sonra [TeamActions] tazeler.
final teamsProvider = FutureProvider.family<List<Team>, String>(
  (ref, groupId) => ref.watch(teamGatewayProvider).fetchTeams(groupId),
);

/// Ekip kurmak, düzenlemek, silmek ve üyelik. Her işlemden sonra grubun
/// listesi sunucudan yeniden okunur: iyimser yerel kopya tutmaya değmeyecek
/// kadar seyrek işlemler.
class TeamActions {
  const TeamActions(this._ref);

  final Ref _ref;

  TeamGateway get _gateway => _ref.read(teamGatewayProvider);

  Future<void> create(String groupId, String name, {int? color}) async {
    await _gateway.createTeam(groupId, name.trim(), color: color);
    _ref.invalidate(teamsProvider(groupId));
  }

  Future<void> update(Team team) async {
    await _gateway.updateTeam(team);
    _ref.invalidate(teamsProvider(team.groupId));
  }

  Future<void> delete(Team team) async {
    await _gateway.deleteTeam(team.id);
    _ref.invalidate(teamsProvider(team.groupId));
  }

  Future<void> setMember(Team team, String userId, bool joined) async {
    await _gateway.setTeamMember(team.id, userId, joined);
    _ref.invalidate(teamsProvider(team.groupId));
  }
}

final teamActionsProvider = Provider<TeamActions>(TeamActions.new);
