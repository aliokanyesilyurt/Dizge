-- =============================================================================
-- 12 — Cihazlar: telefonun hatırlatmalarını uygulama kapalıyken tazelemesi
--
-- Plan: docs/gun-adi-ve-bildirim-senkronu-plani.md (B1 — 13 Aralık 2026).
-- Durum: yazıldı, panoda **henüz çalıştırılmadı**.
--
-- Sorun: hatırlatmalar telefonun kendi alarmına kuruluyor ve yalnız uygulama
-- açıkken yeniden hesaplanıyor. Bilgisayarda yapılan değişiklik, telefonda
-- uygulama açılana dek telefona ulaşmıyor; eski saat çalıyor.
--
-- Çözüm: telefon arka planda (Android WorkManager, ~30 dk) sunucudan işleri
-- alıp planı yeniden kuruyor. O arka plan işi **kullanıcının oturum jetonunu
-- kullanmıyor**: jetonu orada yenilemek, uygulamanın elindeki eski jetonu
-- "zaten kullanıldı" yapar ve Supabase oturumu düşürür. Onun yerine cihaz,
-- giriş yapılınca kendine uzun bir sır üretip burada kaydediyor; arka plan
-- işi `hatirlatma_verisi`ni bu sırla, anon anahtarıyla çağırıyor.
--
-- Sırrın kendisi saklanmıyor, yalnız SHA-256'sı. 32 baytlık rastgele bir sır
-- için tuz gereksiz: tahmin edilecek bir parola değil.
--
-- Göç çalıştırılmadan yeni istemci çalışırsa: `cihaz_kaydet` yok (42883),
-- istemci sessizce eski davranışla (yalnız uygulama açıkken) devam eder.
--
-- Çalıştırma sırası: 11'den sonra. İki kez yapıştırmak zararsız.
-- =============================================================================


-- -----------------------------------------------------------------------------
-- 1. Tablo
-- -----------------------------------------------------------------------------

create table if not exists public.devices (
  id            uuid        primary key,     -- cihazın ürettiği
  user_id       uuid        not null references auth.users (id) on delete cascade,
  platform      text        not null default 'android',
  secret_hash   text        not null,        -- sha256(sır), onaltılık
  created_at    timestamptz not null default now(),
  last_seen_at  timestamptz
);

create index if not exists devices_user_idx on public.devices (user_id);

alter table public.devices enable row level security;


-- -----------------------------------------------------------------------------
-- 2. Politika: yalnız sahibi kendi cihazlarını görür. Yazma politikası yok —
--    kayıt ve silme fonksiyondan geçer, sır özeti hiçbir istemciye dönmez.
-- -----------------------------------------------------------------------------

drop policy if exists devices_read on public.devices;
create policy devices_read on public.devices
  for select
  using (user_id = (select auth.uid()));


-- -----------------------------------------------------------------------------
-- 3. Fonksiyonlar
--
-- `cihaz_kaydet`: oturumlu istemci çağırır. Aynı kimlik başka bir hesaba
-- aitse dokunmaz (kimliği bilen biri cihazı kendi hesabına çekemesin).
--
-- `cihaz_sil`: çıkışta, oturum kapanmadan önce.
--
-- `hatirlatma_verisi`: arka plan işi çağırır, oturum **yok**. Kullanıcının
-- silinmemiş işleri (grup ve sahip sütunları payload'a katılarak, istemcinin
-- çekimindeki gibi) ve hesaptaki ayarlar. Başkasının grup işleri hiç
-- dönmüyor: hatırlatma planı onları zaten eliyor.
-- -----------------------------------------------------------------------------

create or replace function public.cihaz_kaydet(
  p_id uuid,
  p_secret text,
  p_platform text default 'android'
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  uid uuid := (select auth.uid());
begin
  if uid is null then
    raise exception 'Oturum yok' using errcode = '42501';
  end if;
  if p_secret is null or length(p_secret) < 32 then
    raise exception 'Sır çok kısa' using errcode = '22023';
  end if;

  -- Her girişte yeni bir kimlik geliyor; çıkışta silinemeyen (oturum çoktan
  -- kapanmış) eski kayıtlar 30 gün sessiz kalınca burada temizlenir.
  delete from public.devices
   where user_id = uid
     and coalesce(last_seen_at, created_at) < now() - interval '30 days';

  insert into public.devices (id, user_id, platform, secret_hash)
  values (
    p_id,
    uid,
    coalesce(p_platform, 'android'),
    encode(sha256(convert_to(p_secret, 'UTF8')), 'hex')
  )
  on conflict (id) do update
    set platform    = excluded.platform,
        secret_hash = excluded.secret_hash,
        created_at  = now()
    where public.devices.user_id = uid;
end;
$$;

create or replace function public.cihaz_sil(p_id uuid)
returns void
language sql
security definer
set search_path = public, pg_temp
as $$
  delete from public.devices
   where id = p_id and user_id = (select auth.uid());
$$;

create or replace function public.hatirlatma_verisi(p_id uuid, p_secret text)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_user uuid;
begin
  update public.devices
     set last_seen_at = now()
   where id = p_id
     and secret_hash = encode(sha256(convert_to(coalesce(p_secret, ''), 'UTF8')), 'hex')
  returning user_id into v_user;

  if v_user is null then
    raise exception 'Cihaz tanınmadı' using errcode = '28000';
  end if;

  return jsonb_build_object(
    'user_id', v_user,
    'tasks', coalesce(
      (select jsonb_agg(
                n.payload
                || jsonb_build_object('groupId', n.group_id, 'ownerId', n.owner_id))
         from public.nodes n
        where n.owner_id = v_user
          and n.kind = 'task'
          and n.deleted_at is null),
      '[]'::jsonb
    ),
    'settings', coalesce(
      (select s.payload from public.user_settings s where s.user_id = v_user),
      '{}'::jsonb
    )
  );
end;
$$;

revoke all on function public.cihaz_kaydet(uuid, text, text) from public, anon;
revoke all on function public.cihaz_sil(uuid) from public, anon;
revoke all on function public.hatirlatma_verisi(uuid, text) from public;
grant execute on function public.cihaz_kaydet(uuid, text, text) to authenticated;
grant execute on function public.cihaz_sil(uuid) to authenticated;
-- Oturumsuz çağrılır: kimlik doğrulaması sırrın kendisi.
grant execute on function public.hatirlatma_verisi(uuid, text) to anon, authenticated;
