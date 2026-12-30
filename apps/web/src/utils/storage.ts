/** localStorage keys. The DeepSeek key is isolated per account. */

export const TOKEN_KEY = 'health-expert:token';
export const USER_KEY = 'health-expert:user';

export function deepseekKeyStorageName(userId: string): string {
  return `health-expert:key:${userId}`;
}
