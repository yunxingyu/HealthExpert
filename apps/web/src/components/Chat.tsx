/**
 * The conversation: every turn, a pinned composer, and the standing home
 * panel beside it.
 */

import {useEffect, useRef, useState, type CSSProperties, type FormEvent} from 'react';

import type {Meta} from '../api.js';
import {STANDING, type Turn} from '../conversation.js';
import {useAgent} from '../useAgent.js';
import {SurfaceView, useSurfaces} from './SurfaceView.js';
import {HomePanel} from './Home.js';
import {BrandMark} from './BrandMark.js';

export function Chat({meta, apiKey, model}: {meta: Meta; apiKey: string; model: string}) {
  const {state, surfaces, send, reset} = useAgent(apiKey, model);
  const [draft, setDraft] = useState('');
  const scrollRef = useRef<HTMLDivElement>(null);
  const bottomRef = useRef<HTMLDivElement>(null);
  const inputRef = useRef<HTMLTextAreaElement>(null);
  // Follow the answer as it streams, unless the person scrolled up to read.
  const stickToBottom = useRef(true);

  useEffect(() => {
    if (!stickToBottom.current) return;
    bottomRef.current?.scrollIntoView({behavior: 'smooth', block: 'end'});
  }, [state.turns, state.streaming]);

  useEffect(() => {
    const el = inputRef.current;
    if (!el) return;
    el.style.height = 'auto';
    el.style.height = `${Math.min(el.scrollHeight, 132)}px`;
  }, [draft]);

  const submit = (event: FormEvent) => {
    event.preventDefault();
    const said = draft.trim();
    if (!said || state.streaming) return;
    setDraft('');
    stickToBottom.current = true;
    void send(said);
  };

  const hasHome = surfaces.has('home');

  return (
    <div className="he-chat-layout">
      <main className="he-chat">
        <div
          className="he-chat-scroll"
          ref={scrollRef}
          onScroll={() => {
            const el = scrollRef.current;
            if (!el) return;
            stickToBottom.current = el.scrollHeight - el.scrollTop - el.clientHeight < 120;
          }}
        >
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
              {state.streaming && (
                <div className="he-turn he-turn-agent he-turn-live">
                  <span className="he-avatar" aria-hidden>
                    <BrandMark size={26} />
                  </span>
                  <div className="he-thinking" role="status" aria-label="正在思考">
                    <span className="he-thinking-dots" aria-hidden>
                      <i />
                      <i />
                      <i />
                    </span>
                    <span>正在思考…</span>
                  </div>
                </div>
              )}
              <div ref={bottomRef} />
            </div>
          )}
        </div>

        <div className="he-composer-dock">
          <form className="he-composer" onSubmit={submit}>
            <textarea
              ref={inputRef}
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
              rows={1}
              disabled={state.streaming}
              aria-label="输入消息"
            />
            <button
              type="submit"
              className="he-send"
              disabled={!draft.trim() || state.streaming}
              aria-label="发送"
            >
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.1" strokeLinecap="round" strokeLinejoin="round" aria-hidden focusable={false}>
                <path d="M12 19V5" />
                <path d="m5.5 11.5 6.5-6.5 6.5 6.5" />
              </svg>
              <span>发送</span>
            </button>
          </form>
          <footer className="he-footer">
            <span className="he-footer-record">
              <span className="he-footer-dot" aria-hidden />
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
        </div>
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
      <div className="he-turn he-turn-user">
        <div className="he-bubble he-bubble-user">
          {turn.fromSurface && <span className="he-bubble-kind">按下了界面</span>}
          <p>{turn.text}</p>
        </div>
      </div>
    );
  }
  const lastPart = turn.parts.length - 1;
  return (
    <div className="he-turn he-turn-agent">
      <span className="he-avatar" aria-hidden>
        <BrandMark size={26} />
      </span>
      <div className="he-bubble he-bubble-agent">
        {turn.parts.map((part, index) =>
          part.kind === 'text' ? (
            <p key={index} className="he-prose">
              {part.text}
              {turn.streaming && index === lastPart && <span className="he-caret" aria-hidden />}
            </p>
          ) : part.surfaceId && !(STANDING.has(part.surfaceId) && standingDrawn) ? (
            <SurfaceView key={index} surfaces={surfaces} surfaceId={part.surfaceId} />
          ) : null,
        )}
        {turn.tools.length > 0 && (
          <details className="he-tools">
            <summary>
              <span className="he-tools-chevron" aria-hidden>
                ▸
              </span>
              工具调用（{turn.tools.length}）
            </summary>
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
    </div>
  );
}

function Openers({meta, onPick}: {meta: Meta; onPick: (said: string) => void}) {
  return (
    <div className="he-openers">
      <span className="he-openers-eyebrow">
        <span className="he-pulse-dot" aria-hidden />
        AI 健康管家 · 随时在线
      </span>
      <h1>
        你好，我是 <span className="he-openers-brand">{meta.name}</span>
      </h1>
      <p>记录健康数据、分析睡眠、管理目标——界面会随着回答长出来。</p>
      <div className="he-openers-grid">
        {meta.openers.map((opener, index) => (
          <button
            key={index}
            className="he-opener"
            style={{'--he-delay': `${index * 70}ms`} as CSSProperties}
            onClick={() => onPick(opener)}
          >
            <span className="he-opener-icon" aria-hidden>
              <OpenerIcon text={opener} />
            </span>
            <span className="he-opener-text">{opener}</span>
            <span className="he-opener-go" aria-hidden>
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" focusable={false}>
                <path d="M5 12h14" />
                <path d="m13 6 6 6-6 6" />
              </svg>
            </span>
          </button>
        ))}
      </div>
      <div className="he-openers-foot" aria-hidden>
        <span>记录步数</span>
        <i />
        <span>睡眠分析</span>
        <i />
        <span>目标管理</span>
      </div>
    </div>
  );
}

function OpenerIcon({text}: {text: string}) {
  const common = {
    viewBox: '0 0 24 24',
    fill: 'none',
    stroke: 'currentColor',
    strokeWidth: 1.8,
    strokeLinecap: 'round' as const,
    strokeLinejoin: 'round' as const,
    'aria-hidden': true,
    focusable: false,
  };
  if (/睡/.test(text)) {
    return (
      <svg {...common}>
        <path d="M20.8 13.2A8.5 8.5 0 1 1 10.8 3.2a6.8 6.8 0 0 0 10 10Z" />
      </svg>
    );
  }
  if (/目标|设成/.test(text)) {
    return (
      <svg {...common}>
        <circle cx="12" cy="12" r="8.6" />
        <circle cx="12" cy="12" r="4.4" />
        <circle cx="12" cy="12" r="0.8" fill="currentColor" />
      </svg>
    );
  }
  if (/步|走|跑|运动/.test(text)) {
    return (
      <svg {...common}>
        <path d="M5 15.5v-2.2C5 11.4 4 10.5 4 8.3 4.1 5.6 5.4 2.5 8.2 2.5c1.9 0 2.5 1.8 2.5 3.4 0 3-1.9 5.3-1.9 8.2v1.4a1.9 1.9 0 0 1-3.8 0Z" />
        <path d="M19 21v-2.2c0-2 1-2.9 1-5.1-.1-2.7-1.4-5.8-4.2-5.8-1.9 0-2.5 1.8-2.5 3.4 0 3 1.9 5.3 1.9 8.2V21a1.9 1.9 0 0 0 3.8 0Z" />
      </svg>
    );
  }
  return (
    <svg {...common}>
      <path d="M11 20A7 7 0 0 1 9.8 6.1C15.5 5 17 4.5 19 2c1 2 2 4.2 2 8 0 5.5-4.8 10-10 10Z" />
      <path d="M2 21c0-3 1.9-5.4 5.1-6C9.5 14.5 12 13 13 12" />
    </svg>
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
