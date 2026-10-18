// `node --test supabase/functions/etkinlik-cek/` ile koşar (Node 22.6+ tür
// ayıklaması; Deno gerekmez).

import { strict as assert } from 'node:assert';
import { test } from 'node:test';

import { buildEvents, stableId } from './events.ts';
import { fromWall, parseCalendar, parseWhen, toWall, unfold } from './ics.ts';

const source = {
  id: 'src-1',
  ownerId: 'user-1',
  colorHex: 'FF38BDF8',
  tz: 'Europe/Istanbul',
  email: 'ali@example.com',
};

// 18 Ekim 2026 12:00 İstanbul.
const NOW = Date.UTC(2026, 9, 18, 9, 0);
const win = { from: NOW - 24 * 3600_000, to: NOW + 180 * 24 * 3600_000 };

function cal(body: string, head = ''): string {
  return [
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//Google Inc//Google Calendar 70.9054//EN',
    head,
    body.trim(),
    'END:VCALENDAR',
  ]
    .filter(Boolean)
    .join('\r\n');
}

async function run(text: string, src = source) {
  return buildEvents(parseCalendar(text), src, win, NOW);
}

test('katlanmış satır açılır', () => {
  assert.deepEqual(unfold('SUMMARY:Uzun\r\n  başlık\r\nX:1'), ['SUMMARY:Uzun başlık', 'X:1']);
});

test('saat dilimi: duvar saati ↔ UTC, yaz saati dahil', () => {
  const t = fromWall({ y: 2026, m: 7, d: 1, h: 9, mi: 0, s: 0 }, 'America/New_York');
  assert.equal(new Date(t).toISOString(), '2026-07-01T13:00:00.000Z');
  const w = toWall(Date.UTC(2026, 0, 15, 17, 30), 'Europe/Istanbul');
  assert.deepEqual([w.h, w.mi], [20, 30]);
  assert.equal(parseWhen('20261020', { VALUE: 'DATE' }, 'Europe/Istanbul')?.allDay, true);
});

test('Luma daveti: UTC saat İstanbul saatine çevrilir, takvime düşer', async () => {
  const [e] = await run(
    cal(`
BEGIN:VEVENT
UID:evt-abc@lu.ma
DTSTAMP:20261018T080000Z
DTSTART:20261024T160000Z
DTEND:20261024T180000Z
SUMMARY:Flutter İstanbul Buluşması
LOCATION:Kolektif House\\, Levent
URL:https://lu.ma/flutter-ist
DESCRIPTION:Gel tanış\\nKonuşmalar ve pizza
END:VEVENT`),
  );
  assert.equal(e.payload.title, 'Flutter İstanbul Buluşması');
  assert.equal(e.payload.date, '2026-10-24');
  assert.equal(e.payload.startHour, 19);
  assert.equal(e.payload.durationHours, 2);
  assert.equal(e.payload.place, 'Kolektif House, Levent');
  assert.equal(e.payload.inPool, false);
  assert.equal(e.payload.isFixed, true);
  assert.equal(e.payload.colorHex, 'FF38BDF8');
  assert.match(e.payload.body as string, /^https:\/\/lu\.ma\/flutter-ist\n\nGel tanış\nKonuşmalar/);
  assert.equal(e.cancelled, false);
});

test('Google: cevaplanmamış davet havuza, reddedilen iptal sayılır', async () => {
  const events = await run(
    cal(
      `
BEGIN:VEVENT
UID:a@google.com
DTSTART;TZID=Europe/Istanbul:20261021T100000
DTEND;TZID=Europe/Istanbul:20261021T103000
SUMMARY:Bekleyen
ORGANIZER;CN=Veli:mailto:veli@example.com
ATTENDEE;PARTSTAT=NEEDS-ACTION;CN=Ali:mailto:Ali.K@gmail.com
END:VEVENT
BEGIN:VEVENT
UID:b@google.com
DTSTART;TZID=Europe/Istanbul:20261022T100000
DTEND;TZID=Europe/Istanbul:20261022T110000
SUMMARY:Reddedilen
ATTENDEE;PARTSTAT=DECLINED:mailto:ali.k@gmail.com
END:VEVENT
BEGIN:VEVENT
UID:c@google.com
DTSTART;TZID=Europe/Istanbul:20261023T100000
DTEND;TZID=Europe/Istanbul:20261023T110000
SUMMARY:Kabul
ATTENDEE;PARTSTAT=ACCEPTED:mailto:ali.k@gmail.com
END:VEVENT`,
      // Google birincil takvimde takvim adı sahibin e-postası.
      'X-WR-CALNAME:ali.k@gmail.com\r\nX-WR-TIMEZONE:Europe/Istanbul',
    ),
  );
  const by = Object.fromEntries(events.map((e) => [e.payload.title, e]));
  assert.equal(by.Bekleyen.payload.inPool, true);
  assert.deepEqual(by.Bekleyen.payload.tags, ['davet']);
  assert.equal(by.Bekleyen.payload.startHour, 10);
  assert.equal(by.Bekleyen.payload.durationHours, 0.5);
  assert.equal(by.Reddedilen.cancelled, true);
  assert.equal(by.Kabul.payload.inPool, false);
  assert.deepEqual(by.Kabul.payload.tags, []);
});

test('iptal edilen etkinlik iptal işaretlenir', async () => {
  const [e] = await run(
    cal(`
BEGIN:VEVENT
UID:x
DTSTART:20261025T100000Z
DTEND:20261025T110000Z
STATUS:CANCELLED
SUMMARY:İptal
END:VEVENT`),
  );
  assert.equal(e.cancelled, true);
  assert.deepEqual(e.payload.tags, ['iptal']);
});

test('tam gün etkinlik saatsiz iş olur', async () => {
  const [e] = await run(
    cal(`
BEGIN:VEVENT
UID:allday
DTSTART;VALUE=DATE:20261029
DTEND;VALUE=DATE:20261030
SUMMARY:Cumhuriyet Bayramı kutlaması
END:VEVENT`),
  );
  assert.equal(e.payload.date, '2026-10-29');
  assert.equal(e.payload.startHour, null);
});

test('haftalık tekrar pencere içinde açılır; EXDATE ve istisna uygulanır', async () => {
  const events = await run(
    cal(`
BEGIN:VEVENT
UID:weekly
DTSTART;TZID=Europe/Istanbul:20261019T090000
DTEND;TZID=Europe/Istanbul:20261019T093000
RRULE:FREQ=WEEKLY;COUNT=4;BYDAY=MO
EXDATE;TZID=Europe/Istanbul:20261026T090000
SUMMARY:Haftalık toplantı
END:VEVENT
BEGIN:VEVENT
UID:weekly
RECURRENCE-ID;TZID=Europe/Istanbul:20261102T090000
DTSTART;TZID=Europe/Istanbul:20261103T140000
DTEND;TZID=Europe/Istanbul:20261103T150000
SUMMARY:Haftalık toplantı (Salı'ya alındı)
END:VEVENT`),
  );
  const dates = events.map((e) => `${e.payload.date} ${e.payload.startHour}`).sort();
  assert.deepEqual(dates, ['2026-10-19 9', '2026-11-03 14', '2026-11-09 9']);
  assert.equal(new Set(events.map((e) => e.id)).size, 3);
});

test('yıllar önce başlamış günlük tekrar da pencereye ulaşır', async () => {
  const events = await run(
    cal(`
BEGIN:VEVENT
UID:daily
DTSTART:20100101T060000Z
DTEND:20100101T061500Z
RRULE:FREQ=DAILY
SUMMARY:Sabah
END:VEVENT`),
  );
  assert.ok(events.length >= 180, `yalnız ${events.length} tekrar`);
  assert.equal(events[0].payload.startHour, 9);
  assert.equal(events[0].payload.durationHours, 0.25);
});

test('kimlik ve sürüm kararlı: aynı besleme aynı sonucu verir', async () => {
  const text = cal(`
BEGIN:VEVENT
UID:same
DTSTAMP:20261018T080000Z
DTSTART:20261024T160000Z
DTEND:20261024T180000Z
SUMMARY:Aynı
END:VEVENT`);
  const [a] = await run(text);
  const [b] = await buildEvents(
    parseCalendar(text.replace('DTSTAMP:20261018T080000Z', 'DTSTAMP:20261018T091500Z')),
    source,
    win,
    NOW + 3600_000,
  );
  assert.equal(a.id, b.id);
  assert.equal(a.rev, b.rev);
  assert.match(a.id, /^[0-9a-f]{8}-[0-9a-f]{4}-5[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/);
  assert.notEqual(await stableId(['user-2', 'src-1', 'same']), await stableId(['user-1', 'src-1', 'same']));
});

test('pencere dışındaki geçmiş etkinlik alınmaz', async () => {
  const events = await run(
    cal(`
BEGIN:VEVENT
UID:old
DTSTART:20250101T100000Z
DTEND:20250101T110000Z
SUMMARY:Eski
END:VEVENT`),
  );
  assert.equal(events.length, 0);
});
