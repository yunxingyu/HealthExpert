/**
 * One conversation with the agent: the turn state machine.
 *
 * Sends turns and reads the server's SSE events into the transcript and the
 * surface store. The server owns the health record; the client carries it
 * back with every request (`resume`), so any instance can answer the next
 * turn, and mirrors it for the header.
 */

import {useCallback, useEffect, useMemo, useRef, useState} from 'react';

import {
  chat,
  type ChatEvent,
  type Health,
  type SurfaceAction,
} from './api.js';
import {
  EMPTY_USAGE,
  actionFrom,
  describeForTranscript,
  placeSurface,
  withText,
  type Turn,
  type Usage,
} from './conversation.js';
import {Surfaces} from './surfaces.js';

let turnCounter = 0;
const nextTurnId = (): string => `turn-${++turnCounter}`;

export interface AgentState {
  sessionId: string;
  turns: Turn[];
  health: Health;
  streaming: boolean;
  usage: Usage;
}

function patchTurn(turns: Turn[], id: string, patch: Partial<Turn>): Turn[] {
  return turns.map(turn => (turn.id === id ? {...turn, ...patch} : turn));
}

function recordTool(
  turns: Turn[],
  id: string,
  name: string,
  input: unknown,
): Turn[] {
  return patchTurn(turns, id, {
    tools: [...(turns.find(t => t.id === id)?.tools ?? []), {name, input}],
  });
}

function settleTool(
  turns: Turn[],
  id: string,
  name: string,
  result: unknown,
  isError?: boolean,
): Turn[] {
  return patchTurn(turns, id, {
    tools: (turns.find(t => t.id === id)?.tools ?? []).map(tool =>
      tool.name === name ? {...tool, result, isError} : tool,
    ),
  });
}

/**
 * The conversation. Everything a turn produces is applied here, in order, so
 * the transcript and the surfaces always tell the same story.
 */
export function useAgent(
  apiKey: string,
  model: string,
): {
  state: AgentState;
  surfaces: Surfaces;
  send: (message?: string, action?: SurfaceAction) => Promise<void>;
  reset: () => void;
} {
  const surfaces = useMemo(() => new Surfaces(), []);
  const [state, setState] = useState<AgentState>({
    sessionId: `s-${crypto.randomUUID().slice(0, 12)}`,
    turns: [],
    health: {},
    streaming: false,
    usage: EMPTY_USAGE,
  });
  const busy = useRef(false);

  // Presses are turns too: the SDK reports them, the server answers them.
  useEffect(() => {
    surfaces.onPress(press => {
      void send(undefined, actionFrom(press));
    });
    return () => surfaces.onPress(null);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [surfaces, apiKey, model]);

  const send = useCallback(
    async (message?: string, action?: SurfaceAction) => {
      if (busy.current) return;
      busy.current = true;
      const id = nextTurnId();
      const said = action
        ? describeForTranscript(action)
        : (message ?? '').trim();
      const userTurn: Turn = {
        id,
        role: 'user',
        text: said,
        parts: [],
        tools: [],
        streaming: false,
        fromSurface: Boolean(action),
      };
      const assistantId = nextTurnId();
      const assistant: Turn = {
        id: assistantId,
        role: 'assistant',
        text: '',
        parts: [],
        tools: [],
        streaming: true,
      };
      setState(prev => ({...prev, turns: [...prev.turns, userTurn, assistant], streaming: true}));

      let turnError: string | undefined;
      try {
        for await (const event of chat({
          sessionId: state.sessionId,
          apiKey,
          model,
          ...(message ? {message} : {}),
          ...(action ? {a2ui: [a2uiActionMessage(action)]} : {}),
          metadata: surfaces.metadata(),
          surfaces: surfaces.ids(),
          client: {today: new Date().toISOString().slice(0, 10)},
          resume: {health: state.health},
        })) {
          await applyEvent(event);
        }
      } finally {
        busy.current = false;
      }
      setState(prev => ({
        ...prev,
        streaming: false,
        turns: patchTurn(prev.turns, assistantId, {
          streaming: false,
          ...(turnError ? {error: turnError} : {}),
        }),
        usage: {...prev.usage, turns: prev.usage.turns + 1},
      }));
      return;

      async function applyEvent(event: ChatEvent) {
        switch (event.type) {
          case 'session':
            setState(prev => ({...prev, sessionId: event.sessionId}));
            break;
          case 'text':
            setState(prev => ({
              ...prev,
              turns: patchTurn(prev.turns, assistantId, {
                text: (prev.turns.find(t => t.id === assistantId)?.text ?? '') + event.delta,
                parts: withText(
                  prev.turns.find(t => t.id === assistantId)?.parts ?? [],
                  event.delta,
                  event.round,
                ),
              }),
            }));
            break;
          case 'ui': {
            surfaces.apply(event.messages);
            setState(prev => ({
              ...prev,
              turns: placeSurface(prev.turns, assistantId, event.surfaceId ?? ''),
            }));
            break;
          }
          case 'tool':
            setState(prev => ({
              ...prev,
              turns: recordTool(prev.turns, assistantId, event.name, event.input),
            }));
            break;
          case 'tool_result':
            setState(prev => ({
              ...prev,
              turns: settleTool(
                prev.turns,
                assistantId,
                event.name,
                event.result,
                event.isError,
              ),
            }));
            break;
          case 'usage':
            setState(prev => ({
              ...prev,
              usage: {
                inputTokens: prev.usage.inputTokens + event.inputTokens,
                outputTokens: prev.usage.outputTokens + event.outputTokens,
                cacheReadTokens: prev.usage.cacheReadTokens + event.cacheReadTokens,
                cacheWriteTokens: prev.usage.cacheWriteTokens + event.cacheWriteTokens,
                thoughtTokens: prev.usage.thoughtTokens + event.thoughtTokens,
                turns: prev.usage.turns,
              },
            }));
            break;
          case 'health':
          case 'resume':
            setState(prev => ({...prev, health: event.health}));
            break;
          case 'retry':
            setState(prev => ({
              ...prev,
              turns: patchTurn(prev.turns, assistantId, {retrying: event.reason}),
            }));
            break;
          case 'error':
            turnError = event.message;
            break;
          case 'timing':
            setState(prev => ({
              ...prev,
              turns: patchTurn(prev.turns, assistantId, {timing: event.ms}),
            }));
            break;
          case 'warning':
          case 'start':
          case 'ui_error':
          case 'done':
            break;
        }
      }
    },
    [apiKey, model, state.sessionId, state.health, surfaces],
  );

  const reset = useCallback(() => {
    surfaces.clear();
    setState(prev => ({
      sessionId: `s-${crypto.randomUUID().slice(0, 12)}`,
      turns: [],
      health: {},
      streaming: false,
      usage: EMPTY_USAGE,
    }));
  }, [surfaces]);

  return {state, surfaces, send, reset};
}

/** A press as the `{version, action}` message the server reads. */
export function a2uiActionMessage(action: SurfaceAction): Record<string, unknown> {
  return {
    version: '1.0',
    action: {
      name: action.name,
      surfaceId: action.surfaceId,
      ...(action.sourceComponentId ? {sourceComponentId: action.sourceComponentId} : {}),
      timestamp: action.timestamp ?? new Date().toISOString(),
      ...(action.context ? {context: action.context} : {}),
      ...(action.userMessage ? {userMessage: action.userMessage} : {}),
    },
  };
}

export {actionFrom};
