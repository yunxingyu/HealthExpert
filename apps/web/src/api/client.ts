/**
 * The axios instance behind the JSON API: attaches the bearer token and
 * treats a 401 from anywhere but login/register as an expired session.
 */

import axios from 'axios';

import {useAuthStore} from '../stores/authStore.js';
import {TOKEN_KEY} from '../utils/storage.js';

const client = axios.create({
  baseURL: '/api',
  timeout: 15000,
});

client.interceptors.request.use(config => {
  const token = typeof localStorage === 'undefined' ? null : localStorage.getItem(TOKEN_KEY);
  if (token) {
    config.headers.Authorization = `Bearer ${token}`;
  }
  return config;
});

client.interceptors.response.use(
  response => response,
  error => {
    const status = (error as {response?: {status?: number}} | undefined)?.response?.status;
    const url = (error as {config?: {url?: string}} | undefined)?.config?.url ?? '';
    const isAuthEndpoint = url.includes('/auth/login') || url.includes('/auth/register');
    if (status === 401 && !isAuthEndpoint) {
      useAuthStore.getState().logout();
      if (typeof window !== 'undefined' && window.location.pathname !== '/login') {
        window.location.assign('/login');
      }
    }
    return Promise.reject(error);
  },
);

export default client;
