import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Şemanın kendisi Dart değil, ama **güvenliği** Dart'tan doğrulanabilir.
///
/// Bu dosyanın var olma sebebi tek bir satır risk: RLS politikası yazılmamış
/// bir tablo, anon anahtarı olan herkese bütün kullanıcıların takvimini açar.
/// Şemayı elle gözden geçirmek buna yeterli bir bekçi değil — dördüncü tablo
/// eklendiği gün gözden kaçar. Bu yüzden kural test:
///
///   *`public` altında oluşturulan **her** tabloda RLS açık ve en az bir
///    politika olmalı.*
void main() {
  late final String sql;
  late final List<String> tables;

  setUpAll(() {
    final dir = Directory('supabase/migrations');
    expect(
      dir.existsSync(),
      isTrue,
      reason: 'supabase/migrations bulunamadı — şema repoda durmalı',
    );

    // Tek bir dosya değil, **bütün** migration'lar. Bekçinin değeri geleceğe
    // bakmasında: gruplar ikinci bir migration'la yeni tablolar getirecek ve
    // o tabloların RLS'i de burada denetlenmeli. Tek dosyaya bağlı kalsaydı
    // test yeşil kalır, açık büyürdü.
    final files =
        dir
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('.sql'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));

    expect(files, isNotEmpty, reason: 'en az bir migration dosyası bulunmalı');

    // Karşılaştırmalar küçük harf ve tek boşluk üzerinden: SQL büyük/küçük
    // harfe duyarsız ve sütun hizalaması bir okunurluk tercihi. Güvenlik
    // testinin ikisine de bağlanmaması gerekir — `alter table public.nodes`
    // ile `alter table  public.nodes` aynı şeydir.
    sql = files
        .map((f) => f.readAsStringSync())
        .join('\n')
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), ' ');

    tables = RegExp(
      r'create\s+table\s+(?:if\s+not\s+exists\s+)?public\.(\w+)',
    ).allMatches(sql).map((m) => m.group(1)!).toList();
  });

  group('şema güvenliği', () {
    test('şema en az üç tablo tanımlar', () {
      // Plan B1: nodes, habits, categories. Test sayıyı çakmıyor, yalnız
      // şemanın gerçekten dolu olduğunu doğruluyor.
      expect(tables, containsAll(['nodes', 'habits', 'categories']));
    });

    test('her tabloda RLS açık', () {
      for (final t in tables) {
        expect(
          sql,
          contains('alter table public.$t enable row level security'),
          reason: '$t tablosunda RLS açılmamış — tablo herkese açık',
        );
      }
    });

    test('her tablonun en az bir politikası var', () {
      for (final t in tables) {
        // RLS açık ama politika yoksa tablo kimseye açık olmaz; sessizce
        // "hiçbir şey senkronlanmıyor" hatası verir. O da bir bozukluk.
        expect(
          RegExp('create\\s+policy[^;]+?on\\s+public\\.$t\\b').hasMatch(sql),
          isTrue,
          reason: '$t tablosunun politikası yok',
        );
      }
    });

    test('her politika sahipliği auth.uid() ile kısıtlar', () {
      final policies = RegExp(
        r'create\s+policy(.*?);',
        dotAll: true,
      ).allMatches(sql).map((m) => m.group(1)!);

      expect(policies, isNotEmpty);
      for (final p in policies) {
        expect(
          p,
          contains('auth.uid()'),
          reason: 'auth.uid() geçmeyen politika sahipliği kısıtlamıyor: $p',
        );
      }
    });

    test('yazan politikalar with check taşır', () {
      // `using` yalnız okumayı süzer. `with check` olmadan kullanıcı, başka
      // birinin user_id'siyle satır **yazabilir**.
      final policies = RegExp(r'create\s+policy(.*?);', dotAll: true)
          .allMatches(sql)
          .map((m) => m.group(1)!)
          .where((p) => p.contains('for all') || p.contains('for insert'));

      expect(policies, isNotEmpty);
      for (final p in policies) {
        expect(
          p,
          contains('with check'),
          reason: 'yazmaya izin veren politikada with check yok: $p',
        );
      }
    });
  });

  group('gruplar (Y3)', () {
    test('grup tabloları şemada', () {
      expect(tables, containsAll(['groups', 'group_members', 'group_invites']));
    });

    test('hiçbir politika group_members tablosunu doğrudan sorgulamaz', () {
      // Y3c'nin bekçisi. Politikanın içine `select ... from group_members`
      // yazmak iki ayrı şekilde bozuk:
      //
      //   * `group_members`'ın **kendi** politikası aynı tabloya bakınca
      //     Postgres `infinite recursion detected in policy` der;
      //   * alt sorgu satır başına değerlendirilirse büyük takvimde sorgu
      //     çöker.
      //
      // Doğrusu `security definer` + `stable` yardımcı fonksiyon. Bu test o
      // kararı, altı ay sonra "tek satırlık bir alt sorgu" yazacak olan kişi
      // için yerinde tutuyor.
      final policies = RegExp(
        r'create\s+policy(.*?);',
        dotAll: true,
      ).allMatches(sql).map((m) => m.group(1)!);

      for (final p in policies) {
        expect(
          p.contains('from group_members') ||
              p.contains('from public.group_members'),
          isFalse,
          reason: 'politika group_members\'ı doğrudan sorguluyor: $p',
        );
      }
    });

    test('üyelik yardımcıları security definer ve stable', () {
      // `definer` olmasa özyinelemeyi kıramaz, `stable` olmasa politikadaki
      // `(select ...)` sarmalı satır başına çalışmayı engelleyemez.
      for (final name in [
        'my_group_ids',
        'is_group_member',
        'is_group_owner',
      ]) {
        final fn = RegExp(
          'create\\s+(?:or\\s+replace\\s+)?function\\s+public\\.$name(.*?)\\\$\\\$',
          dotAll: true,
        ).firstMatch(sql);

        expect(fn, isNotNull, reason: '$name tanımlı değil');
        expect(fn!.group(1), contains('security definer'), reason: name);
        expect(fn.group(1), contains('stable'), reason: name);
      }
    });

    test('daveti kabul eden fonksiyon definer', () {
      // Daveti kabul eden kişi henüz üye değil: RLS'e göre ne grubu ne daveti
      // görebilir. `invoker` olsaydı fonksiyon kendi okuyamadığı satırı
      // doğrulamaya çalışırdı.
      final fn = RegExp(
        r'create\s+(?:or\s+replace\s+)?function\s+public\.accept_invite(.*?)\$\$',
        dotAll: true,
      ).firstMatch(sql);

      expect(fn, isNotNull, reason: 'accept_invite tanımlı değil');
      expect(fn!.group(1), contains('security definer'));
    });

    test('üyelik satırına doğrudan yazan politika yok', () {
      // Üyelik yalnız `accept_invite` üzerinden açılır. Buraya bir insert
      // politikası girerse davet akışının yanından ikinci bir kapı açılır.
      final writes = RegExp(r'create\s+policy(.*?);', dotAll: true)
          .allMatches(sql)
          .map((m) => m.group(1)!)
          .where((p) => p.contains('on public.group_members'))
          .where(
            (p) =>
                p.contains('for all') ||
                p.contains('for insert') ||
                p.contains('for update'),
          );

      expect(
        writes,
        isEmpty,
        reason: 'group_members yazma politikası taşıyor: $writes',
      );
    });
  });

  /// E1 — başkasının kişisel takvimi yalnız budanmış hâlde, tek kapıdan.
  group('görünürlük (E1)', () {
    String body(String name) {
      final m = RegExp(
        'function\\s+public\\.$name(.*?)\\\$\\\$(.*?)\\\$\\\$',
        dotAll: true,
      ).firstMatch(sql);
      expect(m, isNotNull, reason: '$name tanımlı değil');
      return '${m!.group(1)} ${m.group(2)}';
    }

    test('member_calendar definer, stable ve üyelik şartlı', () {
      final fn = body('member_calendar');
      expect(fn, contains('security definer'));
      expect(fn, contains('stable'));
      expect(fn, contains('is_group_member(gid)'));
      // Grup işleri ve çağıranın kendi satırları bu kapıdan dönmez.
      expect(fn, contains('group_id is null'));
      expect(fn, contains('<> (select auth.uid())'));
      // 03'ten beri sahiplik sütunu `owner_id`; `nodes.user_id` yok.
      expect(fn, isNot(contains('n.user_id')));
      expect(fn, contains('n.owner_id = gm.user_id'));
    });

    test('budama beyaz liste: ayrıntı anahtarları hiç anılmıyor', () {
      // Kara liste olsaydı modele eklenen her yeni alan kendiliğinden açılırdı.
      final fn = body('member_calendar');
      for (final key in [
        'body',
        'place',
        'sketch',
        'tags',
        'categoryname',
        'colorhex',
      ]) {
        expect(fn, isNot(contains("'$key'")), reason: '$key sızıyor');
      }
    });

    test('düzeyi yalnız sahibi, yalnız fonksiyondan değiştirir', () {
      final fn = body('set_my_visibility');
      expect(fn, contains('security definer'));
      expect(fn, contains('user_id = (select auth.uid())'));
    });
  });

  /// E3 — öneri yalnız iki taraf arasında, takvime yalnız alıcının kararıyla.
  group('görev önerileri (E3)', () {
    String body(String name) {
      final m = RegExp(
        'function\\s+public\\.$name(.*?)\\\$\\\$(.*?)\\\$\\\$',
        dotAll: true,
      ).firstMatch(sql);
      expect(m, isNotNull, reason: '$name tanımlı değil');
      return '${m!.group(1)} ${m.group(2)}';
    }

    test('tablo var ve yalnız okuma politikası taşıyor', () {
      expect(tables, contains('task_proposals'));
      final policies = RegExp(
        r'create\s+policy\s+\w+\s+on\s+public\.task_proposals\b([^;]*);',
        dotAll: true,
      ).allMatches(sql).map((m) => m.group(1)!).toList();
      expect(policies, isNotEmpty);
      for (final p in policies) {
        expect(p, contains('for select'), reason: 'yazma kapısı açık: $p');
        expect(p, contains('from_user = (select auth.uid())'));
        expect(p, contains('to_user = (select auth.uid())'));
      }
    });

    test('öneri açmak iki tarafın da üyeliğini ister', () {
      final fn = body('propose_task');
      expect(fn, contains('security definer'));
      expect(fn, contains('is_group_member(gid)'));
      expect(fn, contains('user_id = target'));
    });

    test('öneri gövdesi beyaz liste: grup, sahip, tamamlanma geçmez', () {
      final fn = body('propose_task');
      for (final key in [
        'groupid',
        'ownerid',
        'completedon',
        'repeat',
        'inpool',
        'sketch',
      ]) {
        expect(fn, isNot(contains("'$key'")), reason: '$key öneriden geçiyor');
      }
    });

    test('kabul yalnız alıcıdan, kilitli ve alıcının adına yazar', () {
      final fn = body('accept_proposal');
      expect(fn, contains('security definer'));
      expect(fn, contains('for update'));
      expect(fn, contains('p.to_user <> uid'));
      expect(fn, contains("p.state <> 'pending'"));
      // Satır alıcının, kişisel; kimliği sunucu üretir.
      expect(fn, contains('values (uid, nid,'));
      expect(fn, contains('gen_random_uuid()::text'));
    });

    test('ret yalnız alıcıdan ve satırı silmez', () {
      final fn = body('decline_proposal');
      expect(fn, contains('to_user = uid'));
      expect(fn, contains("state = 'declined'"));
      expect(fn, isNot(contains('delete')));
    });

    test("okuma kapısı RLS'i baypas etmez", () {
      expect(body('my_proposals'), contains('security invoker'));
    });

    test('Realtime yayınında', () {
      expect(
        sql,
        contains(
          'alter publication supabase_realtime add table public.task_proposals',
        ),
      );
    });
  });

  group('fonksiyonlar', () {
    test('apply_mutations security invoker', () {
      // Plan B5: `definer` seçilseydi fonksiyon RLS'i baypas ederdi ve doğru
      // user_id yazmak tek başına fonksiyonun dikkatine kalırdı.
      final fn = RegExp(
        r'create\s+(?:or\s+replace\s+)?function\s+public\.apply_mutations(.*?)\$\$',
        dotAll: true,
      ).firstMatch(sql);

      expect(fn, isNotNull, reason: 'apply_mutations tanımlı değil');
      expect(fn!.group(1), contains('security invoker'));
    });

    test('kullanıcı verisine dokunan her fonksiyon search_path sabitler', () {
      // search_path sabitlenmezse, çağıran kendi şemasını öne alıp
      // `public.nodes` yerine kendi tablosunu okutabilir.
      final fns = RegExp(
        r'create\s+(?:or\s+replace\s+)?function\s+public\.(\w+)(.*?)\$\$',
        dotAll: true,
      ).allMatches(sql);

      expect(fns, isNotEmpty);
      for (final f in fns) {
        expect(
          f.group(2),
          contains('search_path'),
          reason: '${f.group(1)} search_path sabitlemiyor',
        );
      }
    });

    test('definer yetkili bakım fonksiyonu herkese açık değil', () {
      // Mezar taşı temizliği bütün kullanıcıların satırlarına dokunur; definer
      // olmak zorunda. O hâlde onu çağırma hakkı geri alınmalı.
      if (!sql.contains('purge_tombstones')) return;
      expect(
        sql,
        contains('revoke execute on function public.purge_tombstones'),
        reason: 'purge_tombstones çağrı hakkı geri alınmamış',
      );
    });
  });

  /// Z8 — yeni model alanları neden sunucu göçü istemiyor.
  ///
  /// İlk şemanın B1 kararı hibrit: sunucunun süzmesi/sıralaması gereken
  /// alanlar tipli sütun, kaydın geri kalanı `payload jsonb`. Saat penceresi
  /// (Z2) ve gün içi tekrarlar (Z6) ikinci gruba düşüyor — payload'ın içinde
  /// gidiyorlar ve sunucu şeması onları hiç tanımak zorunda değil.
  ///
  /// Bu test o kararın bekçisi: `payload` bir gün tipli sütunlara bölünürse
  /// yeni alan eklemek yine migration ister ve burası kırmızıya döner.
  group('Z8 — payload esnekliği', () {
    test('nodes tablosu payload jsonb taşıyor', () {
      expect(sql, contains('payload jsonb'));
    });

    test('istemcinin yeni alanları için tipli sütun yok', () {
      // Varsa, bir migration unutulmuş demektir.
      for (final column in ['window_start', 'window_end', 'times_of_day']) {
        expect(
          sql.contains(column),
          isFalse,
          reason:
              '$column sütunu şemaya girmiş; payload kararı (B1) değişmişse '
              'plan §Z8 yeniden yazılmalı',
        );
      }
    });
  });
}
