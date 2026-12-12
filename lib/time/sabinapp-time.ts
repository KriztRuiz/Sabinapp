export const SABINAPP_TIME_ZONE = "America/Monterrey";

const formatter = new Intl.DateTimeFormat("en-CA", {
  timeZone: SABINAPP_TIME_ZONE,
  calendar: "gregory",
  numberingSystem: "latn",
  year: "numeric", month: "2-digit", day: "2-digit",
  hour: "2-digit", minute: "2-digit", second: "2-digit",
  hourCycle: "h23",
});

function localParts(date: Date) {
  const parts = Object.fromEntries(formatter.formatToParts(date).map(p => [p.type, p.value]));
  return { year: Number(parts.year), month: Number(parts.month), day: Number(parts.day),
    hour: Number(parts.hour), minute: Number(parts.minute), second: Number(parts.second) };
}

function utcCivil(y: number, m: number, d: number, h = 0, min = 0, s = 0) {
  const date = new Date(0);
  date.setUTCFullYear(y, m - 1, d);
  date.setUTCHours(h, min, s, 0);
  return date;
}

function parseCivil(value: string) {
  const match = /^(\d{4})-(\d{2})-(\d{2})(?:T(\d{2}):(\d{2})(?::(\d{2}))?)?$/.exec(value);
  if (!match) return null;
  const [y,m,d,h,min,s] = match.slice(1).map(v => Number(v ?? 0));
  if (y < 1 || m < 1 || m > 12 || d < 1 || d > 31 || h > 23 || min > 59 || s > 59) return null;
  const date = utcCivil(y,m,d,h,min,s);
  if (date.getUTCFullYear() !== y || date.getUTCMonth()+1 !== m || date.getUTCDate() !== d) return null;
  return date;
}

export function getLocalDate(date = new Date()) {
  const p = localParts(date);
  return String(p.year).padStart(4,"0") + "-" + String(p.month).padStart(2,"0") + "-" + String(p.day).padStart(2,"0");
}

export function getAgeFromBirthdate(birthdate: string, now = new Date()): number | null {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(birthdate)) return null;
  const birth = parseCivil(birthdate);
  if (!birth) return null;
  const p = localParts(now);
  const y = birth.getUTCFullYear(), m = birth.getUTCMonth()+1, d = birth.getUTCDate();
  if (birthdate > getLocalDate(now)) return null;
  return p.year-y-Number(p.month<m || (p.month===m && p.day<d));
}

// Resolve local civil time using the IANA zone, rejecting gaps and ambiguous times.
export function localDateTimeToIso(value: string): string | null {
  const target = parseCivil(value);
  if (!target || !value.includes("T")) return null;
  const t = target.getTime();
  const offsets = new Set<number>();
  for (const delta of [-86400000, 0, 86400000]) {
    const sample = new Date(t+delta);
    const p = localParts(sample);
    offsets.add(utcCivil(p.year,p.month,p.day,p.hour,p.minute,p.second).getTime()-sample.getTime());
  }
  const candidates = [...offsets].map(offset => new Date(t-offset)).filter(date => {
    const p = localParts(date);
    return utcCivil(p.year,p.month,p.day,p.hour,p.minute,p.second).getTime()===t;
  });
  return candidates.length===1 ? candidates[0].toISOString() : null;
}

export function getLocalDateInputValue(value: string | null): string {
  if (!value) return "";
  const date = new Date(value);
  return Number.isNaN(date.getTime()) ? "" : getLocalDate(date);
}

export function localMidnightIso(value: string): string {
  const result = localDateTimeToIso(value+"T00:00:00");
  if (!result) throw new Error("Fecha local no válida.");
  return result;
}
