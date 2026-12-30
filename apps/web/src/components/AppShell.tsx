/**
 * The signed-in shell: header, navigation and the view the route asks for.
 * The DeepSeek key lives per account in localStorage, so signing in as
 * someone else never shows another person's key.
 */

import {useCallback, useEffect, useState} from 'react';
import {Link, useNavigate} from 'react-router-dom';

import {loadMe, type Meta} from '../api.js';
import {useAuthStore} from '../stores/authStore.js';
import {deepseekKeyStorageName} from '../utils/storage.js';
import {BrandMark} from './BrandMark.js';
import {KeyGate} from './KeyGate.js';
import {Chat} from './Chat.js';
import {CatalogView} from './Catalog.js';

export type View = 'chat' | 'catalog' | 'admin';
export type Theme = 'light' | 'dark' | 'system';

export function AppShell({
  meta,
  view,
  theme,
  onThemeChange,
}: {
  meta: Meta;
  view: View;
  theme: Theme;
  onThemeChange: (theme: Theme) => void;
}) {
  const navigate = useNavigate();
  const user = useAuthStore(state => state.user);
  const setUser = useAuthStore(state => state.setUser);
  const logout = useAuthStore(state => state.logout);

  const [model, setModel] = useState<string>(meta.defaultModel);
  const [apiKey, setApiKey] = useState<string>(() =>
    user ? localStorage.getItem(deepseekKeyStorageName(user.id)) ?? '' : '',
  );

  const userId = user?.id ?? null;

  useEffect(() => {
    if (!useAuthStore.getState().token) return;
    loadMe()
      .then(setUser)
      .catch(() => {});
  }, [setUser]);

  useEffect(() => {
    setApiKey(userId ? localStorage.getItem(deepseekKeyStorageName(userId)) ?? '' : '');
  }, [userId]);

  const keepKey = useCallback(
    (key: string) => {
      setApiKey(key);
      if (!userId) return;
      const storage = deepseekKeyStorageName(userId);
      if (key) {
        localStorage.setItem(storage, key);
      } else {
        localStorage.removeItem(storage);
      }
    },
    [userId],
  );

  const signOut = () => {
    logout();
    navigate('/login');
  };

  const isAdmin = user?.role === 'admin';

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

        <nav className="he-tabs" aria-label="视图">
          <Link
            to="/"
            className={view === 'chat' ? 'he-tab he-tab-active' : 'he-tab'}
            aria-current={view === 'chat' ? 'page' : undefined}
          >
            对话
          </Link>
          <Link
            to="/catalog"
            className={view === 'catalog' ? 'he-tab he-tab-active' : 'he-tab'}
            aria-current={view === 'catalog' ? 'page' : undefined}
          >
            组件目录
          </Link>
          {isAdmin && (
            <Link
              to="/admin"
              className={view === 'admin' ? 'he-tab he-tab-active' : 'he-tab'}
              aria-current={view === 'admin' ? 'page' : undefined}
            >
              数据管理
            </Link>
          )}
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
            onChange={event => onThemeChange(event.target.value as Theme)}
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
          <div className="he-user-chip">
            <span className="he-user-name" title={user?.username}>
              {user?.username}
            </span>
            <button type="button" className="he-user-logout" onClick={signOut}>
              退出登录
            </button>
          </div>
        </div>
      </header>

      <div className="he-view" key={view}>
        {view === 'chat' ? (
          !apiKey && !meta.keyProvided ? (
            <KeyGate meta={meta} onKey={keepKey} />
          ) : (
            <Chat meta={meta} apiKey={apiKey} model={model} />
          )
        ) : view === 'catalog' ? (
          <CatalogView />
        ) : (
          <div className="he-admin-placeholder">
            <span className="he-admin-placeholder-mark" aria-hidden>
              <BrandMark size={44} />
            </span>
            <h1>数据管理</h1>
            <p>用户与会员管理即将在这里上线。</p>
          </div>
        )}
      </div>
    </div>
  );
}
