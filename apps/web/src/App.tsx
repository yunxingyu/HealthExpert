/**
 * The application root: loads the server's meta, owns the theme and routes
 * between the login page and the signed-in shell.
 */

import {useEffect, useState} from 'react';
import {BrowserRouter, Navigate, Route, Routes} from 'react-router-dom';

import {loadMeta, type Meta} from './api.js';
import {BrandMark} from './components/BrandMark.js';
import {AppShell, type Theme} from './components/AppShell.js';
import {AuthGuard} from './components/AuthGuard.js';
import {LoginPage} from './pages/LoginPage.js';

const THEME_STORAGE = 'health-expert:theme';

export function App() {
  const [meta, setMeta] = useState<Meta | null>(null);
  const [theme, setTheme] = useState<Theme>(
    () => (localStorage.getItem(THEME_STORAGE) as Theme) ?? 'system',
  );

  useEffect(() => {
    loadMeta()
      .then(next => {
        setMeta(next);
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
    localStorage.setItem(THEME_STORAGE, theme);
  }, [theme]);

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

  return (
    <BrowserRouter>
      <Routes>
        <Route path="/login" element={<LoginPage meta={meta} />} />
        <Route element={<AuthGuard />}>
          <Route
            path="/"
            element={<AppShell meta={meta} view="chat" theme={theme} onThemeChange={setTheme} />}
          />
          <Route
            path="/catalog"
            element={<AppShell meta={meta} view="catalog" theme={theme} onThemeChange={setTheme} />}
          />
          <Route
            path="/admin"
            element={<AppShell meta={meta} view="admin" theme={theme} onThemeChange={setTheme} />}
          />
        </Route>
        <Route path="*" element={<Navigate to="/" replace />} />
      </Routes>
    </BrowserRouter>
  );
}
