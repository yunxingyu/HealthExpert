/**
 * The shell: key gate, header, and the two views — the conversation and the
 * catalog browser.
 */

import {useCallback, useEffect, useState} from 'react';

import {loadMeta, type Meta} from './api.js';
import {KeyGate} from './components/KeyGate.js';
import {Chat} from './components/Chat.js';
import {CatalogView} from './components/Catalog.js';

type View = 'chat' | 'catalog';

const KEY_STORAGE = 'health-expert:key';

export function App() {
  const [meta, setMeta] = useState<Meta | null>(null);
  const [apiKey, setApiKey] = useState<string>(() => localStorage.getItem(KEY_STORAGE) ?? '');
  const [model, setModel] = useState<string>('');
  const [view, setView] = useState<View>('chat');
  const [theme, setTheme] = useState<'light' | 'dark' | 'system'>(
    () =>
      (localStorage.getItem('health-expert:theme') as 'light' | 'dark' | 'system') ?? 'system',
  );

  useEffect(() => {
    loadMeta()
      .then(next => {
        setMeta(next);
        setModel(next.defaultModel);
        document.title = next.name;
      })
      .catch(error => console.error('meta failed:', error));
  }, []);

  useEffect(() => {
    if (theme === 'system') {
      delete document.documentElement.dataset.theme;
    } else {
      document.documentElement.dataset.theme = theme;
    }
    localStorage.setItem('health-expert:theme', theme);
  }, [theme]);

  const keepKey = useCallback((key: string) => {
    setApiKey(key);
    localStorage.setItem(KEY_STORAGE, key);
  }, []);

  if (!meta) return <div className="he-loading">正在连接 HealthExpert…</div>;

  if (!apiKey && !meta.keyProvided) {
    return <KeyGate meta={meta} onKey={keepKey} />;
  }

  return (
    <div className="he-shell">
      <header className="he-header">
        <div className="he-brand">
          <span className="he-brand-mark" aria-hidden>
            <svg viewBox="0 0 32 32" width="26" height="26">
              <rect width="32" height="32" rx="9" fill="currentColor" />
              <path
                d="M6 16h4l3-8 5 16 3-8h5"
                fill="none"
                stroke={theme === 'dark' ? '#081410' : '#ffffff'}
                strokeWidth="2.4"
                strokeLinecap="round"
                strokeLinejoin="round"
              />
            </svg>
          </span>
          <div className="he-brand-text">
            <span className="he-brand-name">{meta.name}</span>
            <span className="he-brand-sub">AI 健康管家 · 界面由模型逐回合生成</span>
          </div>
        </div>

        <nav className="he-tabs" role="tablist">
          <button
            role="tab"
            aria-selected={view === 'chat'}
            className={view === 'chat' ? 'he-tab he-tab-active' : 'he-tab'}
            onClick={() => setView('chat')}
          >
            对话
          </button>
          <button
            role="tab"
            aria-selected={view === 'catalog'}
            className={view === 'catalog' ? 'he-tab he-tab-active' : 'he-tab'}
            onClick={() => setView('catalog')}
          >
            组件目录
          </button>
        </nav>

        <div className="he-header-tools">
          <select
            className="he-model"
            value={model}
            onChange={event => setModel(event.target.value)}
            title="回答问题的模型"
          >
            {meta.models.map(entry => (
              <option key={entry.id} value={entry.id}>
                {entry.label}
              </option>
            ))}
          </select>
          <select
            className="he-theme"
            value={theme}
            onChange={event => setTheme(event.target.value as typeof theme)}
            title="主题"
          >
            <option value="system">自动</option>
            <option value="light">浅色</option>
            <option value="dark">深色</option>
          </select>
          <button className="he-key-button" onClick={() => keepKey('')} title="换一个 API Key">
            {apiKey === 'scripted' ? '脚本模式' : 'DeepSeek'}
          </button>
        </div>
      </header>

      {view === 'chat' ? (
        <Chat meta={meta} apiKey={apiKey} model={model} />
      ) : (
        <CatalogView />
      )}
    </div>
  );
}
