-- =============================================================================
-- 08 — Görev önerileri: başkasının takvimine iş önermek, sahibin onayıyla
--
-- Plan: docs/ekip-ozellikleri-plani.md §6 (E3).
--
-- Öneri ayrı bir tabloda yaşar ve takvime ancak **kabul edilince** girer
-- (Karar E3a, plan §3 D2). `TaskStatus` "yapıldı mı" sorusunu yanıtlıyor;
-- "kabul edildi mi" ayrı bir eksen, aynı enum'a girseydi "bekleyen ama yarısı
-- yapılmış iş" gibi anlamsız durumlar doğardı.
--
-- Yazma yolu yalnız fonksiyonlar. Tabloya doğrudan yazan politika yok:
-- `group_members`'taki kuralın aynısı (03 §4c). Öneri açmak üyelik denetimi,
-- payload budaması ve sınırlar istiyor; bunları bir `with check`e sığdırmak
-- hem okunmaz hem de bir alanı unutmaya açık olurdu.
--
-- Eklemeli: yeni tablo, yeni fonksiyonlar. Göç çalıştırılmadan yeni istemci
-- çalışırsa öneri listesi boş gelir, "Öner" düğmesi hata söyler; gerisi
-- bugünkü gibi.
--
-- Çalıştırma sırası: 07'den sonra. İki kez yapıştırmak zararsız.
-- =============================================================================


-- -----------------------------------------------------------------------------
-- 1. Tablo
--
-- `payload` önerilen işin kendisi, saat dahil. Öneren ne yazarsa değil,
-- `propose_task`'ın **beyaz listeden** geçirdiği alanlar durur: kabul edilince
-- bu JSON alıcının takvimine satır olarak giriyor ve orada alıcının kendi
-- işi gibi yaşayacak. Grup, sahip, tamamlanma gibi alanların öneriden
-- gelmesi, başkasının adına iş tamamlamak ya da onu bir gruba sokmak olurdu.
--
-- `node_id`: kabulde açılan takvim satırı. Öneren "hangi işe dönüştü" diye
-- sormaz ama elle doğrulamada (§Elle tur) iz sürmeyi kolaylaştırıyor.
-- -----------------------------------------------------------------------------

create table if not exists public.task_proposals (
  id         uuid        primary key default gen_random_uuid(),
  group_id   uuid        not null references public.groups (id) on delete cascade,
  from_user  uuid        not null references auth.users (id) on delete cascade,
  to_user    uuid        not null references auth.users (id) on delete cascade,
  payload    jsonb       not null,
  state      text        not null default 'pending'
             check (state in ('pending', 'accepted', 'declined', 'moved')),
  node_id    text,
  decided_at timestamptz,
  created_at timestamptz not null default now(),

  check (from_user <> to_user)
);

-- Alıcının bekleyenleri ve önerenin kararları: ikisi de kişiye göre okunuyor.
create index if not exists task_proposals_to_user
  on public.task_proposals (to_user, state);
create index if not exists task_proposals_from_user
  on public.task_proposals (from_user, state);

alter table public.task_proposals enable row level security;


-- -----------------------------------------------------------------------------
-- 2. Okuma: yalnız iki taraf
--
-- Grubun öteki üyeleri birbirlerine ne önerildiğini görmez: öneri iki kişi
-- arasındaki bir soru. Yazma politikası **yok** (bkz. dosya başı).
-- -----------------------------------------------------------------------------

drop policy if exists task_proposals_read on public.task_proposals;
create policy task_proposals_read on public.task_proposals
  for select
  using (
    from_user = (select auth.uid())
    or to_user = (select auth.uid())
  );


-- -----------------------------------------------------------------------------
-- 3. Öneri açmak
--
-- Öneren de alıcı da **aynı grubun üyesi** olmalı: grup, iki kişinin
-- birbirine iş önerebilmesinin tek gerekçesi. Kendine öneri anlamsız
-- (takvimine kendisi yazar), tablonun `check`'i de bunu söylüyor.
--
-- Beyaz liste: yalnız başlık, not, yer, renk, gün, başlangıç ve süre.
-- Tekrar yok — haftalık bir işi birinin takvimine sonsuza dek koymak bir
-- öneri değil, bir yük; gerekirse alıcı kabulden sonra kendisi tekrarlatır.
--
-- Sınırlar: bekleyen öneri sayısı kişi çifti başına 50. Kötü niyetli olmasa
-- bile döngüye girmiş bir istemcinin birinin kutusunu doldurmasın diye.
-- -----------------------------------------------------------------------------

create or replace function public.propose_task(
  gid uuid,
  target uuid,
  proposal jsonb
)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  uid   uuid := (select auth.uid());
  title text := btrim(coalesce(proposal ->> 'title', ''));
  d     date;
  st    double precision;
  dur   double precision;
  clean jsonb;
  pid   uuid;
begin
  if uid is null then
    raise exception 'oturum yok' using errcode = '42501';
  end if;

  if target is null or target = uid then
    raise exception 'öneri başka bir üyeye yapılır' using errcode = '22023';
  end if;

  if not public.is_group_member(gid) or not exists (
    select 1 from public.group_members where group_id = gid and user_id = target
  ) then
    raise exception 'ikiniz de bu grubun üyesi olmalısınız' using errcode = '42501';
  end if;

  if title = '' or char_length(title) > 200 then
    raise exception 'başlık 1–200 karakter olmalı' using errcode = '22023';
  end if;

  begin
    d   := (proposal ->> 'date')::date;
    st  := (proposal ->> 'startHour')::double precision;
    dur := coalesce((proposal ->> 'durationHours')::double precision, 1);
  exception when others then
    raise exception 'gün ya da saat okunamadı' using errcode = '22023';
  end;

  if d is null or st is null or st < 0 or st >= 24
     or dur < 0 or st + dur > 24 then
    raise exception 'saat gün içinde olmalı' using errcode = '22023';
  end if;

  if (
    select count(*) from public.task_proposals
     where from_user = uid and to_user = target and state = 'pending'
  ) >= 50 then
    raise exception 'bekleyen öneri sınırı doldu' using errcode = '54000';
  end if;

  clean := jsonb_strip_nulls(jsonb_build_object(
    'kind',          'task',
    'title',         title,
    'body',          left(coalesce(proposal ->> 'body', ''), 4000),
    'place',         left(coalesce(proposal ->> 'place', ''), 200),
    'colorHex',      proposal ->> 'colorHex',
    'date',          to_char(d, 'YYYY-MM-DD'),
    'startHour',     st,
    'durationHours', dur
  ));

  insert into public.task_proposals (group_id, from_user, to_user, payload)
  values (gid, uid, target, clean)
  returning id into pid;

  return pid;
end;
$$;


-- -----------------------------------------------------------------------------
-- 4. Kabul
--
-- Tek işlemde iki şey: alıcının takvimine satır yazmak ve öneriyi kapatmak.
-- Arada kalırsa ya takvimde olup "bekliyor" görünen ya da kabul edilmiş ama
-- takvimde olmayan bir iş kalırdı.
--
-- Satır **alıcının adına** yazılır (`owner_id = uid`), kişisel (`group_id`
-- null). Kimliği sunucu üretir: öneren bir kimlik seçebilseydi alıcının
-- mevcut bir işine çarpacak bir değer seçebilirdi.
--
-- "Başka saate" aynı kapı: yeni gün ve/veya saat verilirse durum `moved`.
--
-- `updated_at` sunucu saati. Bu satırı cihaz yazmıyor; LWW hakemi açısından
-- sorun yok, alıcının ilk düzenlemesi onu kendi cihaz saatiyle geçer.
-- -----------------------------------------------------------------------------

create or replace function public.accept_proposal(
  pid uuid,
  new_date date default null,
  new_start double precision default null
)
returns text
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  uid   uuid := (select auth.uid());
  p     public.task_proposals;
  nid   text := gen_random_uuid()::text;
  ts    timestamptz := now();
  body  jsonb;
  dur   double precision;
  moved boolean := new_date is not null or new_start is not null;
begin
  if uid is null then
    raise exception 'oturum yok' using errcode = '42501';
  end if;

  -- `for update`: iki cihazdan aynı anda "Kabul et" basılırsa takvime iki
  -- satır girmesin.
  select * into p from public.task_proposals where id = pid for update;

  if p.id is null or p.to_user <> uid then
    raise exception 'öneri bulunamadı' using errcode = '42501';
  end if;

  if p.state <> 'pending' then
    raise exception 'öneri zaten yanıtlanmış' using errcode = '42501';
  end if;

  body := p.payload || jsonb_build_object(
    'kind',      'task',
    'id',        nid,
    'inPool',    false,
    'createdAt', to_jsonb(ts),
    'updatedAt', to_jsonb(ts)
  );

  if new_date is not null then
    body := body || jsonb_build_object('date', to_char(new_date, 'YYYY-MM-DD'));
  end if;

  if new_start is not null then
    dur := coalesce((p.payload ->> 'durationHours')::double precision, 1);
    if new_start < 0 or new_start + dur > 24 then
      raise exception 'saat gün içinde olmalı' using errcode = '22023';
    end if;
    body := body || jsonb_build_object('startHour', new_start);
  end if;

  insert into public.nodes (owner_id, id, kind, payload, updated_at, deleted_at, group_id)
  values (uid, nid, 'task', body, ts, null, null);

  update public.task_proposals
     set state      = case when moved then 'moved' else 'accepted' end,
         node_id    = nid,
         decided_at = ts
   where id = pid;

  return nid;
end;
$$;


-- -----------------------------------------------------------------------------
-- 5. Ret
--
-- Satır silinmez, `declined` olur: öneren kararı görebilsin (Realtime) ve
-- listeden yalnız gizlensin — gizle, silme kuralı.
-- -----------------------------------------------------------------------------

create or replace function public.decline_proposal(pid uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  uid uuid := (select auth.uid());
begin
  if uid is null then
    raise exception 'oturum yok' using errcode = '42501';
  end if;

  update public.task_proposals
     set state = 'declined', decided_at = now()
   where id = pid and to_user = uid and state = 'pending';

  if not found then
    raise exception 'öneri bulunamadı ya da yanıtlanmış' using errcode = '42501';
  end if;
end;
$$;


-- -----------------------------------------------------------------------------
-- 6. Okuma kapısı: bekleyenler ve son bir haftanın kararları
--
-- Tablo zamanla büyüyor; istemcinin ihtiyacı yalnız açık sorular ve önerenin
-- henüz görmediği kararlar. `security invoker`: süzgeç yine RLS'te, burası
-- yalnız bir zaman penceresi.
-- -----------------------------------------------------------------------------

create or replace function public.my_proposals()
returns setof public.task_proposals
language sql
stable
security invoker
set search_path = public, pg_temp
as $$
  select *
    from public.task_proposals
   where state = 'pending'
      or decided_at > now() - interval '7 days'
   order by created_at;
$$;


-- -----------------------------------------------------------------------------
-- 7. Realtime
--
-- İki taraf da tabloyu dinliyor: alıcı yeni öneriyi, öneren kararı saniyeler
-- içinde görür. 02'deki gibi olay yalnız sinyal; istemci listeyi yeniden
-- çeker. RLS Realtime'da da geçerli — üçüncü bir üye olay almaz.
-- -----------------------------------------------------------------------------

do $$
begin
  if not exists (
    select 1
      from pg_publication_tables
     where pubname = 'supabase_realtime'
       and schemaname = 'public'
       and tablename = 'task_proposals'
  ) then
    alter publication supabase_realtime add table public.task_proposals;
  end if;
end
$$;

alter table public.task_proposals replica identity full;
