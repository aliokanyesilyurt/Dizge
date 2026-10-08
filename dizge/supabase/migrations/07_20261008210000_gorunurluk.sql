-- =============================================================================
-- 07 — Görünürlük katmanları: üyeler birbirinin kişisel takvimini ne kadar görür
--
-- Plan: docs/ekip-ozellikleri-plani.md §4 (E1).
--
-- Neden RLS değil: RLS satır süzer, sütun boşaltamaz. Üstelik başlık bir sütun
-- değil, `payload` JSON'unun içinde (plan §3 D1). Bu yüzden başkalarının
-- kişisel satırlarına `nodes_access` hiçbir erişim açmıyor — açmaya devam
-- etmiyor. Tek kapı aşağıdaki `member_calendar`: payload'ı görünürlük düzeyine
-- göre **sunucuda** budar; gizli alanlar istemciye hiç inmez.
--
-- Eklemeli: sütunun varsayılanı var, eski istemci onu hiç okumasa da bir şey
-- kırılmıyor. Göç çalıştırılmadan yeni istemci çalışırsa üye takvimi "henüz
-- açılmadı" der, gerisi bugünkü gibi.
--
-- Çalıştırma sırası: 06'dan sonra. İki kez yapıştırmak zararsız.
-- =============================================================================


-- -----------------------------------------------------------------------------
-- 1. Düzey: grup başına, varsayılan en kapalısı (karar K1, K2 — 8 Ekim)
--
-- `profiles`'ta değil `group_members`'ta: aynı kişi ailesine her şeyini, iş
-- grubuna yalnız dolu/boş bilgisini göstermek isteyebilir. Varsayılan
-- `busy_only`: kimsenin takvimi o istemeden açılmaz.
-- -----------------------------------------------------------------------------

do $$
begin
  if not exists (select 1 from pg_type where typname = 'visibility_level') then
    create type public.visibility_level as enum (
      'busy_only', 'titles_only', 'full_transparency'
    );
  end if;
end $$;

alter table public.group_members
  add column if not exists visibility_level public.visibility_level
    not null default 'busy_only';


-- -----------------------------------------------------------------------------
-- 2. Kendi düzeyini değiştirmek
--
-- `group_members`'a doğrudan yazan bir politika yok (03'ün kuralı, şema testi
-- bekçisi): üyelik satırı yalnız fonksiyonlardan değişir. Burada da öyle —
-- ve yalnız **kendi** satırı, yalnız bu sütun.
-- -----------------------------------------------------------------------------

create or replace function public.set_my_visibility(
  gid uuid,
  lvl public.visibility_level
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  update public.group_members
     set visibility_level = lvl
   where group_id = gid and user_id = (select auth.uid());

  if not found then
    raise exception 'bu grubun üyesi değilsin' using errcode = '42501';
  end if;
end;
$$;


-- -----------------------------------------------------------------------------
-- 3. Üyelerin kişisel takvimi, budanmış
--
-- Döndürdüğü: çağıranın üyesi olduğu `gid` grubundaki **diğer** üyelerin
-- kişisel (`group_id is null`), silinmemiş, havuzda olmayan işleri.
--
-- Budama bir **beyaz liste**: `busy_only` yalnız zamanı anlatan anahtarları
-- taşır. Modele yarın eklenecek bir alan (örneğin bir konum) kendiliğinden
-- gizli kalır; kara liste olsaydı kendiliğinden açılırdı. Kategori de
-- gizlidir — rengi bile işin türünü ele verir.
--
-- Tekrar kuralı her düzeyde gider: haftalık bir dersin dolu saatleri ancak
-- kural açılarak bulunur. Aralık süzgeci de bu yüzden "tekrarlayan her iş +
-- tarihi aralıkta olan tek seferlik işler".
--
-- Grup işleri (`group_id` dolu) dönmez: o grubun üyesi zaten onları ortak
-- takvimde görüyor, başka gruplarınkini görmemeli.
-- -----------------------------------------------------------------------------

create or replace function public.member_calendar(
  gid uuid,
  range_from date,
  range_to date
)
returns table (
  user_id uuid,
  id text,
  level public.visibility_level,
  payload jsonb
)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select
    n.owner_id,
    n.id,
    gm.visibility_level,
    case gm.visibility_level
      when 'full_transparency' then n.payload
      else jsonb_strip_nulls(jsonb_build_object(
        'kind',          n.payload -> 'kind',
        'id',            n.payload -> 'id',
        'startHour',     n.payload -> 'startHour',
        'durationHours', n.payload -> 'durationHours',
        'windowStart',   n.payload -> 'windowStart',
        'windowEnd',     n.payload -> 'windowEnd',
        'timesOfDay',    n.payload -> 'timesOfDay',
        'repeat',        n.payload -> 'repeat',
        'date',          n.payload -> 'date',
        'isFixed',       n.payload -> 'isFixed',
        'completedOn',   n.payload -> 'completedOn',
        'skippedOn',     n.payload -> 'skippedOn',
        'createdAt',     n.payload -> 'createdAt',
        'updatedAt',     n.payload -> 'updatedAt',
        'title',         case when gm.visibility_level = 'titles_only'
                              then n.payload -> 'title' end
      ))
    end
  from public.group_members gm
  join public.nodes n on n.owner_id = gm.user_id
  where gm.group_id = gid
    and public.is_group_member(gid)
    and gm.user_id <> (select auth.uid())
    and n.kind = 'task'
    and n.deleted_at is null
    and n.group_id is null
    and coalesce((n.payload ->> 'inPool')::boolean, false) = false
    -- İki aydan geniş aralık istenmez: tek çağrıda birinin bütün geçmişini
    -- çekmenin yolu olmasın.
    and range_to >= range_from
    and range_to - range_from <= 62
    and (
      coalesce(n.payload -> 'repeat' ->> 'type', 'once') <> 'once'
      or (n.payload ->> 'date') between range_from::text and range_to::text
    );
$$;
