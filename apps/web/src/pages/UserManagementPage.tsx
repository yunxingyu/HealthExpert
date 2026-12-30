/**
 * User management for the admin console: membership-level filter chips, a
 * table with inline membership editing and row actions, and a create/edit
 * form in the shared Modal. Failures are reported on the page (or inside
 * the dialog) using the server's detail text, never a browser alert.
 */

import {useCallback, useEffect, useId, useMemo, useState, type FormEvent} from 'react';

import {
  createUser,
  deleteUser,
  listUsers,
  updateUser,
  type User,
  type UserCreate,
  type UserUpdate,
} from '../api.js';
import {Modal} from '../components/Modal.js';
import {useAuthStore} from '../stores/authStore.js';
import type {MembershipLevel} from '../types.js';
import {levelLabel} from '../utils/membership.js';

function detailFrom(data: unknown): string | undefined {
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

function errorMessage(error: unknown, fallback: string): string {
  const response = (error as {response?: {data?: unknown}} | null | undefined)?.response;
  return detailFrom(response?.data) ?? fallback;
}

function formatDateTime(value: string | null | undefined): string {
  if (!value) return '';
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return value;
  const pad = (part: number) => String(part).padStart(2, '0');
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())} ${pad(
    date.getHours(),
  )}:${pad(date.getMinutes())}`;
}

function roleLabel(role: User['role']): string {
  return role === 'admin' ? '管理员' : '普通用户';
}

function defaultLevel(levels: MembershipLevel[]): string {
  return (
    levels.find(level => level.code === 'free')?.code ??
    [...levels].sort((a, b) => a.rank - b.rank)[0]?.code ??
    'free'
  );
}

/** Keep the header badge in sync when an admin edits their own account. */
function syncSelf(updated: User) {
  const store = useAuthStore.getState();
  if (store.user?.id === updated.id) store.setUser(updated);
}

function UserFormModal({
  levels,
  editing,
  onClose,
  onSaved,
}: {
  levels: MembershipLevel[];
  editing: User | null;
  onClose: () => void;
  onSaved: (saved?: User) => void;
}) {
  const ids = useId();
  const formId = `${ids}-form`;
  const [username, setUsername] = useState(editing?.username ?? '');
  const [displayName, setDisplayName] = useState(editing?.display_name ?? '');
  const [email, setEmail] = useState(editing?.email ?? '');
  const [password, setPassword] = useState('');
  const [role, setRole] = useState<User['role']>(editing?.role ?? 'user');
  const [level, setLevel] = useState(editing?.membership_level ?? defaultLevel(levels));
  const [active, setActive] = useState(editing?.is_active ?? true);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');

  const selectedLevel = levels.find(entry => entry.code === level);

  const close = () => {
    if (!busy) onClose();
  };

  const submit = async (event: FormEvent) => {
    event.preventDefault();
    if (busy) return;
    setError('');

    if (!editing) {
      const trimmed = username.trim();
      if (!trimmed) {
        setError('请输入用户名');
        return;
      }
      if (!password) {
        setError('请输入密码');
        return;
      }
      setBusy(true);
      try {
        const body: UserCreate = {
          username: trimmed,
          password,
          role,
          membership_level: level,
          ...(displayName.trim() ? {display_name: displayName.trim()} : {}),
          ...(email.trim() ? {email: email.trim()} : {}),
        };
        onSaved(await createUser(body));
      } catch (failure) {
        setError(errorMessage(failure, '创建用户失败'));
      } finally {
        setBusy(false);
      }
      return;
    }

    // Only send fields that actually changed; a cleared text becomes null so
    // the server clears the column, and a blank password is left untouched.
    const body: UserUpdate = {};
    const nextDisplay = displayName.trim();
    if (nextDisplay !== (editing.display_name ?? '')) {
      body.display_name = nextDisplay || null;
    }
    const nextEmail = email.trim();
    if (nextEmail !== (editing.email ?? '')) {
      body.email = nextEmail || null;
    }
    if (password) body.password = password;
    if (role !== editing.role) body.role = role;
    if (level !== editing.membership_level) body.membership_level = level;
    if (active !== editing.is_active) body.is_active = active;

    if (Object.keys(body).length === 0) {
      onSaved();
      return;
    }

    setBusy(true);
    try {
      onSaved(await updateUser(editing.id, body));
    } catch (failure) {
      setError(errorMessage(failure, '保存用户失败'));
    } finally {
      setBusy(false);
    }
  };

  return (
    <Modal
      title={editing ? '编辑用户' : '新建用户'}
      onClose={close}
      footer={
        <>
          <button type="button" className="he-modal-cancel" onClick={close} disabled={busy}>
            取消
          </button>
          <button type="submit" form={formId} className="he-modal-confirm" disabled={busy}>
            {busy ? '保存中…' : editing ? '保存' : '创建'}
          </button>
        </>
      }
    >
      <form id={formId} className="he-admin-form" onSubmit={submit} noValidate>
        <div className="he-field">
          <label htmlFor={`${ids}-username`}>用户名</label>
          <input
            id={`${ids}-username`}
            type="text"
            value={username}
            onChange={event => setUsername(event.target.value)}
            placeholder="登录用户名"
            autoComplete="off"
            spellCheck={false}
            disabled={busy || editing !== null}
            required={!editing}
          />
          {editing && <p className="he-field-hint">用户名创建后不可修改。</p>}
        </div>

        <div className="he-field">
          <label htmlFor={`${ids}-display`}>昵称</label>
          <input
            id={`${ids}-display`}
            type="text"
            value={displayName}
            onChange={event => setDisplayName(event.target.value)}
            placeholder="可选，展示给用户的名字"
            autoComplete="off"
            disabled={busy}
          />
        </div>

        <div className="he-field">
          <label htmlFor={`${ids}-email`}>邮箱</label>
          <input
            id={`${ids}-email`}
            type="text"
            inputMode="email"
            value={email}
            onChange={event => setEmail(event.target.value)}
            placeholder="可选，name@example.com"
            autoComplete="off"
            spellCheck={false}
            disabled={busy}
          />
        </div>

        <div className="he-field">
          <label htmlFor={`${ids}-password`}>密码</label>
          <input
            id={`${ids}-password`}
            type="password"
            value={password}
            onChange={event => setPassword(event.target.value)}
            placeholder={editing ? '留空则不修改密码' : '至少 6 位密码'}
            autoComplete="new-password"
            disabled={busy}
            required={!editing}
          />
        </div>

        <div className="he-field">
          <label htmlFor={`${ids}-role`}>角色</label>
          <select
            id={`${ids}-role`}
            value={role}
            onChange={event => setRole(event.target.value as User['role'])}
            disabled={busy}
          >
            <option value="user">普通用户</option>
            <option value="admin">管理员</option>
          </select>
        </div>

        <div className="he-field">
          <label htmlFor={`${ids}-level`}>会员等级</label>
          <select
            id={`${ids}-level`}
            value={level}
            onChange={event => setLevel(event.target.value)}
            disabled={busy}
          >
            {!selectedLevel && level && <option value={level}>{level}</option>}
            {levels.map(entry => (
              <option key={entry.code} value={entry.code}>
                {entry.label}
              </option>
            ))}
          </select>
          {selectedLevel?.description && <p className="he-field-hint">{selectedLevel.description}</p>}
        </div>

        {editing && (
          <label className="he-check">
            <input
              type="checkbox"
              checked={active}
              onChange={event => setActive(event.target.checked)}
              disabled={busy}
            />
            启用账号
          </label>
        )}

        {error && (
          <p className="he-modal-error" role="alert">
            {error}
          </p>
        )}
      </form>
    </Modal>
  );
}

export function UserManagementPage({levels}: {levels: MembershipLevel[]}) {
  const currentUser = useAuthStore(state => state.user);
  const [users, setUsers] = useState<User[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [filter, setFilter] = useState('all');
  const [pendingIds, setPendingIds] = useState<Set<string>>(() => new Set());
  const [formTarget, setFormTarget] = useState<{user: User | null} | null>(null);
  const [deleting, setDeleting] = useState<User | null>(null);
  const [deleteBusy, setDeleteBusy] = useState(false);
  const [deleteError, setDeleteError] = useState('');

  const reload = useCallback(async (spinner = false) => {
    if (spinner) setLoading(true);
    setError('');
    try {
      setUsers(await listUsers());
    } catch (failure) {
      setError(errorMessage(failure, '加载用户列表失败'));
    } finally {
      if (spinner) setLoading(false);
    }
  }, []);

  useEffect(() => {
    void reload(true);
  }, [reload]);

  const counts = useMemo(() => {
    const map = new Map<string, number>();
    for (const user of users) {
      map.set(user.membership_level, (map.get(user.membership_level) ?? 0) + 1);
    }
    return map;
  }, [users]);

  const visible = useMemo(
    () => (filter === 'all' ? users : users.filter(user => user.membership_level === filter)),
    [filter, users],
  );

  const markPending = (id: string) =>
    setPendingIds(previous => {
      const next = new Set(previous);
      next.add(id);
      return next;
    });

  const clearPending = (id: string) =>
    setPendingIds(previous => {
      if (!previous.has(id)) return previous;
      const next = new Set(previous);
      next.delete(id);
      return next;
    });

  const changeLevel = async (user: User, nextLevel: string) => {
    if (nextLevel === user.membership_level || pendingIds.has(user.id)) return;
    markPending(user.id);
    setError('');
    try {
      const updated = await updateUser(user.id, {membership_level: nextLevel});
      setUsers(rows => rows.map(row => (row.id === updated.id ? updated : row)));
      syncSelf(updated);
    } catch (failure) {
      setError(errorMessage(failure, '更新会员等级失败'));
    } finally {
      clearPending(user.id);
    }
  };

  const toggleActive = async (user: User) => {
    if (pendingIds.has(user.id)) return;
    markPending(user.id);
    setError('');
    try {
      const updated = await updateUser(user.id, {is_active: !user.is_active});
      setUsers(rows => rows.map(row => (row.id === updated.id ? updated : row)));
      syncSelf(updated);
    } catch (failure) {
      setError(errorMessage(failure, '更新用户状态失败'));
    } finally {
      clearPending(user.id);
    }
  };

  const openDelete = (user: User) => {
    setDeleteError('');
    setDeleting(user);
  };

  const closeDelete = () => {
    if (deleteBusy) return;
    setDeleting(null);
    setDeleteError('');
  };

  const confirmDelete = async () => {
    if (!deleting || deleteBusy) return;
    setDeleteBusy(true);
    setDeleteError('');
    try {
      await deleteUser(deleting.id);
      setDeleting(null);
      await reload();
    } catch (failure) {
      setDeleteError(errorMessage(failure, '删除用户失败'));
    } finally {
      setDeleteBusy(false);
    }
  };

  const handleSaved = (saved?: User) => {
    setFormTarget(null);
    if (saved) syncSelf(saved);
    void reload();
  };

  const currentId = currentUser?.id;

  return (
    <section className="he-admin-panel" aria-label="用户管理">
      <div className="he-admin-toolbar">
        <h2>用户管理</h2>
        <button
          type="button"
          className="he-button he-button-primary"
          onClick={() => setFormTarget({user: null})}
        >
          <svg
            viewBox="0 0 24 24"
            fill="none"
            stroke="currentColor"
            strokeWidth="2.2"
            strokeLinecap="round"
            strokeLinejoin="round"
            aria-hidden
            focusable="false"
          >
            <path d="M12 5v14M5 12h14" />
          </svg>
          新建用户
        </button>
      </div>

      <div className="he-admin-chips" role="group" aria-label="按会员等级筛选">
        <button
          type="button"
          className="he-chip"
          aria-pressed={filter === 'all'}
          onClick={() => setFilter('all')}
        >
          全部
          <span className="he-chip-count">{users.length}</span>
        </button>
        {levels.map(level => (
          <button
            key={level.code}
            type="button"
            className="he-chip"
            aria-pressed={filter === level.code}
            onClick={() => setFilter(level.code)}
            title={level.description || undefined}
          >
            {level.label}
            <span className="he-chip-count">{counts.get(level.code) ?? 0}</span>
          </button>
        ))}
      </div>

      {error && (
        <div className="he-admin-alert" role="alert">
          <span>{error}</span>
          <span className="he-admin-alert-actions">
            {users.length === 0 && !loading && (
              <button
                type="button"
                className="he-admin-alert-retry"
                onClick={() => void reload(true)}
              >
                重试
              </button>
            )}
            <button
              type="button"
              className="he-admin-alert-close"
              onClick={() => setError('')}
              aria-label="关闭提示"
            >
              ×
            </button>
          </span>
        </div>
      )}

      <div className="he-table-wrap">
        <table className="he-table" aria-busy={loading}>
          <thead>
            <tr>
              <th scope="col">用户名</th>
              <th scope="col">昵称</th>
              <th scope="col">角色</th>
              <th scope="col">会员等级</th>
              <th scope="col">状态</th>
              <th scope="col">上次登录</th>
              <th scope="col">创建时间</th>
              <th scope="col">操作</th>
            </tr>
          </thead>
          <tbody>
            {visible.length === 0 ? (
              <tr>
                <td className="he-admin-empty-cell" colSpan={8}>
                  {loading
                    ? '正在加载用户…'
                    : filter === 'all'
                      ? '暂无用户'
                      : `「${levelLabel(filter, levels)}」下暂无用户`}
                </td>
              </tr>
            ) : (
              visible.map(user => {
                const isSelf = user.id === currentId;
                const busy = pendingIds.has(user.id);
                const lastLogin = formatDateTime(user.last_login_at);
                const created = formatDateTime(user.created_at);
                const hasKnownLevel = levels.some(level => level.code === user.membership_level);
                return (
                  <tr key={user.id}>
                    <td>
                      <span className="he-admin-user">
                        <span className="he-admin-username">{user.username}</span>
                        {isSelf && <span className="he-admin-self">当前账号</span>}
                      </span>
                    </td>
                    <td>
                      {user.display_name?.trim() ? (
                        user.display_name
                      ) : (
                        <span className="he-admin-muted">—</span>
                      )}
                    </td>
                    <td>
                      <span className={user.role === 'admin' ? 'he-role-tag' : 'he-admin-role'}>
                        {roleLabel(user.role)}
                      </span>
                    </td>
                    <td>
                      <select
                        className="he-admin-select"
                        aria-label={`${user.username} 的会员等级`}
                        value={user.membership_level}
                        disabled={busy}
                        onChange={event => void changeLevel(user, event.target.value)}
                      >
                        {!hasKnownLevel && (
                          <option value={user.membership_level}>
                            {levelLabel(user.membership_level, levels)}
                          </option>
                        )}
                        {levels.map(level => (
                          <option key={level.code} value={level.code}>
                            {level.label}
                          </option>
                        ))}
                      </select>
                    </td>
                    <td>
                      <span
                        className={
                          user.is_active ? 'he-admin-status is-active' : 'he-admin-status is-inactive'
                        }
                      >
                        {user.is_active ? '启用' : '禁用'}
                      </span>
                    </td>
                    <td className="he-admin-time">
                      {lastLogin || <span className="he-admin-muted">从未登录</span>}
                    </td>
                    <td className="he-admin-time">
                      {created || <span className="he-admin-muted">—</span>}
                    </td>
                    <td>
                      <div className="he-admin-actions">
                        <button
                          type="button"
                          className="he-button he-button-ghost he-button-sm"
                          onClick={() => setFormTarget({user})}
                          disabled={busy}
                        >
                          编辑
                        </button>
                        <button
                          type="button"
                          className="he-button he-button-ghost he-button-sm"
                          onClick={() => void toggleActive(user)}
                          disabled={isSelf || busy}
                          title={isSelf ? '不能禁用当前登录账号' : undefined}
                        >
                          {user.is_active ? '禁用' : '启用'}
                        </button>
                        <button
                          type="button"
                          className="he-button he-button-danger he-button-sm"
                          onClick={() => openDelete(user)}
                          disabled={isSelf || busy}
                          title={isSelf ? '不能删除当前账号' : undefined}
                        >
                          删除
                        </button>
                      </div>
                    </td>
                  </tr>
                );
              })
            )}
          </tbody>
        </table>
      </div>

      {formTarget && (
        <UserFormModal
          levels={levels}
          editing={formTarget.user}
          onClose={() => setFormTarget(null)}
          onSaved={handleSaved}
        />
      )}

      {deleting && (
        <Modal
          title="删除用户"
          onClose={closeDelete}
          footer={
            <>
              <button
                type="button"
                className="he-modal-cancel"
                onClick={closeDelete}
                disabled={deleteBusy}
              >
                取消
              </button>
              <button
                type="button"
                className="he-modal-confirm he-modal-danger"
                onClick={() => void confirmDelete()}
                disabled={deleteBusy}
              >
                {deleteBusy ? '删除中…' : '确认删除'}
              </button>
            </>
          }
        >
          <p className="he-admin-confirm-text">
            确定要删除用户「<strong>{deleting.username}</strong>」吗？删除后该账号将无法登录，且不能恢复。
          </p>
          {deleteError && (
            <p className="he-modal-error" role="alert">
              {deleteError}
            </p>
          )}
        </Modal>
      )}
    </section>
  );
}
