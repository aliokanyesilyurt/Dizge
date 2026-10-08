import 'task.dart';

/// Paylaşılan bir takvim bağlamı (Y3 şeması, Y4 arayüzü).
///
/// İstemci için grup bir ad, bir kimlik ve (R1) bir renk ile kısa bir
/// açıklama: hangi işlerin birlikte gösterileceğini söyleyen bir etiket. Kimin
/// neyi görebildiğine dair bütün karar sunucuda, RLS'te — bu sınıfta bir yetki
/// alanı yok ve olmamalı.
class Group {
  const Group({
    required this.id,
    required this.name,
    this.ownerId,
    this.description,
    this.colorIndex,
  });

  /// Açıklamanın üst sınırı — sunucudaki `groups_description_length` ile aynı.
  static const int maxDescription = 200;

  final String id;
  final String name;

  /// Grubu kuran kişi. Davet etme ve düzenleme hakkı yalnız onda (Y3f);
  /// arayüz o düğmeleri buna bakarak gösteriyor.
  final String? ownerId;

  /// "Ev işleri ve alışveriş" gibi tek satırlık açıklama; yoksa null.
  final String? description;

  /// Grubun rengi: `kAvatarColors` içindeki **sıra**, hex değil (göç 06 §1).
  /// Null ise renk kimlikten türüyor (`groupColorOf`).
  final int? colorIndex;

  bool isOwnedBy(String? userId) => userId != null && ownerId == userId;

  /// Sunucu satırından — sütun adları snake_case.
  factory Group.fromRow(Map<String, dynamic> row) => Group(
    id: (row['id'] as String?) ?? '',
    name: (row['name'] as String?) ?? '',
    ownerId: row['owner_id'] as String?,
    description: _clean(row['description'] as String?),
    colorIndex: (row['color'] as num?)?.toInt(),
  );

  /// Yerel önbellek için. Çevrimdışı açılışta grup **adlarının** görünmesi
  /// gerekiyor: bağlam seçicide "Kişisel" ile yan yana boş bir satır durması,
  /// kullanıcının grubunun kaybolduğunu sanması demekti.
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'ownerId': ?ownerId,
    'description': ?description,
    'colorIndex': ?colorIndex,
  };

  factory Group.fromJson(Map<String, dynamic> j) => Group(
    id: (j['id'] as String?) ?? '',
    name: (j['name'] as String?) ?? '',
    ownerId: j['ownerId'] as String?,
    description: _clean(j['description'] as String?),
    colorIndex: (j['colorIndex'] as num?)?.toInt(),
  );

  /// Düzenleme sonrası kopya. Açıklama boş dizeyle **silinebiliyor** (null
  /// "değiştirme" demek, `''` "kaldır").
  Group copyWith({String? name, String? description, int? colorIndex}) => Group(
    id: id,
    name: name ?? this.name,
    ownerId: ownerId,
    description: description == null ? this.description : _clean(description),
    colorIndex: colorIndex ?? this.colorIndex,
  );

  static String? _clean(String? s) {
    final t = s?.trim();
    return (t == null || t.isEmpty) ? null : t;
  }

  @override
  bool operator ==(Object other) =>
      other is Group &&
      other.id == id &&
      other.name == name &&
      other.ownerId == ownerId &&
      other.description == description &&
      other.colorIndex == colorIndex;

  @override
  int get hashCode => Object.hash(id, name, ownerId, description, colorIndex);

  @override
  String toString() => 'Group($id, $name)';
}

/// Bir üyenin kişisel takviminin, gruptaki diğerlerine ne kadar göründüğü
/// (E1). Sunucudaki `visibility_level` enum'unun birebir karşılığı; budamayı
/// sunucu yapar (`member_calendar`), istemci yalnız gösterir.
enum VisibilityLevel {
  /// Yalnız dolu/boş: bloklar "Meşgul" yazan gri kutular. Varsayılan (K2).
  busyOnly('busy_only', 'Gizli', 'Yalnız dolu saatlerin görünür'),

  /// Başlıklar görünür, not ve ayrıntı görünmez.
  titlesOnly('titles_only', 'Başlık', 'İşlerinin adları görünür'),

  /// Her şey görünür.
  full('full_transparency', 'Açık', 'İşlerinin tamamı görünür');

  const VisibilityLevel(this.wire, this.label, this.description);

  /// Sunucudaki adı.
  final String wire;
  final String label;
  final String description;

  /// Bilinmeyen ya da eksik değer en kapalı düzeye düşer: göç çalışmamışsa
  /// sütun hiç gelmez, ve yanlışlıkla "açık" sanmak "gizli" sanmaktan kötü.
  static VisibilityLevel fromWire(Object? v) => VisibilityLevel.values
      .firstWhere((l) => l.wire == v, orElse: () => VisibilityLevel.busyOnly);
}

/// Grubun bir üyesi (R3: grup sayfası). Ad ve rozet profil dizininden gelir;
/// burada yalnız kimlik, rol ve görünürlük.
class GroupMember {
  const GroupMember({
    required this.userId,
    required this.isOwner,
    this.visibility = VisibilityLevel.busyOnly,
  });

  final String userId;
  final bool isOwner;
  final VisibilityLevel visibility;

  factory GroupMember.fromRow(Map<String, dynamic> row) => GroupMember(
    userId: (row['user_id'] as String?) ?? '',
    isOwner: row['role'] == 'owner',
    visibility: VisibilityLevel.fromWire(row['visibility_level']),
  );

  GroupMember copyWith({VisibilityLevel? visibility}) => GroupMember(
    userId: userId,
    isOwner: isOwner,
    visibility: visibility ?? this.visibility,
  );

  @override
  bool operator ==(Object other) =>
      other is GroupMember &&
      other.userId == userId &&
      other.isOwner == isOwner &&
      other.visibility == visibility;

  @override
  int get hashCode => Object.hash(userId, isOwner, visibility);
}

/// Bir üyenin kişisel takviminden, sunucunun budayarak gönderdiği bir iş (E1).
///
/// [task] payload'dan kurulur; `busy_only` düzeyinde başlık hiç gelmediği için
/// boştur. "Meşgul mü" sorusu düzeye değil **başlığın gelip gelmediğine**
/// bakar: sunucu yanılıp düzeyi yanlış yazsa bile istemci görmediği bir
/// başlığı uydurmaz.
class MemberTask {
  const MemberTask({
    required this.userId,
    required this.level,
    required this.task,
    required this.hasTitle,
  });

  final String userId;
  final VisibilityLevel level;
  final Task task;
  final bool hasTitle;

  /// Dokunulduğunda ayrıntı gösterilebilir mi: yalnız tam açıklıkta.
  bool get hasDetails => hasTitle && level == VisibilityLevel.full;

  /// Önbelleğe yazılan biçim; [MemberTask.fromRow] onu geri okur. Başlık
  /// gelmemişse önbelleğe de yazılmaz.
  Map<String, dynamic> toRow() => {
    'user_id': userId,
    'id': task.id,
    'level': level.wire,
    'payload': hasTitle ? task.toJson() : (task.toJson()..remove('title')),
  };

  factory MemberTask.fromRow(Map<String, dynamic> row) {
    final payload = ((row['payload'] as Map?) ?? const {})
        .cast<String, dynamic>();
    final title = payload['title'];
    return MemberTask(
      userId: (row['user_id'] as String?) ?? '',
      level: VisibilityLevel.fromWire(row['level']),
      task: Task.fromJson({...payload, 'id': row['id'] ?? payload['id']}),
      hasTitle: title is String && title.trim().isNotEmpty,
    );
  }
}
