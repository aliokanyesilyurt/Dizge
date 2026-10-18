// iCalendar (RFC 5545) okuyucusu — yalnız `etkinlik-cek`in ihtiyacı kadarı.
//
// Paket yerine kendi okuyucumuz: gereken alt küme küçük (VEVENT, saat dilimi,
// basit RRULE) ve Deno ile Node'un ikisinde de bağımlılıksız çalışmalı;
// testler `node --test` ile koşuyor, makinede Deno yok.
//
// Saat dilimi hesabı `Intl` ile: VTIMEZONE bloklarını okumak yerine TZID'yi
// IANA adı sayıyoruz. Google ve Luma IANA adı yazıyor; tanınmayan ad (ör.
// Outlook'un "Turkey Standard Time"ı) takvimin ya da kullanıcının dilimine
// düşer.

export type Prop = { name: string; params: Record<string, string>; value: string };

export type Component = {
  type: string;
  props: Prop[];
  children: Component[];
};

/** Katlanmış satırları açar: CRLF + boşluk/sekme bir önceki satırın devamı. */
export function unfold(text: string): string[] {
  const raw = text.replace(/\r\n/g, '\n').replace(/\r/g, '\n').split('\n');
  const out: string[] = [];
  for (const line of raw) {
    if ((line.startsWith(' ') || line.startsWith('\t')) && out.length > 0) {
      out[out.length - 1] += line.slice(1);
    } else if (line.length > 0) {
      out.push(line);
    }
  }
  return out;
}

/** `NAME;P1=a;P2="b:c":değer` → Prop. Tırnak içindeki `:` ve `;` ayırmaz. */
export function parseLine(line: string): Prop | null {
  let i = 0;
  let inQuote = false;
  let colon = -1;
  for (; i < line.length; i++) {
    const ch = line[i];
    if (ch === '"') inQuote = !inQuote;
    else if (ch === ':' && !inQuote) {
      colon = i;
      break;
    }
  }
  if (colon < 0) return null;

  const head = line.slice(0, colon);
  const value = line.slice(colon + 1);
  const parts: string[] = [];
  let cur = '';
  inQuote = false;
  for (const ch of head) {
    if (ch === '"') inQuote = !inQuote;
    if (ch === ';' && !inQuote) {
      parts.push(cur);
      cur = '';
    } else {
      cur += ch;
    }
  }
  parts.push(cur);

  const params: Record<string, string> = {};
  for (const p of parts.slice(1)) {
    const eq = p.indexOf('=');
    if (eq < 0) continue;
    params[p.slice(0, eq).toUpperCase()] = p.slice(eq + 1).replace(/^"|"$/g, '');
  }
  return { name: parts[0].toUpperCase(), params, value };
}

/** Bütün dosyayı bileşen ağacına çevirir; kök VCALENDAR. */
export function parseCalendar(text: string): Component {
  const root: Component = { type: 'ROOT', props: [], children: [] };
  const stack: Component[] = [root];
  for (const line of unfold(text)) {
    const prop = parseLine(line);
    if (!prop) continue;
    if (prop.name === 'BEGIN') {
      const c: Component = { type: prop.value.toUpperCase(), props: [], children: [] };
      stack[stack.length - 1].children.push(c);
      stack.push(c);
    } else if (prop.name === 'END') {
      if (stack.length > 1) stack.pop();
    } else {
      stack[stack.length - 1].props.push(prop);
    }
  }
  return root.children.find((c) => c.type === 'VCALENDAR') ?? root;
}

export function prop(c: Component, name: string): Prop | undefined {
  return c.props.find((p) => p.name === name);
}

export function props(c: Component, name: string): Prop[] {
  return c.props.filter((p) => p.name === name);
}

/** TEXT değerindeki kaçışları çözer. */
export function unescapeText(v: string): string {
  return v.replace(/\\([nN,;\\])/g, (_, ch: string) =>
    ch === 'n' || ch === 'N' ? '\n' : ch,
  );
}

// --- Saat dilimi -------------------------------------------------------------

export type Wall = { y: number; m: number; d: number; h: number; mi: number; s: number };

const formatters = new Map<string, Intl.DateTimeFormat>();

export function isValidZone(tz: string): boolean {
  try {
    new Intl.DateTimeFormat('en-US', { timeZone: tz });
    return true;
  } catch {
    return false;
  }
}

function formatterFor(tz: string): Intl.DateTimeFormat {
  let f = formatters.get(tz);
  if (!f) {
    f = new Intl.DateTimeFormat('en-US', {
      timeZone: tz,
      hourCycle: 'h23',
      year: 'numeric',
      month: '2-digit',
      day: '2-digit',
      hour: '2-digit',
      minute: '2-digit',
      second: '2-digit',
    });
    formatters.set(tz, f);
  }
  return f;
}

/** UTC anını [tz]'deki duvar saatine çevirir. */
export function toWall(utcMs: number, tz: string): Wall {
  const parts: Record<string, number> = {};
  for (const p of formatterFor(tz).formatToParts(new Date(utcMs))) {
    if (p.type !== 'literal') parts[p.type] = Number(p.value);
  }
  return {
    y: parts.year,
    m: parts.month,
    d: parts.day,
    h: parts.hour === 24 ? 0 : parts.hour,
    mi: parts.minute,
    s: parts.second,
  };
}

function offsetMs(utcMs: number, tz: string): number {
  const w = toWall(utcMs, tz);
  return Date.UTC(w.y, w.m - 1, w.d, w.h, w.mi, w.s) - (utcMs - (utcMs % 1000));
}

/** [tz]'deki duvar saatini UTC anına çevirir (yaz saati geçişleri dahil). */
export function fromWall(w: Wall, tz: string): number {
  const guess = Date.UTC(w.y, w.m - 1, w.d, w.h, w.mi, w.s);
  const off1 = offsetMs(guess, tz);
  let t = guess - off1;
  const off2 = offsetMs(t, tz);
  if (off2 !== off1) t = guess - off2;
  return t;
}

// --- Tarih değerleri ---------------------------------------------------------

export type When = {
  /** UTC milisaniye. Tam gün etkinlikte günün [zone]'daki başlangıcı. */
  utc: number;
  allDay: boolean;
  /** Tam gün etkinliğin tarihi (saat diliminden bağımsız). */
  date?: { y: number; m: number; d: number };
  /** Değerin yorumlandığı dilim; tekrar açılımı duvar saatinde yürür. */
  zone: string;
};

/**
 * DTSTART/DTEND/EXDATE/RECURRENCE-ID değeri.
 * [fallbackZone]: TZID yoksa ya da tanınmıyorsa (takvimin ya da kullanıcının).
 */
export function parseWhen(
  value: string,
  params: Record<string, string>,
  fallbackZone: string,
): When | null {
  const v = value.trim();
  const dateOnly = /^(\d{4})(\d{2})(\d{2})$/.exec(v);
  if (dateOnly || params.VALUE === 'DATE') {
    const m = dateOnly ?? /^(\d{4})(\d{2})(\d{2})/.exec(v);
    if (!m) return null;
    const date = { y: +m[1], m: +m[2], d: +m[3] };
    return {
      utc: fromWall({ ...date, h: 0, mi: 0, s: 0 }, fallbackZone),
      allDay: true,
      date,
      zone: fallbackZone,
    };
  }

  const dt = /^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})?(Z)?$/.exec(v);
  if (!dt) return null;
  const wall: Wall = {
    y: +dt[1],
    m: +dt[2],
    d: +dt[3],
    h: +dt[4],
    mi: +dt[5],
    s: dt[6] ? +dt[6] : 0,
  };
  if (dt[7]) {
    return {
      utc: Date.UTC(wall.y, wall.m - 1, wall.d, wall.h, wall.mi, wall.s),
      allDay: false,
      zone: 'UTC',
    };
  }
  const zone = params.TZID && isValidZone(params.TZID) ? params.TZID : fallbackZone;
  return { utc: fromWall(wall, zone), allDay: false, zone };
}

/** `PT1H30M`, `P1D` gibi süreler → milisaniye. */
export function parseDuration(v: string): number | null {
  const m = /^([+-])?P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$/.exec(
    v.trim(),
  );
  if (!m) return null;
  const sign = m[1] === '-' ? -1 : 1;
  const [w, d, h, mi, s] = [m[2], m[3], m[4], m[5], m[6]].map((x) => (x ? +x : 0));
  return sign * ((((w * 7 + d) * 24 + h) * 60 + mi) * 60 + s) * 1000;
}
