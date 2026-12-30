/** Membership and account types shared by the API layer and the UI. */

export interface MembershipLevel {
  code: string;
  label: string;
  rank: number;
  description: string;
}

export interface User {
  id: string;
  username: string;
  display_name?: string | null;
  email?: string | null;
  role: 'admin' | 'user';
  membership_level: string;
  is_active: boolean;
  created_at: string;
  last_login_at?: string | null;
}

export interface UserCreate {
  username: string;
  password: string;
  display_name?: string;
  email?: string;
  role?: 'admin' | 'user';
  membership_level?: string;
  is_active?: boolean;
}

export interface UserUpdate {
  display_name?: string | null;
  email?: string | null;
  password?: string;
  role?: 'admin' | 'user';
  membership_level?: string;
  is_active?: boolean;
}

export interface AuthResponse {
  access_token: string;
  token_type: string;
  user: User;
}
