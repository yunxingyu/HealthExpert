/**
 * The signed-in user menu in the header: username, membership badge, an
 * admin tag when applicable, and a small dropdown with the membership
 * switcher and sign-out.
 */

import {useEffect, useRef, useState} from 'react';
import {useNavigate} from 'react-router-dom';

import {useAuthStore} from '../stores/authStore.js';
import type {MembershipLevel} from '../types.js';
import {levelLabel} from '../utils/membership.js';
import {MembershipModal} from './MembershipModal.js';

export function UserMenu({levels}: {levels: MembershipLevel[]}) {
  const user = useAuthStore(state => state.user);
  const logout = useAuthStore(state => state.logout);
  const navigate = useNavigate();
  const [open, setOpen] = useState(false);
  const [modalOpen, setModalOpen] = useState(false);
  const rootRef = useRef<HTMLDivElement>(null);
  const triggerRef = useRef<HTMLButtonElement>(null);

  useEffect(() => {
    if (!open) return;
    const onPointerDown = (event: MouseEvent) => {
      if (rootRef.current && !rootRef.current.contains(event.target as Node)) {
        setOpen(false);
      }
    };
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === 'Escape') setOpen(false);
    };
    document.addEventListener('mousedown', onPointerDown);
    document.addEventListener('keydown', onKeyDown);
    return () => {
      document.removeEventListener('mousedown', onPointerDown);
      document.removeEventListener('keydown', onKeyDown);
    };
  }, [open]);

  if (!user) return null;

  const level = user.membership_level;
  const isAdmin = user.role === 'admin';

  const signOut = () => {
    setOpen(false);
    logout();
    navigate('/login');
  };

  return (
    <div className="he-user-menu" ref={rootRef}>
      <button
        ref={triggerRef}
        type="button"
        className="he-user-menu-trigger"
        aria-haspopup="menu"
        aria-expanded={open}
        onClick={() => setOpen(value => !value)}
      >
        <span className="he-user-name" title={user.username}>
          {user.username}
        </span>
        <span className="he-member-badge" data-level={level}>
          {levelLabel(level, levels)}
        </span>
        {isAdmin && <span className="he-role-tag">管理员</span>}
        <svg
          className="he-user-menu-chevron"
          viewBox="0 0 24 24"
          fill="none"
          stroke="currentColor"
          strokeWidth="2.2"
          strokeLinecap="round"
          strokeLinejoin="round"
          aria-hidden
          focusable="false"
        >
          <path d="m6 9 6 6 6-6" />
        </svg>
      </button>

      {open && (
        <div className="he-user-menu-pop" role="menu">
          <button
            type="button"
            role="menuitem"
            onClick={() => {
              setOpen(false);
              setModalOpen(true);
            }}
          >
            切换会员等级
          </button>
          <button type="button" role="menuitem" onClick={signOut}>
            退出登录
          </button>
        </div>
      )}

      {modalOpen && (
        <MembershipModal
          levels={levels}
          onClose={() => setModalOpen(false)}
          returnFocusRef={triggerRef}
        />
      )}
    </div>
  );
}
