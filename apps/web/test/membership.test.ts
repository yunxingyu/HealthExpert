import {describe, expect, it} from 'vitest';
import {atLeast, levelLabel} from '../src/utils/membership.js';
import type {MembershipLevel} from '../src/types.js';

const LEVELS: MembershipLevel[] = [
  {code: 'free', label: '普通会员', rank: 0, description: ''},
  {code: 'plus', label: '高级会员', rank: 1, description: ''},
  {code: 'premium', label: '尊享会员', rank: 2, description: ''},
];

describe('membership helpers', () => {
  it('compares ranks', () => {
    expect(atLeast('premium', 'plus', LEVELS)).toBe(true);
    expect(atLeast('plus', 'plus', LEVELS)).toBe(true);
    expect(atLeast('free', 'plus', LEVELS)).toBe(false);
  });
  it('fails closed for unknown or missing levels', () => {
    expect(atLeast('vip', 'free', LEVELS)).toBe(false);
    expect(atLeast('free', 'vip', LEVELS)).toBe(false);
    expect(atLeast(null, 'free', LEVELS)).toBe(false);
  });
  it('labels levels and falls back to the raw code', () => {
    expect(levelLabel('plus', LEVELS)).toBe('高级会员');
    expect(levelLabel('unknown', LEVELS)).toBe('unknown');
    expect(levelLabel(undefined, LEVELS)).toBe('');
  });
});
