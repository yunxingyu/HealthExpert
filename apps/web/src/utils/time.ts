/**
 * Server timestamp helpers.
 *
 * The SQLite default deployment stores aware columns as naive UTC wall time
 * and serializes them without a `Z` or offset, while PostgreSQL returns an
 * explicit `+00:00`. Parsing a naive string with `new Date(value)` would treat
 * it as local time, so naive values are normalized to UTC first.
 */

/** Parse a server timestamp, treating naive values as UTC. */
export function parseServerTime(value: string): Date {
  let iso = value.trim();
  if (iso.includes(' ')) iso = iso.replace(' ', 'T');
  if (!iso.includes('T')) iso = `${iso}T00:00:00`;
  const hasZone = /(?:Z|[+-]\d{2}:?\d{2})$/i.test(iso);
  return new Date(hasZone ? iso : `${iso}Z`);
}

/** Format a server timestamp in local time as `YYYY-MM-DD HH:mm`. */
export function formatDateTime(value: string | null | undefined): string {
  if (!value) return '';
  const date = parseServerTime(value);
  if (Number.isNaN(date.getTime())) return value;
  const pad = (part: number) => String(part).padStart(2, '0');
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())} ${pad(
    date.getHours(),
  )}:${pad(date.getMinutes())}`;
}
