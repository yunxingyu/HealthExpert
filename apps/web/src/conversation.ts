/**
 * What a turn is, and how one grows while the agent is answering.
 *
 * A turn is not "some text, then a surface". A model says a sentence, draws,
 * and says another sentence, so a turn is a *sequence* of parts and these are
 * the functions that extend it: one for prose as it streams, one for a
 * surface the moment it is first seen.
 *
 * Nothing here is React, and nothing here knows what health is. That is on
 * purpose: the client is a renderer, and the server keeps the record.
 */

import type {SurfaceAction} from './api.js';

/** The record, as far as this client is concerned: whatever the server sent. */
export type Health = Record<string, unknown>;

export interface ToolCall {
  name: string;
  input: unknown;
  result?: unknown;
  isError?: boolean;
}

/** One piece of an assistant turn, in the order it arrived. */
export type TurnPart =
  /** `round` is the tool round this prose came from — see `withText`. */
  {kind: 'text'; text: string; round: number} | {kind: 'surface'; surfaceId: string};

export interface Turn {
  id: string;
  role: 'user' | 'assistant';
  /** For a user turn, what they said. For an assistant turn, see `parts`. */
  text: string;
  parts: TurnPart[];
  tools: ToolCall[];
  error?: string;
  /** Set while the agent is rewriting a block that did not compile. */
  retrying?: string;
  streaming: boolean;
  /** True when this user turn came from tapping the interface, not typing. */
  fromSurface?: boolean;
  /** Where this turn's time went, in milliseconds. Arrives once, at the end. */
  timing?: Record<string, number>;
}

/**
 * Appends a text delta to the open text part, or starts one.
 *
 * A new tool round starts a new part even when the last part is text. The
 * model says a sentence, calls a tool, then says another; those are two
 * paragraphs, and concatenating them reads as a typo rather than as two
 * thoughts.
 */
export function withText(parts: TurnPart[], delta: string, round: number): TurnPart[] {
  const last = parts[parts.length - 1];
  if (last?.kind === 'text' && last.round === round) {
    return [...parts.slice(0, -1), {kind: 'text', text: last.text + delta, round}];
  }
  return [...parts, {kind: 'text', text: delta, round}];
}

/** The surfaces that live somewhere of their own: the standing home panel. */
export const STANDING = new Set(['home']);

/** Records a surface once; later events for it only update the store. */
export function withSurface(parts: TurnPart[], surfaceId: string): TurnPart[] {
  if (STANDING.has(surfaceId)) return parts;
  if (parts.some(part => part.kind === 'surface' && part.surfaceId === surfaceId)) return parts;
  return [...parts, {kind: 'surface', surfaceId}];
}

/** Whether any turn already shows this surface. */
export function isShown(turns: Turn[], surfaceId: string): boolean {
  return turns.some(turn =>
    turn.parts.some(part => part.kind === 'surface' && part.surfaceId === surfaceId),
  );
}

/** Files a surface under the turn that first shows it, and nowhere else. */
export function placeSurface(turns: Turn[], turnId: string, surfaceId: string): Turn[] {
  if (isShown(turns, surfaceId)) return turns;
  return turns.map(turn =>
    turn.id === turnId ? {...turn, parts: withSurface(turn.parts, surfaceId)} : turn,
  );
}

export interface Usage {
  inputTokens: number;
  outputTokens: number;
  cacheReadTokens: number;
  cacheWriteTokens: number;
  thoughtTokens: number;
  turns: number;
}

export const EMPTY_USAGE: Usage = {
  inputTokens: 0,
  outputTokens: 0,
  cacheReadTokens: 0,
  cacheWriteTokens: 0,
  thoughtTokens: 0,
  turns: 0,
};

/** A press from the SDK, as the app holds it. */
export function actionFrom(
  press: {name: string; surfaceId: string; sourceComponentId?: string; userMessage?: string; timestamp?: string; context?: Record<string, unknown>},
): SurfaceAction {
  return {
    name: press.name,
    surfaceId: press.surfaceId,
    ...(press.sourceComponentId ? {sourceComponentId: press.sourceComponentId} : {}),
    ...(press.userMessage ? {userMessage: press.userMessage} : {}),
    timestamp: press.timestamp || new Date().toISOString(),
    ...(press.context ? {context: press.context} : {}),
  };
}

/** How an interaction reads in the transcript: what was pressed, in words. */
export function describeForTranscript(action: SurfaceAction): string {
  if (action.userMessage?.trim()) return action.userMessage.trim();
  const said = Object.entries(action.context ?? {})
    .map(([key, value]) => `${words(key)}: ${readable(value)}`)
    .filter(([, value]) => value !== undefined)
    .join(', ');
  const head = sentenceCase(words(action.name));
  return said ? `${head} — ${said}` : head;
}

export function readable(value: unknown): string | undefined {
  if (value === null || value === undefined || value === '') return undefined;
  if (typeof value === 'boolean') return value ? 'yes' : 'no';
  if (typeof value === 'number') return String(value);
  if (typeof value === 'string') return value;
  if (Array.isArray(value)) {
    const parts = value.map(readable).filter((part): part is string => part !== undefined);
    return parts.length ? parts.join(', ') : undefined;
  }
  return JSON.stringify(value);
}

/** `sleepHours` says "sleep hours". */
function words(key: string): string {
  return key
    .replace(/[_-]+/g, ' ')
    .replace(/([a-z0-9])([A-Z])/g, '$1 $2')
    .toLowerCase()
    .trim();
}

function sentenceCase(text: string): string {
  return text ? text[0]!.toUpperCase() + text.slice(1) : text;
}
