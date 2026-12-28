/**
 * The conversation: every turn, and the standing home panel beside it.
 */

import {useEffect, useRef, useState, type FormEvent} from 'react';

import type {Meta} from '../api.js';
import {STANDING, type Turn} from '../conversation.js';
import {useAgent} from '../useAgent.js';
import {SurfaceView, useSurfaces} from './SurfaceView.js';
import {HomePanel} from './Home.js';

export function Chat({meta, apiKey, model}: {meta: Meta; apiKey: string; model: string}) {
  const {state, surfaces, send, reset} = useAgent(apiKey, model);
  const [draft, setDraft] = useState('');
  const bottomRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    bottomRef.current?.scrollIntoView({behavior: 'smooth'});
  }, [state.turns]);

  const submit = (event: FormEvent) => {
    event.preventDefault();
    const said = draft.trim();
    if (!said || state.streaming) return;
    setDraft('');
    void send(said);
  };

  const hasHome = surfaces.has('home');

  return (
    <div className="he-chat-layout">
      <main className="he-chat">
        {state.turns.length === 0 ? (
          <Openers meta={meta} onPick={said => void send(said)} />
        ) : (
          <div className="he-turns">
            {state.turns.map(turn => (
              <TurnView
                key={turn.id}
                turn={turn}
                surfaces={surfaces}
                standingDrawn={hasHome}
              />
            ))}
            {state.streaming && <div className="he-thinking">正在思考…</div>}
          </div>
        )}

        <form className="he-composer" onSubmit={submit}>
          <textarea
            className="he-composer-input"
            value={draft}
            onChange={event => setDraft(event.target.value)}
            onKeyDown={event => {
              if (event.key === 'Enter' && !event.shiftKey) {
                event.preventDefault();
                submit(event);
              }
            }}
            placeholder="告诉我今天的步数、昨晚的睡眠，或者问我要点建议…"
            rows={2}
            disabled={state.streaming}
          />
          <button
            type="submit"
            className="he-send"
            disabled={!draft.trim() || state.streaming}
          >
            发送
          </button>
        </form>

        <footer className="he-footer">
          <span>
            已记录数据：{Object.keys(state.health).length > 0 ? summaryOf(state.health) : '—'}
          </span>
          <span className="he-footer-right">
            <span title="输入 / 输出 token">
              {state.usage.inputTokens} / {state.usage.outputTokens} tokens · {state.usage.turns} 轮
            </span>
            <button className="he-reset" onClick={reset}>
              重新开始
            </button>
          </span>
        </footer>
        <div ref={bottomRef} />
      </main>

      <aside className="he-side">
        <HomePanel surfaces={surfaces} hasHome={hasHome} />
      </aside>
    </div>
  );
}

function TurnView({
  turn,
  surfaces,
  standingDrawn,
}: {
  turn: Turn;
  surfaces: ReturnType<typeof useAgent>['surfaces'];
  standingDrawn: boolean;
}) {
  if (turn.role === 'user') {
    return (
      <div className="he-bubble he-bubble-user">
        {turn.fromSurface && <span className="he-bubble-kind">按下了界面</span>}
        <p>{turn.text}</p>
      </div>
    );
  }
  return (
    <div className="he-bubble he-bubble-agent">
      {turn.parts.map((part, index) =>
        part.kind === 'text' ? (
          <p key={index} className="he-prose">
            {part.text}
          </p>
        ) : part.surfaceId && !(STANDING.has(part.surfaceId) && standingDrawn) ? (
          <SurfaceView key={index} surfaces={surfaces} surfaceId={part.surfaceId} />
        ) : null,
      )}
      {turn.tools.length > 0 && (
        <details className="he-tools">
          <summary>工具调用（{turn.tools.length}）</summary>
          {turn.tools.map((tool, index) => (
            <div key={index} className="he-tool">
              <span className="he-tool-name">{tool.name}</span>
              <code className="he-tool-input">{JSON.stringify(tool.input)}</code>
              {tool.result !== undefined && (
                <code className={tool.isError ? 'he-tool-error' : 'he-tool-result'}>
                  {JSON.stringify(tool.result)}
                </code>
              )}
            </div>
          ))}
        </details>
      )}
      {turn.retrying && !turn.streaming && (
        <p className="he-retry">模型正在重画：{turn.retrying}</p>
      )}
      {turn.error && <p className="he-error">{turn.error}</p>}
    </div>
  );
}

function Openers({meta, onPick}: {meta: Meta; onPick: (said: string) => void}) {
  return (
    <div className="he-openers">
      <h1>你好，我是 {meta.name}</h1>
      <p>记录健康数据、分析睡眠、管理目标——界面会随着回答长出来。</p>
      <div className="he-openers-grid">
        {meta.openers.map((opener, index) => (
          <button key={index} className="he-opener" onClick={() => onPick(opener)}>
            {opener}
          </button>
        ))}
      </div>
    </div>
  );
}

function summaryOf(health: Record<string, unknown>): string {
  const said: string[] = [];
  for (const key of ['steps', 'sleepHours', 'heartRate', 'waterCups']) {
    const value = health[key];
    if (value !== undefined && value !== null) said.push(`${key}=${String(value)}`);
  }
  return said.join(', ') || '有记录';
}

export {useSurfaces};
