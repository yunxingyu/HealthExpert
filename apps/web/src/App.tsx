/**
 * The shell: key gate, header, and the two views — the conversation and the
 * catalog browser.
 */

import {useCallback, useEffect, useState} from 'react';

import {loadMeta, type Meta} from './api.js';
import {BrandMark} from './components/BrandMark.js';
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

  if (!meta) {
    return (
      <div className="he-loading" role="status" aria-live="polite">
        <span className="he-loading-mark">
          <BrandMark size={44} />
        </span>
        <span className="he-loading-text">正在唤醒你的健康管家</span>
        <span className="he-loading-dots" aria-hidden>
          <i />
          <i />
          <i />
        </span>
      </div>
    );
  }

  if (!apiKey && !meta.keyProvided) {
    return <KeyGate meta={meta} onKey={keepKey} />;
  }

  return (
    <div className="he-shell">
      <div className="he-aurora" aria-hidden>
        <span className="he-aurora-blob he-aurora-blob-1" />
        <span className="he-aurora-blob he-aurora-blob-2" />
        <span className="he-aurora-blob he-aurora-blob-3" />
      </div>

      <header className="he-header">
        <div className="he-brand">
          <span className="he-brand-mark" aria-hidden>
            <BrandMark size={30} />
          </span>
          <div className="he-brand-text">
            <span className="he-brand-name">{meta.name}</span>
            <span className="he-brand-sub">AI 健康管家 · 界面由模型逐回合生成</span>
          </div>
        </div>

        <nav className="he-tabs" role="tablist" aria-label="视图">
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
            aria-label="回答问题的模型"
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
            aria-label="主题"
          >
            <option value="system">自动</option>
            <option value="light">浅色</option>
            <option value="dark">深色</option>
          </select>
          <button
            className="he-key-button"
            onClick={() => keepKey('')}
            title="换一个 API Key"
            aria-label="换一个 API Key"
          >
            <span className="he-status-dot" aria-hidden />
            {apiKey === 'scripted' ? '脚本模式' : 'DeepSeek'}
          </button>
        </div>
      </header>

      <div className="he-view" key={view}>
        {view === 'chat' ? (
          <Chat meta={meta} apiKey={apiKey} model={model} />
        ) : (
          <CatalogView />
        )}
      </div>
    </div>
  );
}
