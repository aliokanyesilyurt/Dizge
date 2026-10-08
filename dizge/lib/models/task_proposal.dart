import 'package:flutter/foundation.dart';

import 'node.dart';
import 'task.dart';

/// Bir önerinin kararı (E3). `TaskStatus`'tan ayrı bir eksen: "yapıldı mı"
/// değil "kabul edildi mi" (plan §3 D2).
enum ProposalState {
  pending('pending'),
  accepted('accepted'),
  declined('declined'),

  /// Kabul edildi ama alıcı başka bir saate koydu.
  moved('moved');

  const ProposalState(this.wire);

  final String wire;

  bool get isDecided => this != ProposalState.pending;

  /// Bilinmeyen değer bekliyor sayılmaz: karar verilmemiş gibi gösterip
  /// yeniden "Kabul et" dedirtmek sunucuda hataya düşerdi.
  static ProposalState fromWire(Object? v) => ProposalState.values.firstWhere(
    (s) => s.wire == v,
    orElse: () => ProposalState.declined,
  );
}

/// Başkasının takvimine önerilen bir iş (E3).
///
/// Takvime ancak kabul edilince girer; o ana kadar `AppStore`'da yok. Bu
/// yüzden kapasite ve pasta grafiği onu hiç görmez.
@immutable
class TaskProposal {
  const TaskProposal({
    required this.id,
    required this.groupId,
    required this.fromUser,
    required this.toUser,
    required this.task,
    required this.state,
    required this.createdAt,
    this.decidedAt,
  });

  final String id;
  final String groupId;
  final String fromUser;
  final String toUser;

  /// Önerilen iş; kimliği önerinin kimliği (takvimdeki bir işle karışmasın).
  final Task task;
  final ProposalState state;
  final DateTime createdAt;
  final DateTime? decidedAt;

  bool get isPending => state == ProposalState.pending;

  factory TaskProposal.fromRow(Map<String, dynamic> row) {
    final id = (row['id'] as String?) ?? '';
    final payload = ((row['payload'] as Map?) ?? const {})
        .cast<String, dynamic>();
    return TaskProposal(
      id: id,
      groupId: (row['group_id'] as String?) ?? '',
      fromUser: (row['from_user'] as String?) ?? '',
      toUser: (row['to_user'] as String?) ?? '',
      task: Task.fromJson({...payload, 'id': 'proposal-$id'}),
      state: ProposalState.fromWire(row['state']),
      createdAt: readDate(row['created_at']),
      decidedAt: readDateOrNull(row['decided_at']),
    );
  }

  /// Sunucuya giden öneri gövdesi. Yalnız sunucunun beyaz listesindeki
  /// alanlar: fazlasını göndermek sessizce atılırdı, yanıltıcı olurdu.
  static Map<String, dynamic> payloadOf(Task t) => {
    'title': t.title.trim(),
    if (t.note.isNotEmpty) 'body': t.note,
    if (t.place.isNotEmpty) 'place': t.place,
    'colorHex': colorToHex(t.color),
    'date': dateToKey(t.date),
    'startHour': t.startHour,
    'durationHours': t.durationHours,
  };
}
