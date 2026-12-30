import {describe, expect, it} from 'vitest';
import {TOKEN_KEY, USER_KEY, deepseekKeyStorageName} from '../src/utils/storage.js';

describe('storage keys', () => {
  it('isolates the DeepSeek key per user', () => {
    expect(TOKEN_KEY).toBe('health-expert:token');
    expect(USER_KEY).toBe('health-expert:user');
    expect(deepseekKeyStorageName('a')).toBe('health-expert:key:a');
    expect(deepseekKeyStorageName('a')).not.toBe(deepseekKeyStorageName('b'));
  });
});
