import 'package:flutter/foundation.dart';

/// Grubun içindeki bir ekip (B1, göç 09).
///
/// Discord'daki rol gibi: bir kişi birden çok ekipte olabilir. Bir iş ekibe
/// bağlanınca (`Task.teamId`) onu yalnız ekibin üyeleri, işi yazan ve grubun
/// sahibi görür — süzgeç sunucuda, `nodes_access` politikasında.
@immutable
class Team {
  const Team({
    required this.id,
    required this.groupId,
    required this.name,
    this.color,
    this.position = 0,
    this.members = const {},
  });

  /// Adın üst sınırı — sunucudaki `group_teams.name` kısıtıyla aynı.
  static const int maxName = 40;

  final String id;
  final String groupId;
  final String name;

  /// Grup rengiyle aynı kodlama (`encodePaletteColor`); null ise renk
  /// kimlikten türer.
  final int? color;
  final int position;
  final Set<String> members;

  bool has(String? userId) => userId != null && members.contains(userId);

  /// `group_teams_of` satırından.
  factory Team.fromJson(String groupId, Map<String, dynamic> j) => Team(
    id: (j['id'] as String?) ?? '',
    groupId: groupId,
    name: (j['name'] as String?) ?? '',
    color: (j['color'] as num?)?.toInt(),
    position: (j['position'] as num?)?.toInt() ?? 0,
    members: {
      for (final m in (j['members'] as List? ?? const []))
        if (m is String) m,
    },
  );

  Team copyWith({String? name, int? color, Set<String>? members}) => Team(
    id: id,
    groupId: groupId,
    name: name ?? this.name,
    color: color ?? this.color,
    position: position,
    members: members ?? this.members,
  );

  @override
  bool operator ==(Object other) =>
      other is Team &&
      other.id == id &&
      other.name == name &&
      other.color == color &&
      other.position == position &&
      setEquals(other.members, members);

  @override
  int get hashCode =>
      Object.hash(id, name, color, position, Object.hashAllUnordered(members));
}
