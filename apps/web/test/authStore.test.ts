// @vitest-environment happy-dom
import {beforeEach, describe, expect, it} from 'vitest';
import {useAuthStore} from '../src/stores/authStore.js';
import {TOKEN_KEY, USER_KEY} from '../src/utils/storage.js';
import type {User} from '../src/types.js';

const USER: User = {
  id: 'u1', username: 'alice', display_name: '小艾', email: null,
  role: 'user', membership_level: 'free', is_active: true,
  created_at: '2026-12-30T00:00:00Z', last_login_at: null,
};

describe('auth store', () => {
  beforeEach(() => {
    localStorage.clear();
    useAuthStore.getState().logout();
  });
  it('setAuth persists token and user', () => {
    useAuthStore.getState().setAuth('tok', USER);
    expect(localStorage.getItem(TOKEN_KEY)).toBe('tok');
    expect(JSON.parse(localStorage.getItem(USER_KEY)!).username).toBe('alice');
    expect(useAuthStore.getState().token).toBe('tok');
  });
  it('setUser updates membership and persists', () => {
    useAuthStore.getState().setAuth('tok', USER);
    useAuthStore.getState().setUser({...USER, membership_level: 'premium'});
    expect(useAuthStore.getState().user?.membership_level).toBe('premium');
    expect(JSON.parse(localStorage.getItem(USER_KEY)!).membership_level).toBe('premium');
  });
  it('logout clears state and storage', () => {
    useAuthStore.getState().setAuth('tok', USER);
    useAuthStore.getState().logout();
    expect(useAuthStore.getState().token).toBeNull();
    expect(useAuthStore.getState().user).toBeNull();
    expect(localStorage.getItem(TOKEN_KEY)).toBeNull();
  });
});
