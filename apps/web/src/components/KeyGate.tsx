/**
 * The first visit: an API key, or the scripted model with no key at all.
 *
 * The key goes to the server with each request and is never stored there; it
 * stays in this browser's localStorage. `scripted` runs the whole agent on a
 * canned model — no key, no network, no cost.
 */

import {useState, type FormEvent} from 'react';

import type {Meta} from '../api.js';

export function KeyGate({meta, onKey}: {meta: Meta; onKey: (key: string) => void}) {
  const [key, setKey] = useState('');

  const submit = (event: FormEvent) => {
    event.preventDefault();
    const value = key.trim();
    if (value) onKey(value);
  };

  return (
    <div className="he-gate">
      <div className="he-gate-card">
        <h1>{meta.name}</h1>
        <p className="he-gate-lede">
          AI 健康管家：模型用 DeepSeek 逐回合生成界面，回答你的健康问题。
        </p>
        <form onSubmit={submit} className="he-gate-form">
          <label htmlFor="he-key">DeepSeek API Key</label>
          <input
            id="he-key"
            type="password"
            value={key}
            onChange={event => setKey(event.target.value)}
            placeholder="sk-…（platform.deepseek.com/api_keys）"
            autoFocus
          />
          <button type="submit" className="he-gate-submit" disabled={!key.trim()}>
            开始
          </button>
        </form>
        <div className="he-gate-divider">
          <span>或者</span>
        </div>
        <button className="he-gate-scripted" onClick={() => onKey('scripted')}>
          用脚本模式试用（不需要 Key）
        </button>
        <p className="he-gate-note">
          Key 只存在你的浏览器里，随每次请求发送，服务器不保存。
          也可以不填 Key，直接点上面的脚本模式。
        </p>
      </div>
    </div>
  );
}
