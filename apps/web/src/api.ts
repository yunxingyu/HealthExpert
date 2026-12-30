/**
 * The HTTP API behind the app, and the types that describe it.
 *
 * The contract is in `docs/transport.md`; this file is only the client side
 * of it. The API key is sent in the request body, used once, and never
 * stored on the server; the browser keeps it in localStorage so the next
 * visit does not ask again.
 */

import client from './api/client.js';
import {useAuthStore} from './stores/authStore.js';
import type {AuthResponse, MembershipLevel, User, UserCreate, UserUpdate} from './types.js';
import {TOKEN_KEY} from './utils/storage.js';

export type {AuthResponse, MembershipLevel, User, UserCreate, UserUpdate} from './types.js';

export type Health = Record<string, unknown>;

export interface ModelOption {
  id: string;
  label: string;
  note?: string;
}

export interface SkillInfo {
  variant: string;
  skills: string[];
  inferenceFormat: string;
  protocolVersion: string;
  characters: number;
}

export interface BackendOption {
  id: string;
  label: string;
  origin: string;
  voice?: boolean;
  note?: string;
}

export interface Meta {
  name: string;
  catalogId: string;
  protocolVersion: string;
  defaultModel: string;
  defaultSkill: string;
  models: ModelOption[];
  surfaces: string[];
  skills: SkillInfo[];
  openers: string[];
  keyProvided: boolean;
  runtime: string;
  backends: BackendOption[];
  membershipLevels: MembershipLevel[];
}

/** A press, as the renderer reports it: A2UI v1.0's `A2uiRendererActionMessage`. */
export interface SurfaceAction {
  name: string;
  surfaceId: string;
  sourceComponentId?: string;
  timestamp?: string;
  context?: Record<string, unknown>;
  userMessage?: string;
}

/** What the renderer says about itself, on every request (v1.0 metadata). */
export interface RendererMetadata {
  a2uiRendererCapabilities?: unknown;
  a2uiRendererDataModel?: unknown;
}

/** A press as the renderer's `{version, action}` message the server reads. */
export function actionMessage(action: SurfaceAction): Record<string, unknown> {
  return {
    version: '1.0',
    action: {
      name: action.name,
      surfaceId: action.surfaceId,
      ...(action.sourceComponentId ? {sourceComponentId: action.sourceComponentId} : {}),
      timestamp: action.timestamp || new Date().toISOString(),
      ...(action.context ? {context: action.context} : {}),
      ...(action.userMessage ? {userMessage: action.userMessage} : {}),
    },
  };
}

/** Everything a turn's request carries; the server's events are below. */
export interface ChatRequest {
  sessionId: string;
  apiKey: string;
  message?: string;
  surface?: string;
  model?: string;
  a2ui?: Record<string, unknown>[];
  metadata?: RendererMetadata;
  surfaces?: string[];
  client?: Record<string, unknown>;
  resume?: {health: Health};
}

export interface UsageEvent {
  inputTokens: number;
  outputTokens: number;
  cacheReadTokens: number;
  cacheWriteTokens: number;
  thoughtTokens: number;
}

export type ChatEvent =
  | {type: 'session'; sessionId: string}
  | {type: 'warning'; message: string}
  | {type: 'start'; model: string; surfaceId?: string}
  | {type: 'ui'; surfaceId?: string; messages: unknown[]; done?: boolean}
  | {type: 'text'; delta: string; round: number}
  | {type: 'retry'; reason: string}
  | {type: 'ui_error'; message: string; express?: string; source?: string}
  | {type: 'tool'; name: string; input: unknown; status: string}
  | {type: 'tool_result'; name: string; result: unknown; isError?: boolean}
  | {type: 'usage'} & UsageEvent
  | {type: 'health'; health: Health}
  | {type: 'resume'; health: Health}
  | {type: 'error'; message: string; retryable?: boolean}
  | {type: 'done'; stopReason?: string}
  | {type: 'timing'; ms: Record<string, number>};

const api = (path: string): string => path;

export async function loadMeta(): Promise<Meta> {
  const response = await fetch(api('/api/meta'));
  if (!response.ok) throw new Error(`meta failed (${response.status})`);
  return (await response.json()) as Meta;
}

export async function loadCatalogJson(): Promise<unknown> {
  const response = await fetch(api('/api/catalog'));
  if (!response.ok) throw new Error(`catalog failed (${response.status})`);
  return response.json();
}

/** A surface's messages as Express, for the Wire view. */
export async function express(messages: unknown[]): Promise<string> {
  const response = await fetch(api('/api/express'), {
    method: 'POST',
    headers: {'content-type': 'application/json'},
    body: JSON.stringify({messages}),
  });
  if (!response.ok) {
    const body = (await response.json().catch(() => ({}))) as {error?: string};
    throw new Error(body.error || `express failed (${response.status})`);
  }
  const body = (await response.json()) as {express: string};
  return body.express;
}

/** Account and user-management endpoints, JSON via the axios client. */
export async function login(username: string, password: string): Promise<AuthResponse> {
  const response = await client.post<AuthResponse>('/auth/login', {username, password});
  return response.data;
}

export async function register(body: {
  username: string;
  password: string;
  display_name?: string;
}): Promise<AuthResponse> {
  const response = await client.post<AuthResponse>('/auth/register', body);
  return response.data;
}

export async function loadMe(): Promise<User> {
  const response = await client.get<User>('/auth/me');
  return response.data;
}

export async function updateMyMembership(level: string): Promise<User> {
  const response = await client.patch<User>('/auth/me/membership', {membership_level: level});
  return response.data;
}

export async function listUsers(): Promise<User[]> {
  const response = await client.get<User[]>('/users');
  return response.data;
}

export async function createUser(body: UserCreate): Promise<User> {
  const response = await client.post<User>('/users', body);
  return response.data;
}

export async function updateUser(id: string, body: UserUpdate): Promise<User> {
  const response = await client.patch<User>(`/users/${encodeURIComponent(id)}`, body);
  return response.data;
}

export async function deleteUser(id: string): Promise<void> {
  await client.delete(`/users/${encodeURIComponent(id)}`);
}

/**
 * `fetch` with the bearer token. A 401 means the session is gone: clear it
 * and send the browser to the login page, then let the caller see the
 * response and take its own non-ok branch.
 */
export async function authorizedFetch(
  input: RequestInfo | URL,
  init?: RequestInit,
): Promise<Response> {
  const headers = new Headers(init?.headers);
  const token = typeof localStorage === 'undefined' ? null : localStorage.getItem(TOKEN_KEY);
  if (token) headers.set('Authorization', `Bearer ${token}`);
  const response = await fetch(input, {...init, headers});
  if (response.status === 401) {
    useAuthStore.getState().logout();
    if (typeof window !== 'undefined' && window.location.pathname !== '/login') {
      window.location.assign('/login');
    }
  }
  return response;
}

/** The session the server holds, for a reload. */
export async function loadSession(sessionId: string): Promise<{health: Health; turns: number}> {
  const response = await authorizedFetch(api(`/api/session?sessionId=${encodeURIComponent(sessionId)}`));
  if (!response.ok) return {health: {}, turns: 0};
  return (await response.json()) as {health: Health; turns: number};
}

export async function resetSession(sessionId: string): Promise<void> {
  await authorizedFetch(api('/api/session/reset'), {
    method: 'POST',
    headers: {'content-type': 'application/json'},
    body: JSON.stringify({sessionId}),
  });
}

/**
 * One turn, as server-sent events.
 *
 * Never throws: a refused request or a broken stream is reported as an
 * `{type: 'error'}` event, so the transcript always says what happened.
 */
export async function* chat(request: ChatRequest): AsyncGenerator<ChatEvent> {
  const response = await authorizedFetch(api('/api/chat'), {
    method: 'POST',
    headers: {'content-type': 'application/json'},
    body: JSON.stringify(request),
  });
  if (!response.ok) {
    let message = `the server refused the turn (${response.status})`;
    try {
      const body = (await response.json()) as {detail?: string};
      if (body.detail) message = body.detail;
    } catch {
      // The status is all there is.
    }
    yield {type: 'error', message};
    return;
  }
  if (!response.body) {
    yield {type: 'error', message: 'the server sent no stream'};
    return;
  }

  const reader = response.body.getReader();
  const decoder = new TextDecoder();
  let buffer = '';
  while (true) {
    const {done, value} = await reader.read();
    if (done) break;
    buffer += decoder.decode(value, {stream: true});
    let split;
    while ((split = buffer.indexOf('\n\n')) >= 0) {
      const frame = buffer.slice(0, split);
      buffer = buffer.slice(split + 2);
      for (const line of frame.split('\n')) {
        if (!line.startsWith('data: ')) continue;
        try {
          yield JSON.parse(line.slice(6)) as ChatEvent;
        } catch {
          // A frame that is not JSON is dropped, not guessed at.
        }
      }
    }
  }
}
