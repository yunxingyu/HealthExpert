/**
 * Membership gate for future health-center features: renders `children` only
 * when the signed-in user's level is at least `required`; otherwise shows the
 * fallback or a locked notice. Unknown levels and missing users fail closed.
 */

import type {ReactNode} from 'react';

import {useAuthStore} from '../stores/authStore.js';
import type {MembershipLevel} from '../types.js';
import {atLeast, levelLabel} from '../utils/membership.js';

export function MembershipGate({
  required,
  levels,
  children,
  fallback,
}: {
  required: string;
  levels: MembershipLevel[];
  children: ReactNode;
  fallback?: ReactNode;
}) {
  const user = useAuthStore(state => state.user);
  if (!atLeast(user?.membership_level, required, levels)) {
    return (
      <>
        {fallback ?? (
          <div className="he-gate-locked">需要{levelLabel(required, levels)}及以上会员等级</div>
        )}
      </>
    );
  }
  return <>{children}</>;
}
