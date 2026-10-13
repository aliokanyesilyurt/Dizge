-- =============================================================================
-- 09 — Ekipler: grup içinde ekipler, üyelik ve ekibe bağlı işlerin görünürlüğü
--
-- Plan: docs/renk-bolum-hedef-plani.md §B (kararlar S3, S4 — 13 Ekim 2026).
-- Durum: yazıldı, panoda **henüz çalıştırılmadı**.
--
-- Discord'daki rol–kanal gibi: bir kişi birden çok ekipte olabilir; grup
-- sahibi kişiyi ekibe koyar, kişi kendisi de katılıp ayrılabilir. Bir iş bir
-- ekibe bağlanınca (payload'da `teamId`) o işi yalnız ekibin üyeleri, işi
-- yazan ve grubun sahibi görür.
--
-- Neden `teamId` payload'da, ayrı bir sütunda değil: sütun olsaydı
-- `apply_mutations` (06) yeniden yazılmak zorundaydı — sunucunun en ağır
-- fonksiyonu, LWW hakemi. Payload'ı okuyan bir politika aynı işi görüyor ve
-- `group_id`'nin taşındığı yolun hiçbirine dokunmuyor.
--
-- Yazma yolu yalnız fonksiyonlar (03 §4c ve 08 ile aynı kural): ekip ve
-- üyelik tablolarına doğrudan yazan politika yok.
--
-- Eklemeli: yeni iki tablo, yeni fonksiyonlar ve `nodes_access`'in okuma
-- şartına bir ek. Göç çalıştırılmadan yeni istemci çalışırsa grup sayfasında
-- "Ekipler henüz açılmadı" yazar; `teamId` taşıyan bir iş herkese görünür —
-- bugünkü davranış.
--
-- Bilinen sınır: bir iş sonradan ekibe bağlanırsa, erişimini kaybeden üyenin
-- cihazındaki kopya artımlı çekimle silinmez (satır ona artık hiç gelmiyor).
-- Tam çekimde (yeniden giriş) düşer.
--
-- Çalıştırma sırası: 08'den sonra. İki kez yapıştırmak zararsız.
-- =============================================================================


-- -----------------------------------------------------------------------------
-- 1. Tablolar
--
-- `color` grup rengiyle aynı kodlama: palet sırası ya da 0x4000 bitiyle özel
-- renk (istemcide `encodePaletteColor`). Bu yüzden yalnız `>= 0`.
-- -----------------------------------------------------------------------------

create table if not exists public.group_teams (
  id         uuid        primary key default gen_random_uuid(),
  group_id   uuid        not null references public.groups (id) on delete cascade,
  name       text        not null check (char_length(btrim(name)) between 1 and 40),
  color      smallint    check (color is null or color >= 0),
  position   integer     not null default 0,
  created_at timestamptz not null default now()
);

create index if not exists group_teams_group on public.group_teams (group_id);

create table if not exists public.team_members (
  team_id    uuid        not null references public.group_teams (id) on delete cascade,
  user_id    uuid        not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),

  primary key (team_id, user_id)
);

create index if not exists team_members_user on public.team_members (user_id);

alter table public.group_teams  enable row level security;
alter table public.team_members enable row level security;


-- -----------------------------------------------------------------------------
-- 2. Okuma: grubun üyeleri ekipleri ve kimin hangi ekipte olduğunu görür
-- -----------------------------------------------------------------------------

-- 03 §4b/§4c'nin kalıbı: sahiplik `auth.uid()` ile, üyelik `my_group_ids()`
-- ile. `group_members`'ı doğrudan sorgulamıyor (03'ün özyineleme kuralı).
drop policy if exists group_teams_read on public.group_teams;
create policy group_teams_read on public.group_teams
  for select
  using (
    exists (
      select 1 from public.groups g
       where g.id = group_id and g.owner_id = (select auth.uid())
    )
    or group_id in (select public.my_group_ids())
  );

drop policy if exists team_members_read on public.team_members;
create policy team_members_read on public.team_members
  for select
  using (
    user_id = (select auth.uid())
    or team_id in (
      select t.id from public.group_teams t
       where t.group_id in (select public.my_group_ids())
    )
  );


-- -----------------------------------------------------------------------------
-- 3. Ekibe bağlı işin görünürlüğü
--
-- `teamId` metin olarak karşılaştırılıyor: payload istemciden geliyor ve bozuk
-- bir değer `::uuid` dönüşümünde bütün sorguyu düşürürdü.
--
-- Silinmiş ekibin işi herkese açılır: ekip yoksa işi kimsenin görememesi,
-- ekibi silen sahibin bilmeden işleri kaybettirmesi olurdu.
-- -----------------------------------------------------------------------------

create or replace function public.can_see_team(gid uuid, tid text)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select
    tid is null
    or public.is_group_owner(gid)
    or not exists (
      select 1 from public.group_teams t
       where t.id::text = tid and t.group_id = gid
    )
    or exists (
      select 1
        from public.team_members tm
        join public.group_teams t on t.id = tm.team_id
       where t.id::text = tid
         and t.group_id = gid
         and tm.user_id = (select auth.uid())
    );
$$;

-- 03 §4a'nın aynısı; yalnız okuma şartında grup satırına ekip denetimi eklendi.
-- Yazma şartı değişmedi: grubun üyesi grup satırına yazabilir. Ekibinde
-- olmadığı bir satırı güncelleyemez, çünkü `for all` politikasında güncelleme
-- önce `using`'den geçmek zorunda.
drop policy if exists nodes_access on public.nodes;
create policy nodes_access on public.nodes
  for all
  using (
    owner_id = (select auth.uid())
    or (
      group_id in (select public.my_group_ids())
      and public.can_see_team(group_id, payload ->> 'teamId')
    )
  )
  with check (
    (group_id is null and owner_id = (select auth.uid()))
    or (group_id is not null and public.is_group_member(group_id))
  );


-- -----------------------------------------------------------------------------
-- 4. Fonksiyonlar
-- -----------------------------------------------------------------------------

-- Grubun ekipleri ve üyeleri tek çağrıda: [{id, name, color, position,
-- members: [uuid]}]. İstemci iki tabloyu ayrı ayrı çekip birleştirmesin.
create or replace function public.group_teams_of(gid uuid)
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(jsonb_agg(row_to_json(x) order by x.position, x.name), '[]'::jsonb)
    from (
      select t.id, t.name, t.color, t.position,
             coalesce(
               (select jsonb_agg(tm.user_id order by tm.created_at)
                  from public.team_members tm where tm.team_id = t.id),
               '[]'::jsonb
             ) as members
        from public.group_teams t
       where t.group_id = gid
         and public.is_group_member(gid)
    ) x;
$$;

create or replace function public.create_team(
  gid uuid,
  team_name text,
  team_color smallint default null
)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  tid uuid;
begin
  if not public.is_group_owner(gid) then
    raise exception 'ekip yalnız grubun sahibince kurulur' using errcode = '42501';
  end if;

  insert into public.group_teams (group_id, name, color, position)
  values (
    gid,
    btrim(team_name),
    team_color,
    coalesce((select max(position) + 1 from public.group_teams where group_id = gid), 0)
  )
  returning id into tid;

  return tid;
end;
$$;

create or replace function public.update_team(
  tid uuid,
  team_name text,
  team_color smallint default null
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  gid uuid := (select group_id from public.group_teams where id = tid);
begin
  if gid is null or not public.is_group_owner(gid) then
    raise exception 'ekibi yalnız grubun sahibi düzenler' using errcode = '42501';
  end if;

  update public.group_teams
     set name = btrim(team_name), color = team_color
   where id = tid;
end;
$$;

create or replace function public.delete_team(tid uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  gid uuid := (select group_id from public.group_teams where id = tid);
begin
  if gid is null or not public.is_group_owner(gid) then
    raise exception 'ekibi yalnız grubun sahibi siler' using errcode = '42501';
  end if;

  delete from public.group_teams where id = tid;
end;
$$;

-- Ekibe koymak ya da çıkarmak. Sahip herkesi; üye yalnız kendini.
-- Konulan kişi grubun üyesi olmalı: grup dışından birini ekibe koymak, ona
-- grubun işlerini açmanın arka kapısı olurdu.
create or replace function public.set_team_member(
  tid uuid,
  member uuid,
  joined boolean
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  uid uuid := (select auth.uid());
  gid uuid := (select group_id from public.group_teams where id = tid);
begin
  if uid is null or gid is null then
    raise exception 'ekip bulunamadı' using errcode = '42501';
  end if;

  if not (public.is_group_owner(gid) or (member = uid and public.is_group_member(gid))) then
    raise exception 'başkasını ekibe yalnız grubun sahibi koyar' using errcode = '42501';
  end if;

  if joined then
    if not exists (
      select 1 from public.group_members where group_id = gid and user_id = member
    ) then
      raise exception 'kişi bu grubun üyesi değil' using errcode = '42501';
    end if;

    insert into public.team_members (team_id, user_id)
    values (tid, member)
    on conflict do nothing;
  else
    delete from public.team_members where team_id = tid and user_id = member;
  end if;
end;
$$;

-- Gruptan çıkan kişi ekiplerinden de düşer: üyeliği bitmiş birinin ekip satırı
-- kalırsa, yeniden davet edildiğinde eski ekiplerinin işlerini kendiliğinden
-- görürdü.
create or replace function public.drop_team_memberships()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  delete from public.team_members tm
   using public.group_teams t
   where t.id = tm.team_id
     and t.group_id = old.group_id
     and tm.user_id = old.user_id;
  return old;
end;
$$;

drop trigger if exists group_members_drop_teams on public.group_members;
create trigger group_members_drop_teams
  after delete on public.group_members
  for each row execute function public.drop_team_memberships();
