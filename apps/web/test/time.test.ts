import {describe, expect, it} from 'vitest';
import {formatDateTime, parseServerTime} from '../src/utils/time.js';

const EXPECTED = Date.UTC(2026, 11, 30, 4, 0, 0);

describe('server time helpers', () => {
  it('treats naive timestamps as UTC', () => {
    expect(parseServerTime('2026-12-30T04:00:00').getTime()).toBe(EXPECTED);
    expect(parseServerTime('2026-12-30 04:00:00').getTime()).toBe(EXPECTED);
    expect(parseServerTime('2026-12-30T04:00:00.123456').getTime()).toBe(EXPECTED + 123);
  });

  it('keeps timestamps that already carry a zone', () => {
    expect(parseServerTime('2026-12-30T04:00:00Z').getTime()).toBe(EXPECTED);
    expect(parseServerTime('2026-12-30T04:00:00+00:00').getTime()).toBe(EXPECTED);
    expect(parseServerTime('2026-12-30T12:00:00+08:00').getTime()).toBe(EXPECTED);
  });

  it('formats naive timestamps in local time and leaves blanks empty', () => {
    const local = new Date(EXPECTED);
    const pad = (part: number) => String(part).padStart(2, '0');
    const expectedLocal = `${local.getFullYear()}-${pad(local.getMonth() + 1)}-${pad(
      local.getDate(),
    )} ${pad(local.getHours())}:${pad(local.getMinutes())}`;

    expect(formatDateTime('2026-12-30T04:00:00')).toBe(expectedLocal);
    expect(formatDateTime('2026-12-30 04:00:00')).toBe(expectedLocal);
    expect(formatDateTime(null)).toBe('');
    expect(formatDateTime(undefined)).toBe('');
  });

  it('falls back to the raw value when unparseable', () => {
    expect(Number.isNaN(parseServerTime('not-a-date').getTime())).toBe(true);
    expect(formatDateTime('not-a-date')).toBe('not-a-date');
  });
});
