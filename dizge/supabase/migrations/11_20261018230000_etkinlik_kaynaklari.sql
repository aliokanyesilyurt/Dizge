-- =============================================================================
-- 11 — Etkinlik kaynakları: mail davetleri takvime düşsün
--
-- Plan: docs/etkinlik-baglantisi-plani.md (B1 — 18 Ekim 2026).
-- Durum: yazıldı, panoda **henüz çalıştırılmadı**.
--
-- Kullanıcı bir takvim linki (Google Takvim'in "iCal biçiminde gizli adres"i,
-- Luma aboneliği…) ekler. `etkinlik-cek` Edge Function'ı linki 15 dakikada
-- bir çeker, etkinlikleri `nodes`'a iş olarak yazar. Uygulama realtime ile
-- görür; uygulama kapalıyken de çalışır.
--
-- Özellik **isteğe bağlı** ve varsayılan kapalı: sunucu yalnız
-- `user_settings.payload.invitesOn = true` olan kullanıcının kaynaklarını
-- çeker. Karar satırda, istemcinin anahtarı tek başına yetmez.
--
-- Link bir **sır**: bilen herkes takvimi okur. Bu yüzden:
--   * satırı yalnız sahibi okuyabilir; uygulama `my_event_sources()` ile
--     maskeli hâlini gösterir,
--   * yazma yalnız fonksiyonlardan; tam linki işleyen Edge Function servis
--     rolüyle okur.
--
-- İçe alınan işin kuralları `import_events`'te (§4):
--   * aynı etkinlik iki kez gelirse aynı satıra yazılır (istemcinin ürettiği
--     kararlı kimlik),
--   * kullanıcı işi düzenlediyse ya da sildiyse sunucu bir daha dokunmaz,
--   * iptal edilen ya da beslemeden düşen gelecek etkinlik **silinmez**:
--     havuza alınır, `iptal` etiketi alır (gizle, silme).
--
-- Çalıştırma sırası: 10'dan sonra. İki kez yapıştırmak zararsız.
-- Zamanlayıcı (§5) ayrıca Vault'ta iki sır ister; adımlar dosyanın sonunda.
-- =============================================================================


-- -----------------------------------------------------------------------------
-- 1. Tablolar
-- -----------------------------------------------------------------------------

create table if not exists public.event_sources (
  id           uuid        primary key default gen_random_uuid(),
  owner_id     uuid        not null references auth.users (id) on delete cascade,
  label        text        not null default '',
  url          text        not null check (url ~* '^https://'),
  color_hex    text        not null default 'FF38BDF8',
  -- Eklendiği cihazın saat dilimi: `startHour` yerel saat, UTC değil.
  tz           text        not null default 'Europe/Istanbul',
  created_at   timestamptz not null default now(),
  last_sync_at timestamptz,
  last_error   text,
  last_count   integer,
  hidden_at    timestamptz
);

create index if not exists event_sources_owner_idx
  on public.event_sources (owner_id);

-- Hangi işin hangi etkinlikten geldiği ve sunucunun onu en son ne zaman
-- yazdığı. `written_at` satırın `updated_at`'ine eşit değilse kullanıcı
-- dokunmuştur.
create table if not exists public.event_imports (
  node_id     text        primary key,
  owner_id    uuid        not null references auth.users (id) on delete cascade,
  source_id   uuid        not null references public.event_sources (id) on delete cascade,
  rev         text        not null default '',
  start_at    timestamptz,
  written_at  timestamptz not null,
  cancelled   boolean     not null default false
);

create index if not exists event_imports_source_idx
  on public.event_imports (source_id, start_at);

-- Yalnız sahibi okur; yazma politikası yok, yazma aşağıdaki fonksiyonlardan
-- geçer. Sahibin kendi linkini okuyabilmesi sır sızdırmak değil (onu kendisi
-- yapıştırdı); uygulama yine de maskeli `my_event_sources()`'ı kullanır ki
-- link ekranda görünmesin.
alter table public.event_sources enable row level security;
alter table public.event_imports enable row level security;

drop policy if exists event_sources_read on public.event_sources;
create policy event_sources_read on public.event_sources
  for select
  using (owner_id = (select auth.uid()));

drop policy if exists event_imports_read on public.event_imports;
create policy event_imports_read on public.event_imports
  for select
  using (owner_id = (select auth.uid()));


-- -----------------------------------------------------------------------------
-- 2. İstemcinin fonksiyonları (oturum açmış kullanıcı, yalnız kendi satırı)
-- -----------------------------------------------------------------------------

-- Linkin maskeli hâli: alan adı + son dört karakter. Kullanıcı hangi linki
-- eklediğini tanır, ekran görüntüsünden sır sızmaz.
create or replace function public.mask_event_url(u text)
returns text
language sql
immutable
set search_path = public, pg_temp
as $$
  select substring(u from '^https://([^/?#]+)') || '/…' || right(u, 4);
$$;

create or replace function public.my_event_sources()
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', s.id,
           'label', s.label,
           'url', public.mask_event_url(s.url),
           'colorHex', s.color_hex,
           'lastSyncAt', s.last_sync_at,
           'lastError', s.last_error,
           'lastCount', s.last_count
         ) order by s.created_at), '[]'::jsonb)
    from public.event_sources s
   where s.owner_id = (select auth.uid())
     and s.hidden_at is null;
$$;

create or replace function public.add_event_source(
  p_label text, p_url text, p_color text, p_tz text
)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  uid uuid := (select auth.uid());
  sid uuid;
begin
  if uid is null then
    raise exception 'Oturum yok' using errcode = '42501';
  end if;
  if p_url is null or p_url !~* '^https://[^/?#]+' or length(p_url) > 2000 then
    raise exception 'Link https:// ile başlamalı' using errcode = '22P02';
  end if;
  if (select count(*) from public.event_sources
       where owner_id = uid and hidden_at is null) >= 10 then
    raise exception 'En çok 10 link eklenebilir' using errcode = '22P02';
  end if;

  -- Aynı link gizlenmişse yeniden açılır: geçmişi (event_imports) korunur,
  -- etkinlikler ikinci kez yazılmaz.
  update public.event_sources
     set hidden_at = null,
         label = coalesce(nullif(trim(p_label), ''), label),
         color_hex = coalesce(p_color, color_hex)
   where owner_id = uid and url = trim(p_url)
  returning id into sid;
  if sid is not null then
    return sid;
  end if;

  insert into public.event_sources (owner_id, label, url, color_hex, tz)
  values (
    uid,
    coalesce(nullif(trim(p_label), ''), 'Takvim'),
    trim(p_url),
    coalesce(p_color, 'FF38BDF8'),
    coalesce(nullif(p_tz, ''), 'Europe/Istanbul')
  )
  returning id into sid;
  return sid;
end;
$$;

create or replace function public.update_event_source(
  sid uuid, p_label text, p_color text
)
returns void
language sql
security definer
set search_path = public, pg_temp
as $$
  update public.event_sources
     set label = coalesce(nullif(trim(p_label), ''), label),
         color_hex = coalesce(p_color, color_hex)
   where id = sid and owner_id = (select auth.uid());
$$;

-- Gizle, silme: içe alınmış işler takvimde kalır; aynı link tekrar eklenirse
-- kaldığı yerden devam eder.
create or replace function public.hide_event_source(sid uuid)
returns void
language sql
security definer
set search_path = public, pg_temp
as $$
  update public.event_sources
     set hidden_at = now()
   where id = sid and owner_id = (select auth.uid());
$$;

revoke all on function public.my_event_sources() from public, anon;
revoke all on function public.add_event_source(text, text, text, text) from public, anon;
revoke all on function public.update_event_source(uuid, text, text) from public, anon;
revoke all on function public.hide_event_source(uuid) from public, anon;
grant execute on function public.my_event_sources() to authenticated;
grant execute on function public.add_event_source(text, text, text, text) to authenticated;
grant execute on function public.update_event_source(uuid, text, text) to authenticated;
grant execute on function public.hide_event_source(uuid) to authenticated;


-- -----------------------------------------------------------------------------
-- 3. Edge Function'ın fonksiyonları (yalnız servis rolü)
-- -----------------------------------------------------------------------------

-- Çekilecek kaynaklar: görünür ve sahibi özelliği açmış. [only_owner] verilirse
-- yalnız onun ("Şimdi çek").
create or replace function public.event_sources_due(only_owner uuid default null)
returns table (
  id uuid, owner_id uuid, url text, color_hex text, tz text, label text, email text
)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select s.id, s.owner_id, s.url, s.color_hex, s.tz, s.label, u.email::text
    from public.event_sources s
    join auth.users u on u.id = s.owner_id
    join public.user_settings st on st.user_id = s.owner_id
   where s.hidden_at is null
     and coalesce((st.payload ->> 'invitesOn')::boolean, false)
     and (only_owner is null or s.owner_id = only_owner);
$$;

create or replace function public.mark_event_source(
  sid uuid, p_error text, p_count integer
)
returns void
language sql
security definer
set search_path = public, pg_temp
as $$
  update public.event_sources
     set last_sync_at = now(),
         last_error = p_error,
         last_count = coalesce(p_count, last_count)
   where id = sid;
$$;


-- -----------------------------------------------------------------------------
-- 4. İçe alma
--
-- `events`: [{ id, rev, start, payload, cancelled? }] — `payload` istemcinin
-- `Task.toJson` şekli; Edge Function kurar. [win_from, win_to] çekilen
-- pencere: içinde olup bu turda gelmeyen **gelecek** etkinlik iptal sayılır.
--
-- Dönüş: yazılan satır sayısı.
-- -----------------------------------------------------------------------------

create or replace function public.import_events(
  sid uuid, events jsonb, win_from timestamptz, win_to timestamptz
)
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  src      public.event_sources%rowtype;
  e        jsonb;
  e_id     text;
  e_rev    text;
  e_start  timestamptz;
  cur      public.nodes%rowtype;
  imp      public.event_imports%rowtype;
  stamp    timestamptz;
  written  integer := 0;
  seen     text[] := '{}';
  pay      jsonb;
begin
  select * into src from public.event_sources where id = sid;
  if not found then
    return 0;
  end if;

  for e in select value from jsonb_array_elements(coalesce(events, '[]'::jsonb))
  loop
    e_id    := e ->> 'id';
    e_rev   := coalesce(e ->> 'rev', '');
    e_start := (e ->> 'start')::timestamptz;
    if e_id is null then
      continue;
    end if;
    seen := seen || e_id;

    select * into cur from public.nodes where id = e_id;
    select * into imp from public.event_imports where node_id = e_id;

    -- Başka birinin satırı (olmamalı; kimlik sahibin kimliğinden türüyor).
    if cur.id is not null and cur.owner_id <> src.owner_id then
      continue;
    end if;
    -- Kullanıcı sildi ya da düzenledi: dokunma.
    if cur.id is not null and (
         cur.deleted_at is not null
         or imp.node_id is null
         or cur.updated_at is distinct from imp.written_at
       ) then
      continue;
    end if;
    -- Hiç yazılmamış bir iptal ya da ret: havuza boş yere iş düşmesin.
    if imp.node_id is null and coalesce((e ->> 'cancelled')::boolean, false) then
      continue;
    end if;
    -- Değişmemiş.
    if imp.node_id is not null and imp.rev = e_rev
       and imp.cancelled = coalesce((e ->> 'cancelled')::boolean, false) then
      continue;
    end if;

    stamp := clock_timestamp();
    pay := (e -> 'payload') || jsonb_build_object('updatedAt', stamp);
    if cur.id is not null then
      -- İlk yazımın `createdAt`'i korunur.
      pay := pay || jsonb_build_object('createdAt', cur.payload -> 'createdAt');
    end if;

    insert into public.nodes (owner_id, id, kind, payload, updated_at, deleted_at, group_id)
    values (src.owner_id, e_id, 'task', pay, stamp, null, null)
    on conflict (id) do update
      set payload = excluded.payload,
          updated_at = excluded.updated_at,
          server_at = now();

    insert into public.event_imports
      (node_id, owner_id, source_id, rev, start_at, written_at, cancelled)
    values (e_id, src.owner_id, sid, e_rev, e_start, stamp,
            coalesce((e ->> 'cancelled')::boolean, false))
    on conflict (node_id) do update
      set rev = excluded.rev,
          start_at = excluded.start_at,
          written_at = excluded.written_at,
          cancelled = excluded.cancelled;

    written := written + 1;
  end loop;

  -- Beslemeden düşen gelecek etkinlikler: havuza, `iptal` etiketiyle.
  for imp in
    select * from public.event_imports i
     where i.source_id = sid
       and not i.cancelled
       and i.start_at >= greatest(win_from, now())
       and i.start_at < win_to
       and not (i.node_id = any (seen))
  loop
    select * into cur from public.nodes where id = imp.node_id;
    if cur.id is null or cur.deleted_at is not null
       or cur.updated_at is distinct from imp.written_at then
      continue;
    end if;

    stamp := clock_timestamp();
    pay := cur.payload || jsonb_build_object(
      'inPool', true,
      'tags', (
        select coalesce(jsonb_agg(distinct t), '[]'::jsonb)
          from jsonb_array_elements_text(
                 coalesce(cur.payload -> 'tags', '[]'::jsonb) || '["iptal"]'::jsonb
               ) t
      ),
      'updatedAt', stamp
    );
    update public.nodes
       set payload = pay, updated_at = stamp, server_at = now()
     where id = imp.node_id;
    update public.event_imports
       set cancelled = true, written_at = stamp
     where node_id = imp.node_id;
    written := written + 1;
  end loop;

  return written;
end;
$$;

revoke all on function public.event_sources_due(uuid) from public, anon, authenticated;
revoke all on function public.mark_event_source(uuid, text, integer) from public, anon, authenticated;
revoke all on function public.import_events(uuid, jsonb, timestamptz, timestamptz) from public, anon, authenticated;
grant execute on function public.event_sources_due(uuid) to service_role;
grant execute on function public.mark_event_source(uuid, text, integer) to service_role;
grant execute on function public.import_events(uuid, jsonb, timestamptz, timestamptz) to service_role;


-- -----------------------------------------------------------------------------
-- 5. Zamanlayıcı: her 15 dakikada bir `etkinlik-cek`.
--
-- Sırlar Vault'ta; bu dosyada değil. Bir kez, panodan:
--
--   select vault.create_secret('https://<proje-ref>.supabase.co', 'project_url');
--   select vault.create_secret('<uzun rastgele dize>', 'etkinlik_cron_secret');
--
-- Aynı dize Edge Function'a da verilir:
--   supabase secrets set ETKINLIK_CRON_SECRET=<aynı dize>
--
-- Sırlar yoksa zamanlayıcı çalışır ama istek gitmez (url null); hata vermez.
-- -----------------------------------------------------------------------------

create extension if not exists pg_cron with schema pg_catalog;
create extension if not exists pg_net with schema extensions;

select cron.unschedule(jobid)
  from cron.job
 where jobname = 'etkinlik-cek';

select cron.schedule(
  'etkinlik-cek',
  '*/15 * * * *',
  $cron$
    select net.http_post(
      url := (select decrypted_secret from vault.decrypted_secrets
               where name = 'project_url') || '/functions/v1/etkinlik-cek',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'x-cron-secret', (select decrypted_secret from vault.decrypted_secrets
                           where name = 'etkinlik_cron_secret')
      ),
      body := '{}'::jsonb,
      timeout_milliseconds := 55000
    )
    where exists (select 1 from vault.decrypted_secrets where name = 'project_url');
  $cron$
);
