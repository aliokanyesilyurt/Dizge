-- =============================================================================
-- 10 — Ayarlar: kullanıcının cihazlar arası taşınan tercihleri
--
-- Plan: docs/ilk-giris-plani.md (Ö1 — 18 Ekim 2026).
-- Durum: yazıldı, panoda **henüz çalıştırılmadı**.
--
-- İlk taşınan tercih: hangi bölümlerin kapalı olduğu (Özellikler) ve
-- Başlangıç akışının görülüp görülmediği. Yeni telefonda aynı şeyler tekrar
-- sorulmasın diye.
--
-- Neden `profiles`'a bir sütun değil: profil satırı ortak grubu olanlara
-- görünüyor (04 §3a). Kimin hangi bölümü kapattığı grup arkadaşını
-- ilgilendirmez; bu tablo yalnız sahibine açık.
--
-- Neden tek `jsonb`: tercihler zamanla çoğalacak, her biri için göç yazmak
-- gereksiz. İstemci tanımadığı anahtara dokunmaz.
--
-- Yazma yolu yalnız fonksiyon: `updated_at` sunucu saatiyle damgalanıyor,
-- cihaz saatine bırakılmıyor (04 §5b ile aynı gerekçe).
--
-- Göç çalıştırılmadan yeni istemci çalışırsa: fonksiyon yok (42883), istemci
-- sessizce yerel tercihle devam eder. Hiçbir şey kırılmaz.
--
-- Çalıştırma sırası: 09'dan sonra. İki kez yapıştırmak zararsız.
-- =============================================================================


-- -----------------------------------------------------------------------------
-- 1. Tablo
-- -----------------------------------------------------------------------------

create table if not exists public.user_settings (
  user_id     uuid        primary key references auth.users (id) on delete cascade,
  payload     jsonb       not null default '{}'::jsonb,
  updated_at  timestamptz not null default now()
);

alter table public.user_settings enable row level security;


-- -----------------------------------------------------------------------------
-- 2. Politika: yalnız sahibi okur. Yazma politikası yok — fonksiyondan geçer.
-- -----------------------------------------------------------------------------

drop policy if exists user_settings_read on public.user_settings;
create policy user_settings_read on public.user_settings
  for select
  using (user_id = (select auth.uid()));


-- -----------------------------------------------------------------------------
-- 3. Fonksiyonlar
--
-- `my_settings`: satır yoksa boş nesne. İstemci "hiç kaydedilmemiş" ile
-- "boş kaydedilmiş" arasında ayrım yapmıyor; ikisi de varsayılan demek.
--
-- `save_my_settings`: gelen nesne var olanın **üstüne birleştirilir** (`||`).
-- Yeni sürüm bir anahtar eklediğinde eski sürümün kaydı onu silmesin.
-- -----------------------------------------------------------------------------

create or replace function public.my_settings()
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(
    (select payload from public.user_settings
      where user_id = (select auth.uid())),
    '{}'::jsonb
  );
$$;

create or replace function public.save_my_settings(p jsonb)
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
  if jsonb_typeof(p) <> 'object' then
    raise exception 'Ayarlar nesne olmalı' using errcode = '22P02';
  end if;

  insert into public.user_settings (user_id, payload, updated_at)
  values (uid, p, now())
  on conflict (user_id) do update
    set payload    = public.user_settings.payload || excluded.payload,
        updated_at = now();
end;
$$;

revoke all on function public.my_settings() from public, anon;
revoke all on function public.save_my_settings(jsonb) from public, anon;
grant execute on function public.my_settings() to authenticated;
grant execute on function public.save_my_settings(jsonb) to authenticated;
