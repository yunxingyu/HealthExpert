/**
 * The login / register page. A signed-in visitor goes straight to the app;
 * everyone else signs in, or creates an account, without leaving the card.
 */

import {useState, type FormEvent} from 'react';
import {Navigate, useNavigate} from 'react-router-dom';

import {login, register, type Meta} from '../api.js';
import {BrandMark} from '../components/BrandMark.js';
import {useAuthStore} from '../stores/authStore.js';

type Mode = 'login' | 'register';

function responseOf(error: unknown): {status?: number; data?: unknown} | null {
  if (!error || typeof error !== 'object') return null;
  const response = (error as {response?: unknown}).response;
  if (!response || typeof response !== 'object') return null;
  return response as {status?: number; data?: unknown};
}

function detailOf(data: unknown): string | undefined {
  if (!data || typeof data !== 'object' || !('detail' in data)) return undefined;
  const detail = (data as {detail?: unknown}).detail;
  if (typeof detail === 'string') return detail.trim() || undefined;
  if (Array.isArray(detail)) {
    const parts = detail
      .map(entry => {
        if (typeof entry === 'string') return entry;
        if (entry && typeof entry === 'object' && 'msg' in entry) {
          const msg = (entry as {msg?: unknown}).msg;
          return typeof msg === 'string' ? msg : undefined;
        }
        return undefined;
      })
      .filter((part): part is string => Boolean(part));
    return parts.length > 0 ? parts.join('；') : undefined;
  }
  return undefined;
}

/** Turn an auth request failure into the message the card shows. */
export function authErrorMessage(error: unknown): string {
  const response = responseOf(error);
  if (!response) return '无法连接服务器，请稍后重试';
  const status = response.status ?? 0;
  const detail = detailOf(response.data);
  if (status === 401) return '用户名或密码错误';
  if (status === 403) {
    if (detail === 'Account disabled') return '账号已被禁用，请联系管理员';
    if (detail === 'Account deleted') return '账号已被删除';
    return detail ?? '没有权限执行此操作';
  }
  if (status === 429) return '登录失败次数过多，请稍后再试';
  if (status === 409) return '用户名已存在';
  return detail ?? `请求失败（${status}）`;
}

export function LoginPage({meta}: {meta: Meta}) {
  const token = useAuthStore(state => state.token);
  const setAuth = useAuthStore(state => state.setAuth);
  const navigate = useNavigate();
  const [mode, setMode] = useState<Mode>('login');
  const [username, setUsername] = useState('');
  const [password, setPassword] = useState('');
  const [displayName, setDisplayName] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');

  if (token) return <Navigate to="/" replace />;

  const switchMode = (next: Mode) => {
    setMode(next);
    setError('');
  };

  const submit = async (event: FormEvent) => {
    event.preventDefault();
    const name = username.trim();
    if (!name || !password || busy) return;
    setBusy(true);
    setError('');
    try {
      const result =
        mode === 'login'
          ? await login(name, password)
          : await register({
              username: name,
              password,
              display_name: displayName.trim() || undefined,
            });
      setAuth(result.access_token, result.user);
      navigate('/', {replace: true});
    } catch (failure) {
      setError(authErrorMessage(failure));
    } finally {
      setBusy(false);
    }
  };

  const isLogin = mode === 'login';

  return (
    <div className="he-auth">
      <div className="he-aurora" aria-hidden>
        <span className="he-aurora-blob he-aurora-blob-1" />
        <span className="he-aurora-blob he-aurora-blob-2" />
        <span className="he-aurora-blob he-aurora-blob-3" />
      </div>

      <section className="he-auth-card">
        <div className="he-auth-head">
          <span className="he-auth-mark" aria-hidden>
            <BrandMark size={44} />
          </span>
          <span className="he-auth-eyebrow">AI 健康管家</span>
          <h1>{meta.name}</h1>
          <p className="he-auth-lede">
            {isLogin ? '登录你的账号，继续与健康管家对话。' : '创建一个账号，开始记录你的健康。'}
          </p>
        </div>

        <div className="he-auth-switch" role="tablist" aria-label="登录或注册">
          <button
            type="button"
            role="tab"
            aria-selected={isLogin}
            onClick={() => switchMode('login')}
          >
            登录
          </button>
          <button
            type="button"
            role="tab"
            aria-selected={!isLogin}
            onClick={() => switchMode('register')}
          >
            注册
          </button>
        </div>

        <form className="he-auth-form" onSubmit={submit}>
          <label htmlFor="he-auth-username">用户名</label>
          <input
            id="he-auth-username"
            type="text"
            value={username}
            onChange={event => setUsername(event.target.value)}
            placeholder="请输入用户名"
            autoComplete="username"
            spellCheck={false}
            disabled={busy}
            autoFocus
          />

          <label htmlFor="he-auth-password">密码</label>
          <input
            id="he-auth-password"
            type="password"
            value={password}
            onChange={event => setPassword(event.target.value)}
            placeholder={isLogin ? '请输入密码' : '至少 6 位密码'}
            autoComplete={isLogin ? 'current-password' : 'new-password'}
            disabled={busy}
          />

          {!isLogin && (
            <>
              <label htmlFor="he-auth-display">昵称（可选）</label>
              <input
                id="he-auth-display"
                type="text"
                value={displayName}
                onChange={event => setDisplayName(event.target.value)}
                placeholder="怎么称呼你"
                autoComplete="nickname"
                disabled={busy}
              />
            </>
          )}

          {error && (
            <p className="he-auth-error" role="alert">
              {error}
            </p>
          )}

          <button
            type="submit"
            className="he-auth-submit"
            disabled={busy || !username.trim() || !password}
          >
            {busy ? '请稍候…' : isLogin ? '登录' : '注册'}
            <svg
              viewBox="0 0 24 24"
              fill="none"
              stroke="currentColor"
              strokeWidth="2.1"
              strokeLinecap="round"
              strokeLinejoin="round"
              aria-hidden
              focusable="false"
            >
              <path d="M5 12h14" />
              <path d="m13 6 6 6-6 6" />
            </svg>
          </button>
        </form>

        <p className="he-auth-note">
          <svg
            viewBox="0 0 24 24"
            fill="none"
            stroke="currentColor"
            strokeWidth="1.8"
            strokeLinecap="round"
            strokeLinejoin="round"
            aria-hidden
            focusable="false"
          >
            <rect x="5" y="11" width="14" height="9" rx="2.5" />
            <path d="M8.5 11V8a3.5 3.5 0 0 1 7 0v3" />
          </svg>
          登录后，DeepSeek Key 会按账号保存在你的浏览器里。
        </p>
      </section>
    </div>
  );
}
