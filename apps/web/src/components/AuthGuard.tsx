/**
 * Route guard for the signed-in area: no token goes to the login page, and
 * the admin area is reserved for admins.
 */

import {Navigate, Outlet, useLocation} from 'react-router-dom';

import {useAuthStore} from '../stores/authStore.js';

export function AuthGuard() {
  const token = useAuthStore(state => state.token);
  const user = useAuthStore(state => state.user);
  const location = useLocation();

  if (!token) return <Navigate to="/login" replace />;
  if (location.pathname.startsWith('/admin') && user?.role !== 'admin') {
    return <Navigate to="/" replace />;
  }
  return <Outlet />;
}
