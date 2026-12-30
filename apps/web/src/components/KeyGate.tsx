/**
 * The first visit: an API key, or the scripted model with no key at all.
 *
 * The key goes to the server with each request and is never stored there; it
 * stays in this browser's localStorage. `scripted` runs the whole agent on a
 * canned model — no key, no network, no cost.
 */

import {useState, type FormEvent} from 'react';

import type {Meta} from '../api.js';
import {BrandMark} from './BrandMark.js';

export function KeyGate({meta, onKey}: {meta: Meta; onKey: (key: string) => void}) {
  const [key, setKey] = useState('');

  const submit = (event: FormEvent) => {
    event.preventDefault();
    const value = key.trim();
    if (value) onKey(value);
  };

  return (
    <div className="he-gate">
      <div className="he-aurora" aria-hidden>
        <span className="he-aurora-blob he-aurora-blob-1" />
        <span className="he-aurora-blob he-aurora-blob-2" />
        <span className="he-aurora-blob he-aurora-blob-3" />
      </div>

      <div className="he-gate-shell">
        <section className="he-gate-intro">
          <span className="he-gate-eyebrow">
            <span className="he-gate-eyebrow-mark" aria-hidden>
              <BrandMark size={26} />
            </span>
            AI 健康管家
          </span>
          <h1>
            你好，我是 <span className="he-gate-brand">{meta.name}</span>
          </h1>
          <p className="he-gate-tagline">
            记录步数、分析睡眠、管理目标——每一次回答，都会长成看得见、点得动的健康界面。
          </p>

          <ul className="he-gate-features">
            <li>
              <span className="he-gate-feature-icon is-steps" aria-hidden>
                <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" focusable="false">
                  <path d="M5 15.5v-2.2C5 11.4 4 10.5 4 8.3 4.1 5.6 5.4 2.5 8.2 2.5c1.9 0 2.5 1.8 2.5 3.4 0 3-1.9 5.3-1.9 8.2v1.4a1.9 1.9 0 0 1-3.8 0Z" />
                  <path d="M19 21v-2.2c0-2 1-2.9 1-5.1-.1-2.7-1.4-5.8-4.2-5.8-1.9 0-2.5 1.8-2.5 3.4 0 3 1.9 5.3 1.9 8.2V21a1.9 1.9 0 0 0 3.8 0Z" />
                </svg>
              </span>
              <div>
                <strong>一句话记录</strong>
                <small>步数、饮水、睡眠，说出来就记下</small>
              </div>
            </li>
            <li>
              <span className="he-gate-feature-icon is-sleep" aria-hidden>
                <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" focusable="false">
                  <path d="M20.8 13.2A8.5 8.5 0 1 1 10.8 3.2a6.8 6.8 0 0 0 10 10Z" />
                </svg>
              </span>
              <div>
                <strong>看得懂的洞察</strong>
                <small>睡眠报告与趋势，一眼读懂变化</small>
              </div>
            </li>
            <li>
              <span className="he-gate-feature-icon is-goal" aria-hidden>
                <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" focusable="false">
                  <circle cx="12" cy="12" r="8.6" />
                  <circle cx="12" cy="12" r="4.4" />
                  <circle cx="12" cy="12" r="0.8" fill="currentColor" />
                </svg>
              </span>
              <div>
                <strong>每天进步一点</strong>
                <small>目标进度围绕你实时更新</small>
              </div>
            </li>
          </ul>
        </section>

        <section className="he-gate-card">
          <div className="he-gate-card-head">
            <h2>开始体验</h2>
            <p className="he-gate-lede">连接 DeepSeek，或者先用脚本模式逛逛。</p>
          </div>
          <form onSubmit={submit} className="he-gate-form">
            <label htmlFor="he-key">DeepSeek API Key</label>
            <input
              id="he-key"
              type="password"
              value={key}
              onChange={event => setKey(event.target.value)}
              placeholder="sk-…（platform.deepseek.com/api_keys）"
              autoComplete="off"
              spellCheck={false}
              autoFocus
            />
            <button type="submit" className="he-gate-submit" disabled={!key.trim()}>
              开始
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.1" strokeLinecap="round" strokeLinejoin="round" aria-hidden focusable="false">
                <path d="M5 12h14" />
                <path d="m13 6 6 6-6 6" />
              </svg>
            </button>
          </form>
          <div className="he-gate-divider">
            <span>或者</span>
          </div>
          <button className="he-gate-scripted" onClick={() => onKey('scripted')}>
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" aria-hidden focusable="false">
              <path d="M12 3.5 13.7 9l5.5 1.7-5.5 1.7L12 17.9l-1.7-5.5L4.8 10.7 10.3 9 12 3.5Z" />
              <path d="M19 16.5v3" />
              <path d="M17.5 18h3" />
            </svg>
            用脚本模式试用（不需要 Key）
          </button>
          <p className="he-gate-note">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" aria-hidden focusable="false">
              <rect x="5" y="11" width="14" height="9" rx="2.5" />
              <path d="M8.5 11V8a3.5 3.5 0 0 1 7 0v3" />
            </svg>
            Key 只存在你的浏览器里，随每次请求发送，服务器不保存。
          </p>
        </section>
      </div>
    </div>
  );
}
