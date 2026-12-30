/**
 * The membership-level picker: every level with its description, the current
 * level marked, and a confirmation that saves the chosen level through
 * `PATCH /api/auth/me/membership`.
 */

import {useEffect, useRef, useState, type KeyboardEvent as ReactKeyboardEvent, type RefObject} from 'react';
import {createPortal} from 'react-dom';

import {updateMyMembership} from '../api.js';
import {useAuthStore} from '../stores/authStore.js';
import type {MembershipLevel} from '../types.js';

const FOCUSABLE =
  'button:not([disabled]), [href], input:not([disabled]), select:not([disabled]), textarea:not([disabled]), [tabindex]:not([tabindex="-1"])';

function focusablesIn(dialog: HTMLElement): HTMLElement[] {
  return Array.from(dialog.querySelectorAll<HTMLElement>(FOCUSABLE)).filter(
    element => element.tabIndex >= 0 && !element.hasAttribute('hidden'),
  );
}

function errorDetail(error: unknown): string | undefined {
  const data = (error as {response?: {data?: unknown}} | null)?.response?.data;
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

export function MembershipModal({
  levels,
  onClose,
  returnFocusRef,
}: {
  levels: MembershipLevel[];
  onClose: () => void;
  returnFocusRef?: RefObject<HTMLElement | null>;
}) {
  const user = useAuthStore(state => state.user);
  const current = user?.membership_level ?? '';
  const [selected, setSelected] = useState<string>(current);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const dialogRef = useRef<HTMLDivElement>(null);

  // Move focus into the dialog on open and give it back to the opener
  // (or whatever was focused before) when the dialog unmounts.
  useEffect(() => {
    const opener = document.activeElement instanceof HTMLElement ? document.activeElement : null;
    dialogRef.current?.focus();
    return () => {
      const target = returnFocusRef?.current ?? opener;
      if (target && target.isConnected && typeof target.focus === 'function') {
        target.focus();
      }
    };
  }, [returnFocusRef]);

  useEffect(() => {
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === 'Escape') onClose();
    };
    document.addEventListener('keydown', onKeyDown);
    return () => document.removeEventListener('keydown', onKeyDown);
  }, [onClose]);

  const trapTab = (event: ReactKeyboardEvent<HTMLDivElement>) => {
    if (event.key !== 'Tab') return;
    const dialog = dialogRef.current;
    if (!dialog) return;
    const focusables = focusablesIn(dialog);
    if (focusables.length === 0) {
      event.preventDefault();
      dialog.focus();
      return;
    }
    const first = focusables[0]!;
    const last = focusables[focusables.length - 1]!;
    const index =
      document.activeElement instanceof HTMLElement
        ? focusables.indexOf(document.activeElement)
        : -1;
    if (event.shiftKey) {
      if (index <= 0) {
        event.preventDefault();
        last.focus();
      }
    } else if (index === -1 || index === focusables.length - 1) {
      event.preventDefault();
      first.focus();
    }
  };

  const confirm = async () => {
    if (!selected || busy) return;
    setBusy(true);
    setError('');
    try {
      const updated = await updateMyMembership(selected);
      useAuthStore.getState().setUser(updated);
      onClose();
    } catch (failure) {
      setError(errorDetail(failure) ?? '切换失败');
    } finally {
      setBusy(false);
    }
  };

  return createPortal(
    <div
      className="he-modal-backdrop"
      role="presentation"
      onClick={event => {
        if (event.target === event.currentTarget) onClose();
      }}
    >
      <div
        ref={dialogRef}
        className="he-modal"
        role="dialog"
        aria-modal="true"
        aria-labelledby="he-membership-title"
        tabIndex={-1}
        onKeyDown={trapTab}
      >
        <header className="he-modal-head">
          <div>
            <h2 id="he-membership-title">切换会员等级</h2>
            <p className="he-modal-lede">选择适合你的会员等级，确认后立即生效。</p>
          </div>
          <button
            type="button"
            className="he-modal-close"
            onClick={onClose}
            aria-label="关闭"
            disabled={busy}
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
              <path d="M6 6l12 12M18 6 6 18" />
            </svg>
          </button>
        </header>

        <div className="he-modal-body" role="group" aria-label="会员等级">
          {levels.map(level => {
            const isCurrent = level.code === current;
            const isSelected = level.code === selected;
            return (
              <button
                key={level.code}
                type="button"
                className="he-level-option"
                data-level={level.code}
                aria-pressed={isSelected}
                onClick={() => {
                  setSelected(level.code);
                  setError('');
                }}
                disabled={busy}
              >
                <span className="he-level-option-head">
                  <strong>{level.label}</strong>
                  {isCurrent && <span className="he-level-current">当前</span>}
                </span>
                {level.description && <span className="he-level-desc">{level.description}</span>}
              </button>
            );
          })}
        </div>

        {error && (
          <p className="he-modal-error" role="alert">
            {error}
          </p>
        )}

        <footer className="he-modal-actions">
          <button type="button" className="he-modal-cancel" onClick={onClose} disabled={busy}>
            取消
          </button>
          <button
            type="button"
            className="he-modal-confirm"
            onClick={confirm}
            disabled={busy || !selected}
          >
            {busy ? '切换中…' : '确认切换'}
          </button>
        </footer>
      </div>
    </div>,
    document.body,
  );
}
