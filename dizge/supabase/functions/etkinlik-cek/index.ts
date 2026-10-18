// etkinlik-cek — takvim linklerini çekip etkinlikleri Dizge'ye iş olarak yazar.
//
// Plan: docs/etkinlik-baglantisi-plani.md (B2). Göç 11'in fonksiyonlarına
// servis rolüyle yazar.
//
// İki çağıran:
//   * zamanlayıcı (pg_cron, 15 dk): `x-cron-secret` başlığı → bütün açık
//     kaynaklar,
//   * uygulama ("Şimdi çek"): kullanıcının JWT'si → yalnız onun kaynakları;
//     gövdede `source_id` varsa yalnız o.
//
// Dağıtım: `supabase functions deploy etkinlik-cek --no-verify-jwt`
// (JWT'yi burada kendimiz doğruluyoruz; zamanlayıcının JWT'si yok.)
// Sır: `supabase secrets set ETKINLIK_CRON_SECRET=<Vault'taki ile aynı>`

import { createClient } from 'npm:@supabase/supabase-js@2.45.4';

import { buildEvents } from './events.ts';
import { parseCalendar } from './ics.ts';

const DAY = 24 * 3600_000;
const MAX_BYTES = 8 * 1024 * 1024;
const FETCH_TIMEOUT_MS = 15_000;

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, 'Content-Type': 'application/json' },
  });
}

/** Yerel ağa ve sunucunun kendisine istek atılmasın (SSRF). */
function isPublicHttps(raw: string): boolean {
  let u: URL;
  try {
    u = new URL(raw);
  } catch {
    return false;
  }
  if (u.protocol !== 'https:') return false;
  const h = u.hostname.toLowerCase().replace(/^\[|\]$/g, '');
  if (h === 'localhost' || h.endsWith('.localhost') || h.endsWith('.internal')) return false;
  if (/^\d+\.\d+\.\d+\.\d+$/.test(h)) {
    const [a, b] = h.split('.').map(Number);
    if (a === 10 || a === 127 || a === 0 || a >= 224) return false;
    if (a === 169 && b === 254) return false;
    if (a === 172 && b >= 16 && b <= 31) return false;
    if (a === 192 && b === 168) return false;
    if (a === 100 && b >= 64 && b <= 127) return false;
  }
  if (h.includes(':')) return false; // IPv6 düz adres: gerek yok, risk var.
  return true;
}

/** Yanıtı boyut sınırıyla okur. */
async function fetchCalendar(url: string): Promise<string> {
  if (!isPublicHttps(url)) throw new Error('Link https:// ile başlayan herkese açık bir adres olmalı');
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), FETCH_TIMEOUT_MS);
  try {
    const res = await fetch(url, {
      signal: ctrl.signal,
      redirect: 'follow',
      headers: { Accept: 'text/calendar, */*;q=0.5', 'User-Agent': 'Dizge/1 (+takvim aboneligi)' },
    });
    if (!isPublicHttps(res.url || url)) throw new Error('Link başka bir adrese yönlendirdi');
    if (res.status === 404 || res.status === 410) {
      throw new Error('Link bulunamadı — yenilenmiş ya da silinmiş olabilir');
    }
    if (res.status === 401 || res.status === 403) {
      throw new Error('Linke erişim yok — gizli adresi kopyaladığından emin ol');
    }
    if (!res.ok) throw new Error(`Takvim sunucusu ${res.status} döndü`);

    const reader = res.body?.getReader();
    if (!reader) return '';
    const chunks: Uint8Array[] = [];
    let total = 0;
    for (;;) {
      const { done, value } = await reader.read();
      if (done) break;
      total += value.length;
      if (total > MAX_BYTES) {
        await reader.cancel();
        throw new Error('Takvim çok büyük (8 MB sınırı)');
      }
      chunks.push(value);
    }
    const text = new TextDecoder().decode(
      chunks.reduce((acc, c) => {
        const next = new Uint8Array(acc.length + c.length);
        next.set(acc);
        next.set(c, acc.length);
        return next;
      }, new Uint8Array()),
    );
    if (!text.includes('BEGIN:VCALENDAR')) {
      throw new Error('Bu link bir takvim değil (iCal bekleniyordu)');
    }
    return text;
  } catch (e) {
    if (e instanceof DOMException && e.name === 'AbortError') {
      throw new Error('Takvim sunucusu zamanında cevap vermedi');
    }
    throw e;
  } finally {
    clearTimeout(timer);
  }
}

type DueSource = {
  id: string;
  owner_id: string;
  url: string;
  color_hex: string;
  tz: string;
  label: string;
  email: string | null;
};

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (req.method !== 'POST') return json({ error: 'POST bekleniyor' }, 405);

  const admin = createClient(
    Deno.env.get('SUPABASE_URL')!,
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
    { auth: { persistSession: false } },
  );

  // Kim çağırıyor?
  const cronSecret = Deno.env.get('ETKINLIK_CRON_SECRET');
  const fromCron = !!cronSecret && req.headers.get('x-cron-secret') === cronSecret;
  let onlyOwner: string | null = null;
  if (!fromCron) {
    const jwt = (req.headers.get('Authorization') ?? '').replace(/^Bearer\s+/i, '');
    const { data, error } = jwt ? await admin.auth.getUser(jwt) : { data: null, error: true };
    if (error || !data?.user) return json({ error: 'Oturum gerekli' }, 401);
    onlyOwner = data.user.id;
  }

  let onlySource: string | null = null;
  try {
    const body = await req.json();
    if (typeof body?.source_id === 'string') onlySource = body.source_id;
  } catch {
    // Gövdesiz çağrı: hepsi.
  }

  const { data: due, error } = await admin.rpc('event_sources_due', { only_owner: onlyOwner });
  if (error) return json({ error: error.message }, 500);

  const now = Date.now();
  const win = { from: now - DAY, to: now + 180 * DAY };
  const results: { id: string; written?: number; error?: string }[] = [];

  for (const s of (due ?? []) as DueSource[]) {
    if (onlySource && s.id !== onlySource) continue;
    try {
      const text = await fetchCalendar(s.url);
      const events = await buildEvents(
        parseCalendar(text),
        { id: s.id, ownerId: s.owner_id, colorHex: s.color_hex, tz: s.tz, email: s.email },
        win,
        now,
      );
      const { data: written, error: importError } = await admin.rpc('import_events', {
        sid: s.id,
        events,
        win_from: new Date(win.from).toISOString(),
        win_to: new Date(win.to).toISOString(),
      });
      if (importError) throw new Error(importError.message);
      const live = events.filter((e) => !e.cancelled).length;
      await admin.rpc('mark_event_source', { sid: s.id, p_error: null, p_count: live });
      results.push({ id: s.id, written: written as number });
    } catch (e) {
      const message = e instanceof Error ? e.message : String(e);
      await admin.rpc('mark_event_source', { sid: s.id, p_error: message, p_count: null });
      results.push({ id: s.id, error: message });
    }
  }

  return json({ sources: results.length, results });
});
