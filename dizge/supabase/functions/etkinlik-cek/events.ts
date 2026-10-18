// VEVENT → Dizge işi (`Task.toJson` şekli).
//
// Kurallar (docs/etkinlik-baglantisi-plani.md):
//   * kabul edilen / organizatörü kullanıcı olan / katılımcı listesi olmayan
//     etkinlik → takvime,
//   * cevaplanmamış davet (NEEDS-ACTION) → havuza, `davet` etiketiyle,
//   * reddedilen ya da iptal edilen → `cancelled` (sunucu daha önce yazdıysa
//     havuza `iptal` etiketiyle alır, yazmadıysa hiç yazmaz),
//   * tekrarlayan etkinlik pencere içinde tek tek açılır; Dizge rutinine
//     çevrilmez (kural eşlemesi kırılgan).

import {
  type Component,
  type Prop,
  type Wall,
  fromWall,
  isValidZone,
  parseDuration,
  parseWhen,
  prop,
  props,
  toWall,
  unescapeText,
  type When,
} from './ics.ts';

export type Source = {
  id: string;
  ownerId: string;
  colorHex: string;
  tz: string;
  /** Oturum e-postası; takvimin sahibini tanımak için. */
  email?: string | null;
};

export type ImportEvent = {
  id: string;
  rev: string;
  start: string;
  cancelled: boolean;
  payload: Record<string, unknown>;
};

export type Window = { from: number; to: number };

const HOUR = 3600_000;
const MAX_INSTANCES = 500;

// --- Katılım -----------------------------------------------------------------

export type Attendance = 'accepted' | 'pending' | 'declined';

function mailOf(p: Prop | undefined): string | null {
  if (!p) return null;
  const m = /^mailto:(.+)$/i.exec(p.value.trim());
  return m ? m[1].trim().toLowerCase() : null;
}

/**
 * Takvim sahibinin bu etkinliğe cevabı. Sahip, takvimin `X-WR-CALNAME`'i
 * (Google birincil takvimde sahibin e-postası) ya da oturum e-postası.
 * Hiçbiri katılımcı listesinde yoksa etkinlik sahibin kendi etkinliği sayılır.
 */
export function attendance(ev: Component, owners: Set<string>): Attendance {
  if (owners.has(mailOf(prop(ev, 'ORGANIZER')) ?? '')) return 'accepted';
  for (const a of props(ev, 'ATTENDEE')) {
    if (!owners.has(mailOf(a) ?? '')) continue;
    const st = (a.params.PARTSTAT ?? 'NEEDS-ACTION').toUpperCase();
    if (st === 'DECLINED') return 'declined';
    if (st === 'NEEDS-ACTION') return 'pending';
    return 'accepted';
  }
  return 'accepted';
}

// --- Tekrar ------------------------------------------------------------------

type Instance = { start: number; end: number; allDay: boolean; date?: When['date']; key: string };

const DAYS = ['SU', 'MO', 'TU', 'WE', 'TH', 'FR', 'SA'];

function addDays(w: Wall, n: number): Wall {
  const t = new Date(Date.UTC(w.y, w.m - 1, w.d + n));
  return { ...w, y: t.getUTCFullYear(), m: t.getUTCMonth() + 1, d: t.getUTCDate() };
}

function addMonths(w: Wall, n: number): Wall | null {
  const t = new Date(Date.UTC(w.y, w.m - 1 + n, 1));
  const y = t.getUTCFullYear();
  const m = t.getUTCMonth() + 1;
  const last = new Date(Date.UTC(y, m, 0)).getUTCDate();
  // 31'inde başlayan aylık etkinlik 30 çeken ayda yok (RFC 5545).
  return w.d > last ? null : { ...w, y, m };
}

function weekday(w: Wall): number {
  return new Date(Date.UTC(w.y, w.m - 1, w.d)).getUTCDay();
}

function keyOf(when: When): string {
  return when.allDay && when.date
    ? `${when.date.y}${String(when.date.m).padStart(2, '0')}${String(when.date.d).padStart(2, '0')}`
    : new Date(when.utc).toISOString();
}

/**
 * Başlangıç anlarını üretir. Açılım başlangıcın **duvar saatinde** yürür:
 * yaz saati değişse de haftalık 19:00 toplantısı 19:00'da kalır.
 */
function occurrences(start: When, rrule: string, win: Window): When[] {
  const rule: Record<string, string> = {};
  for (const part of rrule.split(';')) {
    const [k, v] = part.split('=');
    if (k && v) rule[k.toUpperCase()] = v;
  }
  const freq = rule.FREQ;
  if (!['DAILY', 'WEEKLY', 'MONTHLY', 'YEARLY'].includes(freq)) return [start];

  const interval = Math.max(1, Number(rule.INTERVAL ?? 1) || 1);
  const count = rule.COUNT ? Number(rule.COUNT) : Infinity;
  const until = rule.UNTIL ? parseWhen(rule.UNTIL, {}, start.zone)?.utc ?? Infinity : Infinity;
  const byDay = rule.BYDAY
    ? rule.BYDAY.split(',')
        .map((d) => DAYS.indexOf(d.replace(/^[+-]?\d+/, '')))
        .filter((d) => d >= 0)
    : [];

  const zone = start.zone;
  const base: Wall = start.allDay && start.date
    ? { ...start.date, h: 0, mi: 0, s: 0 }
    : toWall(start.utc, zone);

  const out: When[] = [];
  let produced = 0;
  const emit = (w: Wall): boolean => {
    const utc = fromWall(w, zone);
    if (utc < start.utc) return true;
    if (utc > until || produced >= count || utc > win.to) return false;
    produced++;
    // Pencereden çok önceki tekrarlar sayılır (COUNT) ama tutulmaz: yıllar
    // önce başlamış günlük bir etkinlik sınırı pencereye varmadan doldurmasın.
    if (utc < win.from - 2 * 24 * HOUR) return true;
    out.push(
      start.allDay
        ? { utc, allDay: true, date: { y: w.y, m: w.m, d: w.d }, zone }
        : { utc, allDay: false, zone },
    );
    return out.length < MAX_INSTANCES;
  };

  for (let i = 0; i < 50_000; i++) {
    if (freq === 'DAILY') {
      if (!emit(addDays(base, i * interval))) break;
    } else if (freq === 'WEEKLY') {
      const days = byDay.length ? [...byDay].sort((a, b) => a - b) : [weekday(base)];
      // Haftanın başı Pazartesi: etkinliğin haftasının Pazartesi'si + i hafta.
      const monday = addDays(base, -((weekday(base) + 6) % 7) + i * 7 * interval);
      let go = true;
      for (const d of [...days].sort((a, b) => ((a + 6) % 7) - ((b + 6) % 7))) {
        if (!emit(addDays(monday, (d + 6) % 7))) {
          go = false;
          break;
        }
      }
      if (!go) break;
    } else if (freq === 'MONTHLY') {
      const w = addMonths(base, i * interval);
      if (w && !emit(w)) break;
    } else {
      const w = addMonths(base, i * interval * 12);
      if (w && !emit(w)) break;
    }
  }
  return out;
}

/** Ana etkinliği ve RECURRENCE-ID'li istisnalarını pencere içinde açar. */
export function expand(
  master: Component,
  overrides: Component[],
  zone: string,
  win: Window,
): { ev: Component; inst: Instance }[] {
  const startP = prop(master, 'DTSTART');
  if (!startP) return [];
  const start = parseWhen(startP.value, startP.params, zone);
  if (!start) return [];
  const length = lengthOf(master, start, zone);

  const rrule = prop(master, 'RRULE')?.value;
  const starts = rrule ? occurrences(start, rrule, win) : [start];

  const ex = new Set<string>();
  for (const p of props(master, 'EXDATE')) {
    for (const v of p.value.split(',')) {
      const w = parseWhen(v, p.params, zone);
      if (w) ex.add(keyOf(w));
    }
  }

  const byKey = new Map<string, Component>();
  for (const o of overrides) {
    const r = prop(o, 'RECURRENCE-ID');
    const w = r && parseWhen(r.value, r.params, zone);
    if (w) byKey.set(keyOf(w), o);
  }

  const out: { ev: Component; inst: Instance }[] = [];
  for (const s of starts) {
    const key = keyOf(s);
    if (ex.has(key)) continue;
    const o = byKey.get(key);
    if (o) {
      byKey.delete(key);
      const inst = single(o, zone, key);
      if (inst) out.push({ ev: o, inst });
      continue;
    }
    out.push({
      ev: master,
      inst: { start: s.utc, end: s.utc + length, allDay: s.allDay, date: s.date, key },
    });
  }
  // Ana kuralın dışına taşınmış istisnalar (ör. başka güne alınmış tek oturum).
  for (const [key, o] of byKey) {
    const inst = single(o, zone, key);
    if (inst) out.push({ ev: o, inst });
  }
  return out.filter(({ inst }) => inst.end > win.from && inst.start < win.to);
}

function lengthOf(ev: Component, start: When, zone: string): number {
  const endP = prop(ev, 'DTEND');
  const end = endP && parseWhen(endP.value, endP.params, zone);
  if (end) return Math.max(0, end.utc - start.utc);
  const dur = prop(ev, 'DURATION');
  const ms = dur && parseDuration(dur.value);
  if (ms != null) return Math.max(0, ms);
  return start.allDay ? 24 * HOUR : 0;
}

function single(ev: Component, zone: string, key: string): Instance | null {
  const startP = prop(ev, 'DTSTART');
  const start = startP && parseWhen(startP.value, startP.params, zone);
  if (!start) return null;
  return {
    start: start.utc,
    end: start.utc + lengthOf(ev, start, zone),
    allDay: start.allDay,
    date: start.date,
    key,
  };
}

// --- İşe çevirme -------------------------------------------------------------

function pad(n: number): string {
  return String(n).padStart(2, '0');
}

function text(ev: Component, name: string): string {
  const p = prop(ev, name);
  return p ? unescapeText(p.value).trim() : '';
}

/** Google açıklamaları HTML taşıyabiliyor; düz metne indir, kısalt. */
function plain(s: string): string {
  return s
    .replace(/<br\s*\/?>/gi, '\n')
    .replace(/<\/p>/gi, '\n')
    .replace(/<[^>]+>/g, '')
    .replace(/&nbsp;/g, ' ')
    .replace(/&amp;/g, '&')
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/\n{3,}/g, '\n\n')
    .trim();
}

function bodyOf(ev: Component): { place: string; body: string } {
  const location = text(ev, 'LOCATION');
  const isLink = /^https?:\/\//i.test(location);
  const links = [
    text(ev, 'URL'),
    isLink ? location : '',
    text(ev, 'X-GOOGLE-CONFERENCE'),
  ].filter((v, i, a) => v && a.indexOf(v) === i);
  const desc = plain(text(ev, 'DESCRIPTION'));
  const short = desc.length > 600 ? `${desc.slice(0, 600).trimEnd()}…` : desc;
  return {
    place: isLink ? '' : location,
    body: [...links, short].filter(Boolean).join('\n\n'),
  };
}

async function sha1(s: string): Promise<Uint8Array> {
  const buf = await crypto.subtle.digest('SHA-1', new TextEncoder().encode(s));
  return new Uint8Array(buf);
}

// Kimliğin tuzu: başka bir uygulamanın aynı girdiyle ürettiği kimlikle çakışmasın.
const SALT = 'dizge.etkinlik-cek.v1';

/** Kararlı kimlik: aynı etkinlik her turda aynı işe yazılır (UUID v5 biçimi). */
export async function stableId(parts: string[]): Promise<string> {
  const h = await sha1(`${SALT}|${parts.join('|')}`);
  h[6] = (h[6] & 0x0f) | 0x50;
  h[8] = (h[8] & 0x3f) | 0x80;
  const hex = [...h.slice(0, 16)].map((b) => b.toString(16).padStart(2, '0')).join('');
  return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20)}`;
}

/** Takvimin bütün etkinliklerini içe alınacak işlere çevirir. */
export async function buildEvents(
  cal: Component,
  source: Source,
  win: Window,
  now = Date.now(),
): Promise<ImportEvent[]> {
  const userZone = isValidZone(source.tz) ? source.tz : 'Europe/Istanbul';
  const calZoneRaw = prop(cal, 'X-WR-TIMEZONE')?.value;
  const calZone = calZoneRaw && isValidZone(calZoneRaw) ? calZoneRaw : userZone;

  const owners = new Set<string>();
  const calName = prop(cal, 'X-WR-CALNAME')?.value.trim().toLowerCase();
  if (calName && calName.includes('@')) owners.add(calName);
  if (source.email) owners.add(source.email.toLowerCase());

  const groups = new Map<string, { master?: Component; overrides: Component[] }>();
  for (const ev of cal.children.filter((c) => c.type === 'VEVENT')) {
    const uid = prop(ev, 'UID')?.value ?? '';
    if (!uid) continue;
    const g = groups.get(uid) ?? { overrides: [] };
    if (prop(ev, 'RECURRENCE-ID')) g.overrides.push(ev);
    else g.master = ev;
    groups.set(uid, g);
  }

  const out: ImportEvent[] = [];
  const createdAt = new Date(now).toISOString();
  for (const [uid, g] of groups) {
    const instances = g.master
      ? expand(g.master, g.overrides, calZone, win)
      : g.overrides.flatMap((o) => expand(o, [], calZone, win));
    for (const { ev, inst } of instances) {
      const state = attendance(ev, owners);
      const cancelled =
        state === 'declined' || text(ev, 'STATUS').toUpperCase() === 'CANCELLED';
      const pending = state === 'pending';

      let date: string;
      let startHour: number | null = null;
      let durationHours = 1;
      if (inst.allDay && inst.date) {
        date = `${inst.date.y}-${pad(inst.date.m)}-${pad(inst.date.d)}`;
      } else {
        const w = toWall(inst.start, userZone);
        date = `${w.y}-${pad(w.m)}-${pad(w.d)}`;
        startHour = Math.round((w.h + w.mi / 60) * 100) / 100;
        const hours = (inst.end - inst.start) / HOUR;
        durationHours = Math.min(Math.max(hours || 1, 0.25), 24 - startHour);
        durationHours = Math.round(durationHours * 100) / 100;
      }

      const { place, body } = bodyOf(ev);
      const tags = cancelled ? ['iptal'] : pending ? ['davet'] : [];
      const id = await stableId([source.ownerId, source.id, uid, inst.key]);

      const payload: Record<string, unknown> = {
        kind: 'task',
        id,
        title: text(ev, 'SUMMARY') || 'Adsız etkinlik',
        body,
        place,
        sketch: null,
        startHour,
        durationHours,
        windowStart: null,
        windowEnd: null,
        timesOfDay: [],
        completedSlots: [],
        colorHex: source.colorHex,
        categoryName: '',
        repeat: { type: 'once', weekdays: [], until: null },
        date,
        inPool: pending || cancelled,
        isFixed: true,
        dueDate: null,
        completedOn: [],
        skippedOn: [],
        tags,
        status: 'todo',
        priority: 0,
        energy: null,
        timeSpentMinutes: 0,
        createdAt,
        sourceId: source.id,
      };
      // Değişiklik ölçüsü: damgalar dışındaki her şey. DTSTAMP her çekimde
      // değiştiği için (Google) ona bakılamaz.
      const rev = [...(await sha1(JSON.stringify({ ...payload, createdAt: null })))]
        .map((b) => b.toString(16).padStart(2, '0'))
        .join('');
      payload.sourceRev = rev;

      out.push({
        id,
        rev,
        start: new Date(inst.start).toISOString(),
        cancelled,
        payload,
      });
    }
  }
  return out;
}
