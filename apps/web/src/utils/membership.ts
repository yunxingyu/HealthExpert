/** Membership level helpers. Unknown levels fail closed. */

import type {MembershipLevel} from '../types.js';

export function levelRank(code: string, levels: MembershipLevel[]): number {
  return levels.find(level => level.code === code)?.rank ?? -1;
}

export function atLeast(
  current: string | null | undefined,
  required: string,
  levels: MembershipLevel[],
): boolean {
  if (!current) return false;
  const currentRank = levelRank(current, levels);
  const requiredRank = levelRank(required, levels);
  return currentRank >= 0 && requiredRank >= 0 && currentRank >= requiredRank;
}

export function levelLabel(code: string | null | undefined, levels: MembershipLevel[]): string {
  if (code === null || code === undefined) return '';
  return levels.find(level => level.code === code)?.label ?? code;
}
